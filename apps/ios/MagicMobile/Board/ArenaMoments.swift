import Observation
import SwiftUI

// Two things the Arena board says out loud (Caleb, 2026-12-01, on the web board; ported to iOS 2026-12-02). The words come
// from ArenaMomentsModel.swift; these views only draw them.
// - ArenaCastPlate: by the stack card, who is casting what and where each player stands (your call, thinking, passed).
// - ArenaActionStrip: another player's newest action as a short line for a few seconds, wrapping to two lines.

/// The cast plate: dark glass edged cyan for your spell and red for an opponent's, the caster and kind in small capitals,
/// the spell's name in the serif, then one row per player. The player the game waits on is lit, their standing breathing
/// ember on the board's shared clock (BoardBreath), never its own animation.
struct ArenaCastPlate: View {
    let plan: ArenaCastPlatePlan
    let width: CGFloat
    /// In a new look the card itself says what it is and the buttons say whose call it is: only another player's name stands under it.
    var quiet = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    private static let mineEdge = Color(red: 0.55, green: 0.85, blue: 1)
    private static let theirEdge = Color(red: 1, green: 0.38, blue: 0.27)
    private static var holdsColor: Color { LookSkin.look == .today ? Color(red: 1, green: 0.70, blue: 0.29) : LookSignals.current.selected }

    var body: some View {
        Group { if quiet { caster } else { plate } }
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(plan.accessibilityLabel)
            .accessibilityIdentifier("arena.castPlate")
    }

    private var caster: some View {
        Text(plan.mine ? " " : plan.caster).font(ArenaMenuStyle.title(17)).foregroundStyle(ArenaMenuStyle.text)
            .shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 3, y: 1).lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: width, alignment: .trailing)
    }

    private var plate: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(plan.caster) · \(plan.kind)".plated)
                .font(ArenaMenuStyle.font(.plate(8.5), .heavy)).plated(1.2)
                .foregroundStyle(ArenaGlass.text.opacity(0.62))
                .lineLimit(1)
            Text(plan.name)
                .font(ArenaMenuStyle.title(13.5, .bold))
                .foregroundStyle(LookSkin.look == .today ? Color(red: 1, green: 0.95, blue: 0.84) : ArenaMenuStyle.bright)
                .lineLimit(1).minimumScaleFactor(0.8)
            Rectangle().fill(ArenaMenuStyle.veil(0.1)).frame(height: 1).padding(.vertical, 2)
            ForEach(plan.seats) { seat in
                HStack(spacing: 8) {
                    Text(seat.name).lineLimit(1)
                    Spacer(minLength: 0)
                    standing(seat.standing).fixedSize()
                }
                .font(ArenaMenuStyle.font(.plate(10.5), .semibold))
                .foregroundStyle(seat.standing.holds ? Color.white : ArenaGlass.text.opacity(0.6))
            }
        }
        .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 9)
        .frame(width: width, alignment: .leading)
        .background {
            // The shadow on the shape, not on the plate's text (LESSONS 2026-10-30).
            if LookSkin.look != .today { LookPanel(kind: .slip) } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [ArenaGlass.top.opacity(0.94), ArenaGlass.bottom.opacity(0.9)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.55), radius: 9, y: 6)
            }
        }
        .overlay {
            if LookSkin.look == .today {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder((plan.mine ? Self.mineEdge : Self.theirEdge).opacity(0.45), lineWidth: 1)
            }
        }
    }

    @ViewBuilder
    private func standing(_ standing: ArenaCastPlatePlan.Standing) -> some View {
        if standing.holds && !reduceMotion {
            BoardBreath(period: 0.8, low: 0.55, high: 1) { light in
                Text(standing.label).foregroundStyle(Self.holdsColor).opacity(light)
            }
        } else {
            Text(standing.label).foregroundStyle(standing.holds ? Self.holdsColor : ArenaGlass.text.opacity(0.6))
        }
    }
}

/// Somebody's newest action stands where the opponent's name is, so the name steps aside for it.
@MainActor @Observable
final class ArenaSeatTalk {
    var speaks = false
}

/// The action strip: a glass pill with a dot in the log's colour for the event (ArenaLogLine) and the line, at most two
/// lines. It keeps the log's newest ID to tell what is new; the first look at a game shows nothing. Laid out in a box of
/// `width` × `height`, the pill against `alignment`'s edge, so a second line grows away from that edge.
struct ArenaActionStrip: View {
    let log: [GameLogEntry]
    let viewerName: String?
    let width: CGFloat
    var height: CGFloat = 44
    var alignment: Alignment = .topLeading
    var talk: ArenaSeatTalk? = nil
    @Environment(\.magicReduceMotion) private var reduceMotion

    private struct Shown: Equatable {
        let serial: Int
        let text: String
        let tint: Color
    }

    @State private var seenID: String?
    @State private var shown: Shown?
    @State private var serial = 0

    var body: some View {
        ZStack(alignment: alignment) {
            if let shown {
                pill(shown)
                    .id(shown.serial)
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.opacity.combined(with: .offset(y: -6)))
            }
        }
        .frame(width: width, height: height, alignment: alignment)
        .allowsHitTesting(false)
        .onChange(of: log.last?.id, initial: true) { _, last in
            defer { seenID = last }
            guard let line = ArenaActionStripPlan.newest(in: log, after: seenID, viewerName: viewerName),
                  let entry = log.last(where: { $0.id == line.entryID }) else { return }
            serial += 1
            withAnimation(.easeOut(duration: 0.25)) { shown = Shown(serial: serial, text: line.text, tint: ArenaLogLine(entry).tint) }
        }
        // One sleep per line, cancelled by the next line or by leaving the board: no timer runs while nothing shows.
        .onChange(of: shown != nil) { _, speaks in withAnimation(.easeOut(duration: 0.25)) { talk?.speaks = speaks } }
        .onDisappear { talk?.speaks = false }
        .task(id: shown?.serial) {
            guard let current = shown?.serial else { return }
            try? await BoardFXTime.sleep(ArenaActionStripPlan.shownFor)
            guard !Task.isCancelled, shown?.serial == current else { return }
            withAnimation(.easeIn(duration: 0.3)) { shown = nil }
        }
    }

    private func pill(_ shown: Shown) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(shown.tint)
                .frame(width: 7, height: 7)
                .shadow(color: shown.tint, radius: 4)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            Text(shown.text)
                .font(ArenaMenuStyle.font(.plate(12), .semibold))
                .foregroundStyle(ArenaGlass.text.opacity(0.95))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 10).padding(.trailing, 14).padding(.vertical, LookSkin.look == .today ? 5 : 7)
        .background {
            if LookSkin.look == .today {
                let strip = RoundedRectangle(cornerRadius: 15, style: .continuous)
                strip.fill(LinearGradient(colors: [ArenaGlass.top.opacity(0.9), ArenaGlass.bottom.opacity(0.86)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
                    .overlay(strip.strokeBorder(ArenaGlass.hairline.opacity(0.5), lineWidth: 1))
            } else {
                LookPlate()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.text)
        .accessibilityIdentifier("arena.actionStrip")
    }
}
