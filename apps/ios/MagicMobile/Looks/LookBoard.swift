import SwiftUI

// Where today's board and the new looks part ways: the same facts go to today's drawing or to the look's.

/// A player on the table: today's medallion or the look's portrait.
struct ArenaSeatPortrait: View {
    let player: PlayerGameState
    let name: String
    let diameter: CGFloat
    let viewer: Bool
    let active: Bool
    var mark: LookPortraitModel.Mark = .none
    var commanderReady = false
    @Environment(\.look) private var look

    var body: some View {
        if look == .today {
            ArenaHeroMedallion(player: player, diameter: diameter, active: active,
                               glow: mark == .attackable ? ArenaPalette.attackGlow : mark == .target ? ArenaPalette.targetGlow : nil,
                               commanderReady: commanderReady)
        } else {
            BoardFXLife(playerID: player.playerId, life: player.life) { life in
                LookPortrait(model: LookPortraitModel(player: player, name: name, diameter: diameter, viewer: viewer, active: active, mark: mark,
                                                      commanderReady: commanderReady, shownLife: life))
            }
            .frame(width: diameter, height: diameter)
        }
    }
}

/// The opponent's name beside their portrait; the portrait speaks it for VoiceOver.
struct LookSeatName: View {
    let name: String
    var thinking = false
    var talk: ArenaSeatTalk? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(ArenaMenuStyle.title(18)).lineLimit(1).minimumScaleFactor(0.65).accessibilityHidden(true)
            if thinking {
                Text(String(localized: "Thinking…")).font(ArenaMenuStyle.font(13, .semibold)).lineLimit(1).fixedSize().opacity(0.85).transition(.opacity)
                    .accessibilityLabel("\(name) is thinking")
            }
        }
        // The Gate's table is pale stone by day and night; the other looks' tables are dark.
        .foregroundStyle(LookSkin.look == .gate ? GateStyle.ink : ArenaGlass.text)
        .shadow(color: LookSkin.look == .gate ? .white.opacity(0.7) : .black.opacity(0.8), radius: LookSkin.look == .gate ? 3 : 2)
        .opacity(talk?.speaks == true ? 0 : 1)
        .animation(.easeOut(duration: 0.2), value: thinking)
    }
}

/// The game menu's gear, today's on its glass disc or the look's own.
struct ArenaGear: View {
    @Environment(\.look) private var look

    var body: some View {
        if look == .today {
            // Arena's gear: a light symbol on a dark glass disc, no brass coin.
            Image(sign: "gearshape.fill").font(.system(size: 14, weight: .bold))
                .foregroundStyle(ArenaGlass.text)
                .frame(width: 30, height: 30)
                .background(Circle().fill(LinearGradient(colors: [ArenaGlass.top, ArenaGlass.bottom], startPoint: .top, endPoint: .bottom)))
                .overlay(Circle().strokeBorder(ArenaGlass.hairline, lineWidth: 1))
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
        } else {
            LookTableIcon(symbol: .menu)
        }
    }
}

/// The look's table, lit by the two commanders' colours.
struct LookTableHost: View {
    let yourTurn: Bool
    let seam: CGFloat
    @Environment(\.lookTint) private var yours
    @Environment(\.lookTheirTint) private var theirs

    var body: some View {
        LookTable(model: LookTableModel(yours: yours, theirs: theirs, yourTurn: yourTurn, seam: seam)).accessibilityHidden(true)
    }
}

/// Gives the board the two commanders' colours, `\.lookTint` and `\.lookTheirTint`. They come from the card list once a game, not
/// from the cards in view: a commander in a hidden zone must not change the light.
struct LookTints: ViewModifier {
    let look: AppLook
    let yours: [String]
    let theirs: [String]
    @State private var tints: (yours: LookTint, theirs: LookTint) = (.none, .none)

    func body(content: Content) -> some View {
        content
            .environment(\.lookTint, tints.yours)
            .environment(\.lookTheirTint, tints.theirs)
            .task(id: look == .today ? [] : yours + ["|"] + theirs) {
                guard look != .today else { return }
                let (yours, theirs) = (yours, theirs)
                tints = await Task.detached(priority: .userInitiated) { (Self.tint(yours), Self.tint(theirs)) }.value
            }
    }

    nonisolated private static func tint(_ commanders: [String]) -> LookTint {
        guard let catalogue = try? NativeDeckMetadataCatalogue.bundled() else { return .none }
        return LookTint(colors: Set(commanders.flatMap { catalogue.card(named: $0)?.colorIdentity ?? [] }))
    }
}

/// What the table wants from you, in the middle row where the phase stands.
struct LookCaption: View {
    @Environment(\.look) private var look
    let text: String

    var body: some View {
        // Only The Gate's table is pale enough for dark words.
        let dark = look == .gate
        GameRulesText(source: text, symbolSize: 20)
            .font(ArenaMenuStyle.font(16, .bold))
            .foregroundStyle(dark ? Color(red: 0.07, green: 0.125, blue: 0.235) : .white)
            .shadow(color: (dark ? Color.white : .black).opacity(0.85), radius: 2, y: dark ? 0 : 1)
            .lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
            .allowsHitTesting(false)
            .accessibilityIdentifier("board.arena.caption")
    }
}
