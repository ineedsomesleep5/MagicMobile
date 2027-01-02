import SwiftUI

// The parts of the board a look draws (docs/THEMES.md). Each part is a value that says what is true ("tapped, attacking, 3/2")
// and a view that hands it to the look's own drawing. The board keeps every rule, tap, sound and spoken label; a look's folder
// holds pictures only. A look that has no drawing of its own for a part gets Modern's.
//
// To add a look: Looks/<Name>/ with <Name>Table, <Name>Permanent, <Name>Portrait, <Name>Pile, <Name>Phase, <Name>BoardButton,
// each taking the value below, then its line in every switch here and its name in AppLook.built.

private struct LookKey: EnvironmentKey { static let defaultValue = AppLook.today }
private struct CardDesignKey: EnvironmentKey { static let defaultValue = CardDesign.look }

private struct LookTintKey: EnvironmentKey { static let defaultValue = LookTint.none }
private struct LookTheirTintKey: EnvironmentKey { static let defaultValue = LookTint.none }
private struct LookSeenKey: EnvironmentKey { static let defaultValue = LookPermanentModel.Seen.whole }

extension EnvironmentValues {
    /// Your commander's colours: what a look's counts, phase line and portrait ring wear.
    var lookTint: LookTint {
        get { self[LookTintKey.self] }
        set { self[LookTintKey.self] = newValue }
    }
    var lookTheirTint: LookTint {
        get { self[LookTheirTintKey.self] }
        set { self[LookTheirTintKey.self] = newValue }
    }

    /// How much of a row's cards looks out from behind the row in front (BoardField.Lane.behind).
    var lookSeen: LookPermanentModel.Seen {
        get { self[LookSeenKey.self] }
        set { self[LookSeenKey.self] = newValue }
    }

    /// Our own full-art cards or the printed ones, as the player chose.
    var cardDesign: CardDesign {
        get { self[CardDesignKey.self] }
        set { self[CardDesignKey.self] = newValue }
    }

    /// The look this view is drawn in. `.today` everywhere a new look has nothing to say (sideways, the Hearth board).
    var look: AppLook {
        get { self[LookKey.self] }
        set { self[LookKey.self] = newValue }
    }
}

// MARK: Permanent

/// A permanent on the table, and the front card of a pile.
struct LookPermanentModel {
    enum Mark: Equatable { case none, playable, payable, ability, target, selected, attacking, blocking }

    let card: ZoneCard
    let zoneName: String
    let size: CGSize
    var mark: Mark = .none
    var tapped = false
    /// A creature that came this turn and can't attack yet.
    var sick = false
    var commander = false
    /// How many alike stand here. From 2 a pile shows cards behind it and the number.
    var count = 1
    var seen: Seen = .whole
    /// On a full side the lands stand behind the row in front: only their foot (your side) or their head (theirs) looks out, so
    /// high. The number belongs there.
    enum Seen: Equatable { case whole, foot(CGFloat), head(CGFloat) }

    var name: String { card.card.name }
    var isLand: Bool { card.card.isLand && !card.isCreature }
    var isToken: Bool { card.card.isToken == true || card.card.typeLine.localizedCaseInsensitiveContains("token") }
    var tint: LookTint { LookTint(card: card.card) }
    /// Power and toughness, or loyalty, or defense: what stands in the lower right corner.
    var stats: Stats? {
        if card.showsPowerToughness, let power = card.displayPower, let toughness = card.displayToughness {
            return .body(power: power, toughness: toughness, hurt: (card.damage ?? 0) > 0)
        }
        guard !card.isCreature else { return nil }
        let battle = card.card.typeLine.localizedCaseInsensitiveContains("battle")
        guard card.card.isPlaneswalker || battle,
              let value = card.counters?.first(where: { $0.key.lowercased().contains(battle ? "defense" : "loyalty") })?.value else { return nil }
        return battle ? .defense(value) : .loyalty(value)
    }
    enum Stats: Equatable {
        case body(power: String, toughness: String, hurt: Bool), loyalty(Int), defense(Int)
    }
    /// The counters besides the one `stats` already shows.
    var counters: [CardCounterBadge] {
        let shown: String? = switch stats { case .loyalty: "loyalty"; case .defense: "defense"; default: nil }
        return card.counterBadges.filter { badge in shown.map { !badge.name.lowercased().contains($0) } ?? true }
    }
    /// Keyword icons XMage shows for it.
    var keywords: [XmageCardIcon] { card.visibleXmageIcons }
}

