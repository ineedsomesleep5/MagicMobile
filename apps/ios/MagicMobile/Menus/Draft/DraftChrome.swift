import SwiftUI

/// The pack draft's header pieces (the web's draft/DraftChrome.tsx): the pick timer as a ring that turns red near the end,
/// the players as round portraits with a ring for how far each has drafted, the pack dots and the keep dots, the draft's
/// warm haze and the app's own card back.

/// Seconds each step gets with the pick timer on; "More time" adds `more` once a pack.
enum DraftTimes {
    static let commander = 60
    static let booster = 25
    static let keep = 60
    static let more = 20

    static func seconds(_ stage: PackDraft.Stage) -> Int? {
        switch stage {
        case .commander: return commander
        case .booster: return booster
        case .keep: return keep
        case .done: return nil
        }
    }
}

extension Color {
    /// "#rrggbb" (AIPersonas' colours, the packs' foils).
    init(draftHex hex: String) {
        let rgb = AIPersonas.rgb(hex)
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

/// The pick timer: a countdown that publishes once a second and counts an expiry once at zero. It holds while paused (a
/// pack still sealed, a card being read, the deck open). A quarter-second sleep loop, never a frame timer.
@MainActor
final class DraftClock: ObservableObject {
    @Published private(set) var left = 0
    /// Goes up by one each time the clock runs out; the screen answers with onChange.
    @Published private(set) var expirations = 0

    private var seconds: Int?
    private var key = ""
    private var remaining: TimeInterval = 0
    private var anchor: Date?
    private var fired = false
    private var paused = true
    private var loop: Task<Void, Never>?

    func configure(seconds: Int?, key: String, paused: Bool) {
        if key != self.key || seconds != self.seconds {
            self.key = key
            self.seconds = seconds
            remaining = TimeInterval(seconds ?? 0)
            anchor = nil
            fired = false
            left = seconds ?? 0
        }
        run(seconds != nil && !paused)
    }

    func add(_ extra: Int) {
        settle()
        remaining += TimeInterval(extra)
        fired = false
        left = max(0, Int(remaining.rounded(.up)))
    }

    func stop() { run(false) }

    private func run(_ running: Bool) {
        settle()
        paused = !running
        loop?.cancel()
        loop = nil
        guard running else { anchor = nil; return }
        anchor = Date()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self else { return }
                self.tick()
            }
        }
    }

    private func settle() {
        guard let anchor else { return }
        let now = Date()
        remaining -= now.timeIntervalSince(anchor)
        self.anchor = now
    }

    private func tick() {
        settle()
        let shown = max(0, Int(remaining.rounded(.up)))
        if shown != left {
            if shown <= 5 && shown > 0 { GameAudio.shared.play(.uiTick) }
            left = shown
        }
        if remaining <= 0 && !fired {
            fired = true
            expirations += 1
        }
    }
}

/// The timer: a gold arc for the time left, red with its number warmer from ten seconds.
struct DraftTimerRing: View {
    let left: Int
    let total: Int

    var body: some View {
        let share = total > 0 ? min(1, max(0, Double(left) / Double(total))) : 0
        let urgent = left <= 10
        let red = Color(red: 1, green: 0.35, blue: 0.24)
        ZStack {
            Circle().stroke(ArenaMenuStyle.veil(0.14), lineWidth: 3)
            Circle().trim(from: 0, to: share)
                .stroke(urgent ? red : ArenaMenuStyle.gold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: urgent ? red : .clear, radius: 3)
                .animation(.linear(duration: 0.25), value: share)
            Text("\(left)").font(ArenaMenuStyle.title(15, .bold)).monospacedDigit()
                .foregroundStyle(urgent ? Color(red: 1, green: 0.6, blue: 0.5) : ArenaMenuStyle.text)
        }
        .frame(width: 38, height: 38)
        .padding(3)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "\(left) seconds left"))
        .accessibilityIdentifier("draft.timer")
    }
}

/// A player at the draft.
struct DraftSeat: Identifiable, Equatable {
    enum Kind: Equatable { case you, friend, ai, open }
    let id: String
    let name: String
    /// Their commander once chosen: the portrait shows its art.
    var commander: String?
    /// 0–1: how far they've drafted.
    var progress: Double
    var kind: Kind
    var color: Color

