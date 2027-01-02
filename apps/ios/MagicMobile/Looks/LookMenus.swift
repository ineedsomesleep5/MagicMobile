import SwiftUI

// The parts of a menu a look draws (docs/THEMES.md), like LookParts for the board. The app decides what a page holds and what a
// touch does; a look decides how it is drawn. The app's own buttons carry the accessibility and the names UI tests press, so a
// look only gives them a face (`LookHomeButton`, `LookTab`, `LookHeaderButton`). Colours and letters come from LookSkin.
// Today's look never comes here: its drawing stays in the menu kit.

/// Which page a ground is under.
/// `settings`: every page opened over another (Settings, Friends, News, Downloads, How to play). `sheet`: a large panel in a game.
enum LookPage: Hashable { case home, decks, play, tables, ranked, profile, draft, room, settings, sheet, choice }

/// What you were doing behind a question: today's blur, or the look's own ground, closed: Home read through a report's words.
struct PageVeil: View {
    let haze: Double

    var body: some View {
        if LookSkin.look == .today { Rectangle().fill(.ultraThinMaterial).overlay(ArenaMenuStyle.haze(haze)) } else { LookGround(page: .choice) }
    }
}

/// A page's ground in any look, today's flat one included, to every edge.
struct PageGround: View {
    var page: LookPage = .sheet

    var body: some View {
        Group { if LookSkin.look == .today { ArenaGlass.ground } else { LookGround(page: page) } }.ignoresSafeArea()
    }
}

/// What stands behind a whole page. Drawn once, still, reaching every edge.
struct LookGround: View {
    var page: LookPage = .sheet

