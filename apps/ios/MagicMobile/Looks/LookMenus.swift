import SwiftUI

// The parts of a menu a look draws (docs/THEMES.md), like LookParts for the board. The app decides what a page holds and what a
// touch does; a look decides how it is drawn. The app's own buttons carry the accessibility and the names UI tests press, so a
// look only gives them a face (`LookHomeButton`, `LookTab`, `LookHeaderButton`). Colours and letters come from LookSkin.
// Today's look never comes here: its drawing stays in the menu kit.

/// Which page a ground is under.
enum LookPage: Hashable { case home, decks, play, tables, ranked, profile, draft, room, sheet, choice }

/// What stands behind a whole page. Drawn once, still, reaching every edge.
struct LookGround: View {
    var page: LookPage = .sheet

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkGround(page: page)
            default: ModernGround(page: page)
            }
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
        default: ModernIconFace(symbol: symbol, lit: lit)
        }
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
        default: ModernBar(share: share, tint: tint)
        }
    }
}

// MARK: Decks

/// A deck in a grid: its commander's art, its name, its colours. `width` by ArenaDeckTile.height(width).
struct LookDeckTile: View {
    let deck: ArenaDeckBoxModel
    let selected: Bool
    let width: CGFloat

    var body: some View {
        switch LookSkin.look {
        case .ink: InkDeckTile(deck: deck, selected: selected, width: width)
        default: ModernDeckTile(deck: deck, selected: selected, width: width)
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
