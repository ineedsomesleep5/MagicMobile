import SwiftUI

// What a look lays out itself (docs/THEMES.md; Caleb, 2026-12-31: "each one should have more of a style, like it should affect the
// layout, the menu, the decks that you choose"). The app says what is on the page and hands over its own working controls; a look
// decides what a deck is in its world, where everything stands and how you move through it. Upright phones only: sideways every look
// keeps the app's own layout.

// MARK: Your decks

struct LookDeck: Identifiable {
    let id: String
    /// The deck you play with.
    let playing: Bool
    /// The deck that stands open (`tile.chosen`).
    let open: Bool
    private let made: Made

    /// Name, commander, colours, record or commander ("12 wins, 5 losses"), a word ("Playing", "Needs fixes", "New"), bracket, art.
    /// Worked out when it is first asked for, so ask only for the decks on screen: use `open`, not `tile.chosen`, to look through them all.
    var tile: LookDeckTileModel { made.tile }

    init(id: String, tile: @autoclosure @escaping () -> LookDeckTileModel, playing: Bool = false, open: Bool? = nil) {
        self.id = id; self.playing = playing; made = Made(tile); self.open = open ?? made.tile.chosen
    }

    private final class Made {
        private let make: () -> LookDeckTileModel
        lazy var tile = make()
        init(_ make: @escaping () -> LookDeckTileModel) { self.make = make }
    }
}

/// The Decks page (`library`) and the deck chooser over the Play page (`chooser`).
struct LookDecksModel {
    enum Place { case library, chooser }
    /// "My decks", "Included", "Official"; no title when only one kind shows. There can be more than two hundred decks: draw lazily.
    struct Group: Identifiable { let title: String?; let decks: [LookDeck]; var id: String { title ?? "all" } }

    let place: Place
    /// "Decks" or "Your decks".
    let title: String
    let groups: [Group]
    /// The app's button round a deck's face: the first tap opens a deck on this page, a second its cards; in the chooser a tap takes
    /// it. It carries the long press, the sounds and the names tests press. Use `LookDeckButton`.
    let touch: (LookDeck, AnyView) -> AnyView
    /// Opens a deck on this page without a tap: a swipe to the next one. Nil in the chooser, where only a tap takes a deck.
    var turn: ((LookDeck) -> Void)?
    /// The open deck's own controls, in the look's button style; each fills the frame it is given. Library only.
    var edit: AnyView?
    var play: AnyView?
    /// Favourite, more, its sleeve: three small round buttons in a row, 44 high.
    var tools: AnyView?
    /// The page's controls. `search` fills its width, 44 high; `narrow` (sort and filter) and `importDeck` are round, 44 wide;
    /// `newDeck` is a button that hugs its words; `close` is the chooser's.
    var search: AnyView?
    var narrow: AnyView?
    var importDeck: AnyView?
    var newDeck: AnyView?
    var close: AnyView?
    /// All, Mine, Included, Official, Favourites. Draw each in a `LookOptionButton`.
    var filters: [LookOption] = []
    /// Notices, "Clear" and "No matching decks", as wide as the page; no height while there is nothing to say.
    var notice = AnyView(EmptyView())

    var open: LookDeck? { groups.lazy.flatMap(\.decks).first(where: \.open) }
}

struct LookDeckButton<Face: View>: View {
    let deck: LookDeck
    let model: LookDecksModel
    @ViewBuilder let face: () -> Face

    var body: some View { model.touch(deck, AnyView(face().contentShape(Rectangle()))) }
}

/// The whole page under the header and over the foot bar.
struct LookDecksPage: View {
    let model: LookDecksModel
    let size: CGSize

    var body: some View {
        switch LookSkin.look {
        case .ink: InkDecksPage(model: model, size: size)
        case .arcana: ArcanaDecksPage(model: model, size: size)
        case .tavern: InnDecksPage(model: model, size: size)
        case .observatory: ObservatoryDecksPage(model: model, size: size)
        case .ember: EmberDecksPage(model: model, size: size)
        case .gate: GateDecksPage(model: model, size: size)
        default: ModernDecksPage(model: model, size: size)
        }
    }
}

// MARK: The head of a page that starts a game