    var body: some View {
        Group {
            // Over a dimmed table a light look's sheet is its night; the Gate draws its own.
            if LookSkin.night, LookSkin.look != .gate { ArenaGlass.ground } else { switch LookSkin.look {
            case .ink: InkGround(page: page)
            case .arcana: ArcanaGround(page: page)
            case .tavern: InnGround(page: page)
            case .observatory: ObservatoryGround(page: page)
            case .ember: EmberGround(page: page)
            case .gate: GateGround(page: page)
            default: ModernGround(page: page)
            } }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: Buttons

struct LookMenuButtonModel {
    /// primary: the one call to action. secondary: the other choice. danger: delete, leave. quiet: words only. cool: a friend's.
    var kind: ArenaButtonKind = .primary
    /// Already the look's own title or label font, at the size the page wants.
    var font: Font
    var pressed = false
    var enabled = true
    /// Fill the frame (a pill in a 44 pt target keeps `inset` free above and below); otherwise hug the words with `pad` beside
    /// them and `inset` above and below.
    var fills = true
    var inset: CGFloat = 0
    var pad: CGFloat = 16
    /// Play itself, the largest button there is.
    var play = false
}

struct LookMenuButton: View {
    let model: LookMenuButtonModel
    let label: AnyView

    var body: some View {
        switch LookSkin.look {
        case .ink: InkMenuButton(model: model, label: label)
        case .arcana: ArcanaMenuButton(model: model, label: label)
        case .tavern: InnMenuButton(model: model, label: label)
        case .observatory: ObservatoryMenuButton(model: model, label: label)
        case .ember: EmberMenuButton(model: model, label: label)
        case .gate: GateMenuButton(model: model, label: label)
        default: ModernMenuButton(model: model, label: label)
        }
    }
}

/// The face of a small round button: back, close, search, friends, settings. 40 points in a 44 point touch.
struct LookIconFace: View {
    let symbol: String
    var lit = false

    var body: some View {
        switch LookSkin.look {
        case .ink: InkIconFace(symbol: symbol, lit: lit)
        case .arcana: ArcanaIconFace(symbol: symbol, lit: lit)
        case .tavern: InnIconFace(symbol: symbol, lit: lit)
        case .observatory: ObservatoryIconFace(symbol: symbol, lit: lit)
        case .ember: EmberIconFace(symbol: symbol, lit: lit)
        case .gate: GateIconFace(symbol: symbol, lit: lit)
        default: ModernIconFace(symbol: symbol, lit: lit)
        }
    }
}

/// A close button's face: the look's own, or the one this place has always had.
struct LookClose<Old: View>: View {
    @ViewBuilder let old: Old

    var body: some View {
        if LookSkin.look == .today { old } else { LookIconFace(symbol: "xmark").frame(width: 44, height: 44).contentShape(Rectangle()) }
    }
}

// MARK: Words

/// A page's or a sheet's own title.
struct LookTitle: View {
    let text: String
    var size: CGFloat = 30

    var body: some View {
        switch LookSkin.look {
        case .ink: InkTitle(text: text, size: size)
        case .arcana: ArcanaTitle(text: text, size: size)
        case .tavern: InnTitle(text: text, size: size)
        case .observatory: ObservatoryTitle(text: text, size: size)
        case .ember: EmberTitle(text: text, size: size)
        case .gate: GateTitle(text: text, size: size)
        default: ModernTitle(text: text, size: size)
        }
    }
}

/// One word of a choice, chosen or not ("Easy, Medium, Hard", "Mine, Included", "1 2 3"). It hugs its word; the app gives it the
/// touch and the room around it.
struct LookWord: View {
    let title: String
    let on: Bool
    var size: CGFloat = 17

    var body: some View {
        switch LookSkin.look {
        case .ink: InkWord(title: title, on: on, size: size)
        case .arcana: ArcanaWord(title: title, on: on, size: size)
        case .tavern: InnWord(title: title, on: on, size: size)
        case .observatory: ObservatoryWord(title: title, on: on, size: size)
        case .ember: EmberWord(title: title, on: on, size: size)
        case .gate: GateWord(title: title, on: on, size: size)
        default: ModernWord(title: title, on: on, size: size)
        }
    }
}

// MARK: Controls

/// A switch, 50 by 30.
struct LookSwitch: View {
    let isOn: Bool

    var body: some View {
        switch LookSkin.look {
        case .ink: InkSwitch(isOn: isOn)
        case .arcana: ArcanaSwitch(isOn: isOn)
        case .tavern: InnSwitch(isOn: isOn)
        case .observatory: ObservatorySwitch(isOn: isOn)
        case .ember: EmberSwitch(isOn: isOn)
        case .gate: GateSwitch(isOn: isOn)
        default: ModernSwitch(isOn: isOn)
        }
    }
}

/// A slider's line and knob, filling 32 points of height. The knob is 16 wide at the ends of its travel, where the touch expects it.
struct LookSlider: View {
    let fraction: CGFloat

    var body: some View {
        switch LookSkin.look {
        case .ink: InkSlider(fraction: fraction)
        case .arcana: ArcanaSlider(fraction: fraction)
        case .tavern: InnSlider(fraction: fraction)
        case .observatory: ObservatorySlider(fraction: fraction)
        case .ember: EmberSlider(fraction: fraction)
        case .gate: GateSlider(fraction: fraction)
        default: ModernSlider(fraction: fraction)
        }
    }
}

/// How far along something is, 6 points high.
struct LookBar: View {
    let share: Double
    let tint: Color

    var body: some View {
        switch LookSkin.look {
        case .ink: InkBar(share: share, tint: tint)
        case .arcana: ArcanaBar(share: share, tint: tint)
        case .tavern: InnBar(share: share, tint: tint)
        case .observatory: ObservatoryBar(share: share, tint: tint)
        case .ember: EmberBar(share: share, tint: tint)
        case .gate: GateBar(share: share, tint: tint)
        default: ModernBar(share: share, tint: tint)
        }
    }
}

// MARK: Decks

struct LookDeckTileModel {
    let name: String
    let commander: String?
    let colors: [String]
    /// Its record ("12 wins, 5 losses"), or the commander when the deck has another name. Only on the Decks page.
    var detail: String?
    /// "Playing", "Needs fixes", "New".
    var tag: String?
    var bracket: CommanderBracket?
    /// On the Decks page the chosen deck's picture is taller than the rest.
    var chosen = false
    var art: CardArtSelection = .active
}

/// A deck as a picture: its commander's art with its name, its colours as mana symbols. It fills the frame it is given, from 96 by
/// 104 in a grid to 400 by 190 on the Decks page.
struct LookDeckTile: View {
    let model: LookDeckTileModel

    var body: some View {
        switch LookSkin.look {
        case .ink: InkDeckTile(model: model)
        case .arcana: ArcanaDeckTile(model: model)
        case .tavern: InnDeckTile(model: model)
        case .observatory: ObservatoryDeckTile(model: model)
        case .ember: EmberDeckTile(model: model)
        case .gate: GateDeckTile(model: model)
        default: ModernDeckTile(model: model)
        }
    }
}

// MARK: The head and the foot of a page

struct LookHeaderModel {
    /// Your name on Home, the page's name elsewhere.
    let title: String
    let home: Bool
    let name: String
    let rank: RankPosition?
    let rankTitle: String?
    var friendsOnline = 0
    var unread = false
    /// The panel that is open lights its icon ("menu.friends", "menu.settings").
    var lit: String?
    let profile: () -> Void
    let friends: () -> Void
    let settings: () -> Void
}

/// The head of every upright page, ArenaMenuStyle.barHeight high under the status bar.
struct LookHeader: View {
    let model: LookHeaderModel

    var body: some View {
        switch LookSkin.look {
        case .ink: InkHeader(model: model)
        case .arcana: ArcanaHeader(model: model)
        case .tavern: InnHeader(model: model)
        case .observatory: ObservatoryHeader(model: model)
        case .ember: EmberHeader(model: model)
        case .gate: GateHeader(model: model)
        default: ModernHeader(model: model)
        }
    }
}

/// The header's three buttons; a look gives each its face.
struct LookHeaderButton<Face: View>: View {
    enum Role { case profile, friends, settings }
    let role: Role
    let model: LookHeaderModel
    @ViewBuilder let face: () -> Face

    var body: some View {
        switch role {
        case .profile:
            Button { GameAudio.shared.play(.uiOpen); model.profile() } label: { face().frame(minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(BrandPressStyle()).accessibilityElement(children: .combine)
                .accessibilityHint(String(localized: "Opens your profile")).accessibilityIdentifier("home.profile")
        case .friends:
            Button { GameAudio.shared.play(.uiOpen); model.friends() } label: { face().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(BrandPressStyle()).accessibilityLabel(String(localized: "Friends and messages"))
                .accessibilityValue(model.unread ? String(localized: "New") : "").accessibilityIdentifier("menu.friends")
        case .settings:
            Button { GameAudio.shared.play(.uiOpen); model.settings() } label: { face().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(BrandPressStyle()).accessibilityLabel(String(localized: "Settings")).accessibilityIdentifier("menu.settings")
        }
    }
}

/// The pages along the foot of an upright phone, ArenaBottomBar.height high over the home bar.
struct LookTabBar: View {
    static let tabs: [ArenaMenuTab] = [.home, .decks, .tables, .ranked, .profile]
    let selected: ArenaMenuTab?
    let select: (ArenaMenuTab) -> Void

    var body: some View {
        switch LookSkin.look {
        case .ink: InkTabBar(selected: selected, select: select)
        case .arcana: ArcanaTabBar(selected: selected, select: select)
        case .tavern: InnTabBar(selected: selected, select: select)
        case .observatory: ObservatoryTabBar(selected: selected, select: select)
        case .ember: EmberTabBar(selected: selected, select: select)
        case .gate: GateTabBar(selected: selected, select: select)
        default: ModernTabBar(selected: selected, select: select)
        }
    }
}

/// One page's button in the foot bar; a look gives it its face.
struct LookTab<Face: View>: View {
    let tab: ArenaMenuTab
    let lit: Bool
    let select: (ArenaMenuTab) -> Void
    @ViewBuilder let face: () -> Face

    var body: some View {
        Button {
            guard !lit else { return }
            GameAudio.shared.play(.uiTap)
            select(tab)
        } label: { face().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
            .buttonStyle(BrandPressStyle()).accessibilityLabel(tab.title)
            .accessibilityAddTraits(lit ? [.isSelected] : []).accessibilityIdentifier(tab.identifier)
    }
}

// MARK: Home

/// The home page between the status bar and the foot bar, header included. `content` holds what is on, the ways in, your deck, the
/// season pass and your rank; every one of them must be reachable.
struct LookHome: View {
    let content: ArenaHomeContent
    let size: CGSize
    let chooseDeck: () -> Void

    var body: some View {
        switch LookSkin.look {
        case .ink: InkHome(content: content, size: size, chooseDeck: chooseDeck)
        case .arcana: ArcanaHome(content: content, size: size, chooseDeck: chooseDeck)
        case .tavern: InnHome(content: content, size: size, chooseDeck: chooseDeck)
        case .observatory: ObservatoryHome(content: content, size: size, chooseDeck: chooseDeck)
        case .ember: EmberHome(content: content, size: size, chooseDeck: chooseDeck)
        case .gate: GateHome(content: content, size: size, chooseDeck: chooseDeck)
        default: ModernHome(content: content, size: size, chooseDeck: chooseDeck)
        }
    }
}

/// A button of the home page; a look gives it its face.
struct LookHomeButton<Face: View>: View {
    enum Role {
        case play, deck(() -> Void), pass, rank
        case tile(ArenaHomeTile), feature(ArenaFeature), dismiss(ArenaFeature)
    }
    let role: Role
    let content: ArenaHomeContent
    @ViewBuilder let face: () -> Face

    var body: some View {
        switch role {
        case .play: button("menu.play", sound: .menuPlay, content.play).accessibilityLabel(String(localized: "Play"))
        case .deck(let choose): button("home.deck", choose).accessibilityHint(String(localized: "Changes the deck you play"))
        case .pass: button("home.pass", content.openPass)
        case .rank: button("home.rank", content.openPass)
        case .tile(let tile): button("home.tile.\(tile.id)", tile.action).accessibilityLabel(tile.title)
        case .feature(let feature): button("home.feature.\(feature.id)", feature.action)
        case .dismiss(let feature):
            button("home.feature.\(feature.id).dismiss", sound: .uiTap) { withAnimation(.easeOut(duration: 0.2)) { feature.dismiss?() } }
                .accessibilityLabel(String(localized: "Hide \(feature.title)"))
        }
    }

    private func button(_ identifier: String, sound: GameSound = .uiOpen, _ action: @escaping () -> Void) -> some View {
        Button { GameAudio.shared.play(sound); action() } label: { face().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
            .buttonStyle(BrandPressStyle()).accessibilityElement(children: .combine).accessibilityIdentifier(identifier)
    }
}

/// What an event's countdown says, redrawn only when its words change.
struct LookCountdown<Face: View>: View {
    let end: Date
    @ViewBuilder let face: (String) -> Face

    var body: some View {
        TimelineView(CountdownSchedule(end: end)) { face(HomeEvent.countdownText(end.timeIntervalSince($0.date))) }
    }
}

// MARK: The end of a game

struct LookResultModel {
    enum Outcome { case victory, defeat, draw }
    let outcome: Outcome
    /// The card that did the work when you won, the commander who beat you when you lost, else your own commander.
    let figure: String
    /// That card as it was in the game, when it was one: a token has no card of its own.
    var card: ZoneCard?
    /// False for the first moment, so the picture can settle in.
    let landed: Bool
    /// The phone on its side: the picture has the left of the page and the words the right. Nil upright.
    var aside: Aside?
    /// The clock's height over the page.
    var above: CGFloat = 0
    /// Upright: where the numbers begin, once they are there.
    var numbers: CGFloat?

    struct Aside {
        /// Where the figure's middle stands.
        let spot: CGPoint
        /// Where the words, the numbers and the buttons stand; the picture has sunk into the ground before it.
        let words: CGRect

        init(_ size: CGSize, inset: CGFloat) {
            let inset = max(inset, 24), wide = min(420, (size.width - 2 * inset) * 0.54), left = size.width - inset - wide
            spot = CGPoint(x: (inset * 0.4 + left - 12) / 2, y: size.height / 2)
            words = CGRect(x: left, y: 0, width: wide, height: size.height)
        }
    }
}

/// The whole screen behind the result: the figure over the look's own scene, falling quiet towards the foot, where the word, your
/// rank, the game's numbers and the two buttons stand (from about 55% of the height down). On a phone on its side the figure stands at
/// the left and the ground is quiet under `aside.words`.
struct LookResultGround: View {
    let model: LookResultModel

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkResultGround(model: model)
            case .arcana: ArcanaResultGround(model: model)
            case .tavern: InnResultGround(model: model)
            case .observatory: ObservatoryResultGround(model: model)
            case .ember: EmberResultGround(model: model)
            case .gate: GateResultGround(model: model)
            default: ModernResultGround(model: model)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// "Victory", "Defeat" or "Draw", as large as the look says it: up to about 84 points, never wider than the screen.
struct LookResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome
    /// Smaller in the column beside the picture.
    var scale: CGFloat = 1

    var body: some View {
        switch LookSkin.look {
        case .ink: InkResultWord(word: word, outcome: outcome, scale: scale)
        case .arcana: ArcanaResultWord(word: word, outcome: outcome, scale: scale)
        case .tavern: InnResultWord(word: word, outcome: outcome, scale: scale)
        case .observatory: ObservatoryResultWord(word: word, outcome: outcome, scale: scale)
        case .ember: EmberResultWord(word: word, outcome: outcome)
        case .gate: GateResultWord(word: word, outcome: outcome, scale: scale)
        default: ModernResultWord(word: word, outcome: outcome, scale: scale)
        }
    }
}

/// The soft light or dark round the result's word. It lies round the finished word, never in `LookResultWord`: the letters that land are
/// cut from that, and a wide shadow would be cut with them.
struct LookResultHalo: ViewModifier {
    let outcome: LookResultModel.Outcome

    func body(content: Content) -> some View {
        switch LookSkin.look {
        case .ink, .ember: content
        // The sun's rays may stand behind it.
        case .arcana: content.shadow(color: paper, radius: 5).shadow(color: paper, radius: 8)
        case .tavern: content.shadow(color: InnStyle.night.opacity(0.9), radius: 7, y: 2)
        case .observatory: content.shadow(color: outcome == .victory ? ObservatoryStyle.glow.opacity(0.45) : ObservatoryStyle.shade.opacity(0.8), radius: 14)
        // Dark words in their own light: the figure may stand behind them.
        case .gate: content.shadow(color: .white.opacity(0.95), radius: 3).shadow(color: outcome == .victory ? Color(hex: 0xFFE9A8) : .white.opacity(0.7), radius: 10)
        default: content.shadow(color: ModernStyle.ground.opacity(0.85), radius: 6, y: 2)
        }
    }

    private var paper: Color { Color(hex: outcome == .defeat ? 0xD9DFEB : ArcanaStyle.paper) }
}

// MARK: The deck's own cards

/// Six of the chosen deck's cards for a fan or a spread on Home: its dearest spells and creatures, never lands. Empty for a moment
/// after launch and for a deck whose cards aren't known, so draw card backs until then.
struct LookDeckCards<Cards: View>: View {
    let deck: DeckList?
    @ViewBuilder let cards: ([String]) -> Cards
    @State private var names: [String] = []

    var body: some View {
        cards(names).task(id: deck) {
            guard let deck else { names = []; return }
            names = await Task.detached(priority: .utility) { lookBestCards(deck) }.value
        }
    }
}

private func lookBestCards(_ deck: DeckList) -> [String] {
    guard let catalogue = try? NativeDeckMetadataCatalogue.bundled() else { return [] }
    return deck.entries.compactMap { entry -> (name: String, value: Double)? in
        guard let card = catalogue.card(named: entry.cardName), let types = card.types, !types.contains("LAND"), let value = card.manaValue else { return nil }
        return (entry.cardName, value)
    }
    .sorted { $0.value == $1.value ? $0.name < $1.name : $0.value > $1.value }
    .prefix(6).map(\.name)
}