    var initial: String {
        let shown = name.hasPrefix("Old ") ? String(name.dropFirst(4)) : name
        return shown.first.map { String($0).uppercased() } ?? "?"
    }

    static let youColor = Color(draftHex: "#ffb861")
}

/// A round portrait: the commander's art (else the initial) in a ring for how far they've drafted; AI seats wear a tag.
struct DraftSeatPortrait: View {
    let seat: DraftSeat
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            // On a light page a taken seat is a disc of ink, so its bright letter and ring read; an open one is only hollow.
            Circle().fill(LookSkin.current.light && seat.kind != .open ? ArenaMenuStyle.text : ArenaMenuStyle.well(0.6))
            if seat.kind == .open {
                Circle().strokeBorder(ArenaMenuStyle.dim, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            } else {
                Group {
                    if let commander = seat.commander {
                        NativeCardArtworkView(name: commander, variant: .board, contentMode: .fill, artOnly: true) { _, _ in initial }
                    } else {
                        initial
                    }
                }
                .frame(width: size - 7, height: size - 7)
                .clipShape(Circle())
                Circle().stroke(seat.color.opacity(0.22), lineWidth: 2.5).padding(1.25)
                Circle().trim(from: 0, to: min(1, max(0, seat.progress)))
                    .stroke(seat.color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(1.25)
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            if seat.kind == .ai {
                Text(verbatim: "AI").font(ArenaMenuStyle.label(.plate(8), .heavy)).foregroundStyle(seat.color)
                    .padding(.horizontal, 3).padding(.vertical, LookSkin.look == .today ? 1 : 0)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(red: 0.05, green: 0.04, blue: 0.04)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(seat.color, lineWidth: 1))
                    .offset(x: 5, y: 4)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(seat.kind == .open ? String(localized: "Open seat") : seat.name)
    }

    private var initial: some View {
        Text(seat.initial).font(ArenaMenuStyle.title(size * 0.42, .bold)).foregroundStyle(seat.color)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LookSkin.current.light ? .clear : Color.black.opacity(0.4))
    }
}

struct DraftSeatRow: View {
    let seats: [DraftSeat]
    var size: CGFloat = 40
    /// Below zero the portraits overlap.
    var spacing: CGFloat = 10

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(seats) { DraftSeatPortrait(seat: $0, size: size) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("draft.seats")
    }
}

/// Thirteen dots: gold for the packs behind you, ember for this one.
struct DraftPackDots: View {
    let total: Int
    let current: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(1...max(1, total), id: \.self) { index in
                Circle()
                    .fill(index < current ? AnyShapeStyle(ArenaMenuStyle.gold)
                          : index == current ? AnyShapeStyle(ArenaMenuStyle.emberWord) : AnyShapeStyle(ArenaMenuStyle.veil(0.16)))
                    .frame(width: 7, height: 7)
                    .shadow(color: index == current ? ArenaMenuStyle.ember : .clear, radius: 3.5)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Pack \(min(current, total)) of \(total)"))
    }
}

/// How many you've chosen of how many to keep.
struct DraftKeepDots: View {
    let need: Int
    let chosen: Int

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                ForEach(0..<max(0, need), id: \.self) { index in
                    let on = index < chosen
                    Circle()
                        .fill(on ? ArenaMenuStyle.gold : Color.clear)
                        .overlay(Circle().strokeBorder(ArenaMenuStyle.gold.opacity(0.7), lineWidth: 1.5))
                        .frame(width: 11, height: 11)
                        .shadow(color: on ? ArenaMenuStyle.gold.opacity(0.8) : .clear, radius: 4)
                }
            }
            Text(String(localized: "\(chosen) of \(need)")).font(ArenaMenuStyle.title(16, .bold)).monospacedDigit()
                .foregroundStyle(ArenaMenuStyle.text).lineLimit(1).fixedSize()
        }
        .animation(.easeOut(duration: 0.15), value: chosen)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "\(chosen) of \(need) chosen"))
        .accessibilityIdentifier("draft.keepDots")
    }
}

/// The draft's backdrop: the dark ground, lit from above in the open pack's own colours, so the page changes with every booster.
struct DraftHaze: View {
    var look: PackLook = .commander