struct LookStageModel {
    /// Your commander's art, or a picture shipped with the app on a page without a deck.
    let art: PlayHeroArt
    /// The deck you bring, with its bracket. Nil where the page has none.
    let deck: LookDeckTileModel?
    /// The deck's name, or the page's ("Commander Draft").
    let name: String
    /// What the bracket means.
    var explain: (() -> Void)?
    /// Opens your decks. Nil while the deck can't change.
    var change: (() -> Void)?
}

/// Quick Match, Ranked, Custom, Host a table, a table's room: your deck as the thing it is in this world, its name, its colours, its
/// bracket and a way to change it. It fills its frame, up under the clock; `top` is the height of the status bar. The app's back
/// button stands at the top left: keep 58 by 48 free there.
struct LookPlayStage: View {
    let model: LookStageModel
    let size: CGSize
    let top: CGFloat
    /// The page's back button stands on it (not while a match is being looked for).
    var back = true

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkStage(model: model, size: size, top: top)
            case .arcana: ArcanaStage(model: model, size: size, top: top, back: back)
            case .tavern: InnStage(model: model, size: size, top: top)
            case .observatory: ObservatoryStage(model: model, size: size, top: top)
            case .ember: EmberStage(model: model, size: size, top: top)
            case .gate: GateStage(model: model, size: size, top: top)
            default: ModernStage(model: model, size: size, top: top)
            }
        }
        .lookArrive(0)
    }
}

struct LookStageButton<Face: View>: View {
    enum Role { case change, bracket }
    let role: Role
    let model: LookStageModel
    @ViewBuilder let face: () -> Face

    var body: some View {
        if let action = role == .change ? model.change : model.explain {
            let title = model.deck?.bracket?.title ?? ""
            Button { GameAudio.shared.play(.uiOpen); action() } label: { face().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(BrandPressStyle())
                .accessibilityLabel(role == .change ? String(localized: "Change deck") : String(localized: "\(title). Bracket details"))
                .accessibilityIdentifier(role == .change ? "play.changeDeck" : "play.deck.bracket")
        }
    }
}

// MARK: One of several

struct LookOption: Identifiable {
    let id: String
    let title: String
    let on: Bool
    let identifier: String
    /// How strong, from 1 (a level).
    var level = 0
    /// The picture on a way to play.
    var art: ArenaHomeArt?
    let choose: () -> Void
}

struct LookOptionButton<Face: View>: View {
    let option: LookOption
    @ViewBuilder let face: () -> Face
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            GameAudio.shared.play(.uiTap)
            GameHaptics.selection()
            withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.84)) { option.choose() }
        } label: { face().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
            .buttonStyle(BrandPressStyle()).accessibilityElement(children: .ignore).accessibilityLabel(option.title)
            .accessibilityAddTraits(option.on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier(option.identifier)
    }
}

/// Choosing one of several, as things from the look's world: candles, moons, gates.
struct LookChoice: View {
    enum Kind {
        /// The ways to play (four or five), each with a picture. The page's full width, about 118 high.
        case mode
        /// How strong the opponent is: three levels, `level` 1 to 3.
        case level
    }
    let kind: Kind
    let options: [LookOption]

    var body: some View {
        switch LookSkin.look {
        case .ink: InkChoice(kind: kind, options: options)
        case .arcana: ArcanaChoice(kind: kind, options: options)
        case .tavern: InnChoice(kind: kind, options: options)
        case .observatory: ObservatoryChoice(kind: kind, options: options)
        case .ember: EmberChoice(kind: kind, options: options)
        case .gate: GateChoice(kind: kind, options: options)
        default: ModernChoice(kind: kind, options: options)
        }
    }
}

// MARK: Ranked and your profile

struct LookRankModel {
    let position: RankPosition
    let placing: Bool
    /// "Gold II", "3 pips to Gold I", "Season ends in 12 days", "14 wins · 9 losses".
    let title: String
    let next: String
    let season: String
    let record: String
    /// How far through the tier, 0 to 1, or through the placement matches.
    let share: Double
    /// Play Ranked: fills the frame it is given, 60 high.
    let play: AnyView
}