/// A permanent, drawn by the look. Fills `model.size`; what stands outside (piles behind it, glows) hangs over.
struct LookPermanent: View {
    let model: LookPermanentModel
    @Environment(\.look) private var look

    var body: some View {
        switch look {
        case .ink: InkPermanent(model: model)
        case .arcana: ArcanaPermanent(model: model)
        case .tavern: InnPermanent(model: model)
        case .observatory: ObservatoryPermanent(model: model)
        case .ember: EmberPermanent(model: model)
        case .gate: GatePermanent(model: model)
        default: ModernPermanent(model: model)
        }
    }
}

// MARK: The season pass's gold

/// What the pass's gold does to your cards in every look: a thin line of gold round each (the gilded deck), a slow gold light over your
/// commander (the gilded foil). A land keeps its border, which says what it makes.
struct LookGold: Equatable {
    var foil = false, edge = false

    static var yours: LookGold { LookGold(foil: SeasonPass.gilded(), edge: SeasonPass.gildedDeck()) }
    static let color = Color(hex: 0xF2C55C)
    static let line = LinearGradient(stops: [.init(color: Color(hex: 0xFFF6D2), location: 0), .init(color: Color(hex: 0xE8B34B), location: 0.35), .init(color: Color(hex: 0xA9731F), location: 0.7),
                                             .init(color: Color(hex: 0xFFDF92), location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)
}
extension EnvironmentValues {
    /// Set by the row your permanents stand in.
    @Entry var lookGold = LookGold()
}

/// The gold on one card, in the outline its look gives it. `line` off where the look draws the line round its frame itself.
struct LookGilt<Outline: InsettableShape>: View {
    let outline: Outline
    let model: LookPermanentModel
    var line = true
    @Environment(\.lookGold) private var gold

    var body: some View {
        if !model.isLand, !model.card.isPhasedOut, gold != LookGold() {
            ZStack {
                if gold.foil, model.commander { ArenaCommanderFoil(cornerRadius: 0, gilded: true).clipShape(outline) }
                if gold.edge, line { outline.strokeBorder(LookGold.line, lineWidth: max(1.2, model.size.width * 0.02)) }
            }
            .frame(width: model.size.width, height: model.size.height)
            .allowsHitTesting(false)
        }
    }
}

// MARK: Players

struct LookPortraitModel {
    let player: PlayerGameState
    let name: String
    let diameter: CGFloat
    let viewer: Bool
    /// It is this player's turn.
    var active = false
    var mark: Mark = .none
    /// Their commander can be cast now.
    var commanderReady = false
    enum Mark: Equatable { case none, attackable, target }

    /// What the number says while hits are still on their way (BoardFXLife); nil once they have landed.
    var shownLife: Int?

    var life: Int { shownLife ?? player.life }
    var low: Bool { life <= 10 }
    /// Out once the last hit has landed.
    var out: Bool { player.isOut && life == player.life }
}

struct LookPortrait: View {
    let model: LookPortraitModel
    @Environment(\.look) private var look

    var body: some View {
        switch look {
        case .ink: InkPortrait(model: model)
        case .arcana: ArcanaPortrait(model: model)
        case .tavern: InnPortrait(model: model)
        case .observatory: ObservatoryPortrait(model: model)
        case .ember: EmberPortrait(model: model)
        case .gate: GatePortrait(model: model)
        default: ModernPortrait(model: model)
        }
    }
}

// MARK: Piles

struct LookPileModel {
    enum Kind: Equatable { case library, graveyard, exile }
    let kind: Kind
    let count: Int
    let size: CGSize
    let viewer: Bool
    /// The top card where it may be seen.
    var top: ZoneCard? = nil
    var sleeve: String? = nil
}

struct LookPile: View {
    let model: LookPileModel
    @Environment(\.look) private var look

    var body: some View {
        switch look {
        case .ink: InkPile(model: model)
        case .arcana: ArcanaPile(model: model)
        case .tavern: InnPile(model: model)
        case .observatory: ObservatoryPile(model: model)
        case .ember: EmberPile(model: model)
        case .gate: GatePile(model: model)
        default: ModernPile(model: model)
        }
    }
}

// MARK: The middle row

struct LookPhaseModel: Equatable {
    /// "Main phase", "Combat", "Blockers", "Main phase 2".
    let title: String
    let turn: Int
    /// Where in the turn it is: 0 at its start, 1 at its end.
    let progress: Double
    let yours: Bool
    let width: CGFloat

    /// The words for XMage's steps, and how far along the turn they are.
    static func describe(step: String?) -> (title: String, progress: Double) {
        switch (step ?? "").lowercased().replacingOccurrences(of: "_", with: "-") {
        case "beginning", "untap": (String(localized: "Untap"), 0.04)
        case "upkeep": (String(localized: "Upkeep"), 0.1)
        case "draw": (String(localized: "Draw"), 0.18)
        case "precombat-main", "main1": (String(localized: "Main phase"), 0.36)
        case "combat", "begin-combat", "declare-attackers": (String(localized: "Combat"), 0.52)
        case "declare-blockers": (String(localized: "Blockers"), 0.6)
        case "first-combat-damage", "first-strike-damage", "combat-damage": (String(localized: "Damage"), 0.68)
        case "end-combat": (String(localized: "End of combat"), 0.74)
        case "postcombat-main", "main2": (String(localized: "Main phase 2"), 0.86)
        case "ending", "end", "end-turn", "cleanup": (String(localized: "End step"), 1)
        default: ("", 0)
        }
    }
}

struct LookPhase: View {
    let model: LookPhaseModel
    @Environment(\.look) private var look

    var body: some View {
        switch look {
        case .ink: InkPhase(model: model)
        case .arcana: ArcanaPhase(model: model)
        case .tavern: InnPhase(model: model)
        case .observatory: ObservatoryPhase(model: model)
        case .ember: EmberPhase(model: model)
        case .gate: GatePhase(model: model)
        default: ModernPhase(model: model)
        }
    }
}

/// A button of the middle row: the main one, the second one, a round one with a symbol, or words that wait.
struct LookBoardButtonStyle: ButtonStyle {
    enum Role: Equatable { case main, second, round, waiting }
    let role: Role
    /// The round skip button while the table skips for you.
    var lit = false

    func makeBody(configuration: Configuration) -> some View {
        LookBoardButton(role: role, lit: lit, pressed: configuration.isPressed, label: AnyView(configuration.label))
            .pressSound(.uiTap, isPressed: configuration.isPressed)
    }
}

struct LookBoardButton: View {
    let role: LookBoardButtonStyle.Role
    let lit: Bool
    let pressed: Bool
    let label: AnyView
    @Environment(\.look) private var look
    @Environment(\.isEnabled) private var enabled

    var body: some View { face.contentShape(Rectangle()) }

    @ViewBuilder private var face: some View {
        switch look {
        case .ink: InkBoardButton(role: role, lit: lit, pressed: pressed, enabled: enabled, label: label)
        case .arcana: ArcanaBoardButton(role: role, lit: lit, pressed: pressed, enabled: enabled, label: label)
        case .tavern: InnBoardButton(role: role, lit: lit, pressed: pressed, enabled: enabled, label: label)
        case .observatory: ObservatoryBoardButton(role: role, lit: lit, pressed: pressed, enabled: enabled, label: label)
        case .ember: EmberBoardButton(role: role, lit: lit, pressed: pressed, enabled: enabled, label: label)
        case .gate: GateBoardButton(role: role, lit: lit, pressed: pressed, enabled: enabled, label: label)
        default: ModernBoardButton(role: role, lit: lit, pressed: pressed, enabled: enabled, label: label)
        }
    }
}

/// A board button's words: one line, or a second smaller one that says where it leads.
struct LookBoardButtonLabel: View {
    let title: String
    var subtitle: String? = nil
    @Environment(\.look) private var look

    var body: some View {
        switch look {
        case .ink: InkBoardButtonLabel(title: title, subtitle: subtitle)
        case .arcana: ArcanaBoardButtonLabel(title: title, subtitle: subtitle)
        case .tavern: InnBoardButtonLabel(title: title, subtitle: subtitle)
        case .observatory: ObservatoryBoardButtonLabel(title: title, subtitle: subtitle)
        case .ember: EmberBoardButtonLabel(title: title, subtitle: subtitle)
        case .gate: GateBoardButtonLabel(title: title, subtitle: subtitle)
        default: ModernBoardButtonLabel(title: title, subtitle: subtitle)
        }
    }
}

// MARK: The table

struct LookTableModel: Equatable {
    /// The colours of the two commanders, which light the two halves.
    let yours: LookTint
    let theirs: LookTint
    let yourTurn: Bool
    /// The middle of the table, in screen points.
    let seam: CGFloat
}

struct LookTable: View {
    let model: LookTableModel
    @Environment(\.look) private var look

    var body: some View {
        switch look {
        case .ink: InkTable(model: model)
        case .arcana: ArcanaTable(model: model)
        case .tavern: InnTable(model: model)
        case .observatory: ObservatoryTable(model: model)
        case .ember: EmberTable(model: model)
        case .gate: GateTable(model: model)
        default: ModernTable(model: model)
        }
    }
}

/// The game menu's gear, the chat bubble and other quiet symbols on the table.
struct LookTableIcon: View {
    enum Symbol: Equatable { case menu, chat }
    let symbol: Symbol
    @Environment(\.look) private var look

    var body: some View {
        switch look {
        case .ink: InkTableIcon(symbol: symbol)
        case .arcana: ArcanaTableIcon(symbol: symbol)
        case .tavern: InnTableIcon(symbol: symbol)
        case .observatory: ObservatoryTableIcon(symbol: symbol)
        case .ember: EmberTableIcon(symbol: symbol)
        case .gate: GateTableIcon(symbol: symbol)
        default: ModernTableIcon(symbol: symbol)
        }
    }
}

// MARK: Shared by every look

/// A hand card's cost down its left edge, under the name, because the next card covers the printed one (Caleb, 2026-12-31).
/// The app's own mana symbols, never redrawn. Lands and lifted cards need none.
struct LookCostStrip: View {
    let cost: String?
    let cardWidth: CGFloat

    var body: some View {
        let symbols = HandManaCost.symbols(cost ?? "").filter { $0 != "//" }
        let size = cardWidth * (symbols.count > 3 ? 0.118 : 0.145)
        VStack(spacing: cardWidth * 0.02) {
            ForEach(Array(symbols.prefix(6).enumerated()), id: \.offset) { _, symbol in
                ManaSymbolView(symbol: symbol, size: size)
                    .background(Circle().fill(.black.opacity(0.72)).padding(-1))
                    .shadow(color: .black.opacity(0.55), radius: 2, y: 1)
            }
        }
        .padding(.leading, cardWidth * 0.062).padding(.top, cardWidth * 0.185)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