    var body: some View {
        if LookSkin.look == .today { today } else { looked }
    }

    /// A new look's own place, with a breath of the pack's colour in the dark ones.
    private var looked: some View {
        let foil = look.foil
        return ZStack {
            LookGround(page: .draft)
            if !LookSkin.current.light {
                EllipticalGradient(stops: [.init(color: foil.1.opacity(0.2), location: 0), .init(color: .clear, location: 1)],
                                   center: UnitPoint(x: 0.5, y: 0.34), startRadiusFraction: 0, endRadiusFraction: 0.6)
            }
        }
        .animation(.easeInOut(duration: 0.7), value: look)
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }

    private var today: some View {
        let foil = look.foil
        return ZStack {
            ArenaGlass.ground
            EllipticalGradient(stops: [.init(color: foil.1.opacity(0.42), location: 0), .init(color: foil.0.opacity(0.5), location: 0.42), .init(color: .clear, location: 1)],
                               center: UnitPoint(x: 0.5, y: 0.3), startRadiusFraction: 0, endRadiusFraction: 0.72)
            EllipticalGradient(stops: [.init(color: foil.0.opacity(0.55), location: 0), .init(color: .clear, location: 1)],
                               center: UnitPoint(x: 0.95, y: 0.95), startRadiusFraction: 0, endRadiusFraction: 0.5)
        }
        .animation(.easeInOut(duration: 0.7), value: look)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The one line along the top of every draft page: the way out, where you are, and what the page adds at the right.
struct DraftBar<Trailing: View>: View {
    let title: String
    var detail: String? = nil
    /// Packs behind you and the one you're on.
    var dots: (total: Int, current: Int)? = nil
    let compact: Bool
    let leave: () -> Void
    var symbol = "chevron.left"
    var identifier = "draft.leave"
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 4) {
            PlayBackButton(symbol: symbol, identifier: identifier, action: leave)
            VStack(alignment: .leading, spacing: 6) {
                DraftTitle(title: title, detail: detail)
                if let dots { DraftPackDots(total: dots.total, current: dots.current) }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.leading, 8).padding(.trailing, 14).frame(minHeight: 52)
    }
}

/// The app's own card back (brand-card-back: walnut, a gold frame line, the M mark), never the Magic back.
struct DraftCardBack: View {
    var body: some View {
        GeometryReader { proxy in
            if LookSkin.look == .today {
                Image("brand-card-back").resizable()
                    .clipShape(RoundedRectangle(cornerRadius: proxy.size.width * 0.05, style: .continuous))
            } else { LookCardBack() }
        }
        .accessibilityHidden(true)
    }
}

/// A draft page's head line: "Pack 3 of 13" in the serif, then a dimmer part.
struct DraftTitle: View {
    let title: String
    var detail: String? = nil

    @ViewBuilder var body: some View {
        if LookSkin.look == .today { today } else {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                LookTitle(text: title, size: 25)
                if let detail { Text(detail).font(ArenaMenuStyle.font(16, .semibold)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1).fixedSize() }
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        }
    }

    private var today: some View {
        (Text(title).foregroundStyle(ArenaMenuStyle.text)
         + Text(detail.map { " · \($0)" } ?? "").foregroundStyle(ArenaMenuStyle.dim))
            .font(ArenaMenuStyle.title(20, .bold))
            .lineLimit(1).minimumScaleFactor(0.7)
            .shadow(color: ArenaMenuStyle.shade.opacity(0.8), radius: 3, y: 2)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A draft page with nothing to draw yet, or nothing to go on with: it always has the way out.
struct DraftMessage: View {
    let text: String
    let close: () -> Void
    var again: (() -> Void)?

    var body: some View {
        VStack(spacing: 18) {
            Text(text).font(ArenaMenuStyle.font(17, .semibold)).foregroundStyle(ArenaMenuStyle.text).multilineTextAlignment(.center)
                .accessibilityIdentifier("draft.message")
            if let again {
                Button(String(localized: "New Draft"), action: again).buttonStyle(ArenaButtonStyle(fontSize: 18)).accessibilityIdentifier("draft.new")
            }
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topLeading) { PlayBackButton(identifier: "draft.leave", action: close).padding(.leading, 8).padding(.top, 2) }
        .background(DraftHaze())
    }
}