/// The top of Ranked: your emblem (`RankBadge`) in its place of honour, how far you are, and Play Ranked. Its own height, about 480.
struct LookRankStage: View {
    let model: LookRankModel

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkRankStage(model: model)
            case .arcana: ArcanaRankStage(model: model)
            case .tavern: InnRankStage(model: model)
            case .observatory: ObservatoryRankStage(model: model)
            case .ember: EmberRankStage(model: model)
            case .gate: GateRankStage(model: model)
            default: ModernRankStage(model: model)
            }
        }
        .lookArrive(0)
    }
}

struct LookProfileModel {
    let name: String
    /// The title you wear.
    let title: String?
    let commander: String?
    let choosePortrait: () -> Void
    let chooseTitle: () -> Void
}

/// The top of your profile: your commander's portrait as this world hangs it, your name, the title you wear. It fills its frame
/// (the page's full width by 400) and runs up under the header.
struct LookProfileStage: View {
    let model: LookProfileModel

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkProfileStage(model: model)
            case .arcana: ArcanaProfileStage(model: model)
            case .tavern: InnProfileStage(model: model)
            case .observatory: ObservatoryProfileStage(model: model)
            case .ember: EmberProfileStage(model: model)
            case .gate: GateProfileStage(model: model)
            default: ModernProfileStage(model: model)
            }
        }
        .lookArrive(0)
    }
}

struct LookProfileButton<Face: View>: View {
    enum Role { case portrait, title }
    let role: Role
    let model: LookProfileModel
    @ViewBuilder let face: () -> Face

    var body: some View {
        Button { role == .portrait ? model.choosePortrait() : model.chooseTitle() } label: { face().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
            .buttonStyle(BrandPressStyle())
            .accessibilityLabel(role == .title ? String(localized: "Title") : model.commander.map { String(localized: "Profile picture: \($0)") } ?? String(localized: "Profile picture"))
            .accessibilityValue(role == .title ? model.title ?? "" : "")
            .accessibilityIdentifier(role == .title ? "profile.title" : "profile.picture")
    }
}

// MARK: Lists

/// A heading in a page, with a count beside it.
struct LookHead: View {
    let title: String
    var count: Int?

    var body: some View {
        switch LookSkin.look {
        case .ink: InkHead(title: title, count: count)
        case .arcana: ArcanaHead(title: title, count: count)
        case .tavern: InnHead(title: title, count: count)
        case .observatory: ObservatoryHead(title: title, count: count)
        case .ember: EmberHead(title: title, count: count)
        case .gate: GateHead(title: title, count: count)
        default: ModernHead(title: title, count: count)
        }
    }
}

/// What parts two rows of a list: a seam in the wood, a ruled line, a course of stone. As wide as its row; 1 to 6 high.
struct LookRule: View {
    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkRule()
            case .arcana: ArcanaRule()
            case .tavern: InnRule()
            case .observatory: ObservatoryRule()
            case .ember: EmberRule()
            case .gate: GateRule()
            default: ModernRule()
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: The draft's packs

/// The draft's first page: its boosters standing in this world. `LookPackStageModel.fan` is the live 3D pouches (PackFan): give it a
/// frame, and draw the place they stand in, their shadow and the title. They turn with the finger and rest by themselves.
struct LookPackStageModel {
    let title: String
    let items: [PackItem]
    @MainActor var fan: PackFan { PackFan(items: items) }
}

/// It fills its frame, up under the clock; `top` is the height of the status bar. The app's back button stands at the top left.
struct LookPackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View {
        switch LookSkin.look {
        case .ink: InkPackStage(model: model, size: size, top: top)
        case .arcana: ArcanaPackStage(model: model, size: size, top: top)
        case .tavern: InnPackStage(model: model, size: size, top: top)
        case .observatory: ObservatoryPackStage(model: model, size: size, top: top)
        case .ember: EmberPackStage(model: model, size: size, top: top)
        case .gate: GatePackStage(model: model, size: size, top: top)
        default: ModernPackStage(model: model, size: size, top: top)
        }
    }
}

/// What a look shows until it has its own.
struct LookPlainPackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View {
        VStack(spacing: 6) {
            model.fan.frame(height: size.height - top - 64)
            LookTitle(text: model.title, size: 34).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 20).accessibilityAddTraits(.isHeader)
        }
        .padding(.top, top).frame(width: size.width, height: size.height)
    }
}
