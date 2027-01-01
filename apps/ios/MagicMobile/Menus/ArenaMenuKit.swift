import SwiftUI

/// The menus in MTG Arena's layout (Caleb, 2026-10-22: every page follows Arena, nothing carried over): its top tabs,
/// slide-in Play panel, deck boxes and Options, drawn in the Arena board's glass, gold hairline and plaques over the 3D
/// tavern room (docs/ARENA_STYLE.md, "Menus"). Every menu screen builds on these pieces.
enum ArenaMenuStyle {
    // The chosen look's (LookSkin); today's values stand there.
    static var gold: Color { LookSkin.current.gold }
    static var text: Color { LookSkin.current.text }
    static var dim: Color { LookSkin.current.text.opacity(LookSkin.current.dimming) }
    static var ember: Color { LookSkin.current.ember }
    /// The Play panel's lit seam.
    static var seam: Color { LookSkin.current.seam }
    static var win: Color { LookSkin.current.win }
    static var loss: Color { LookSkin.current.loss }
    static var metal: LinearGradient { LookSkin.current.metal }
    static var pewter: LinearGradient { LookSkin.current.pewter }
    /// The chosen segment, row diamond or tab fill.
    static var goldFill: LinearGradient { LookSkin.current.goldFill }
    static var onGold: Color { LookSkin.current.onGold }
    static var orange: LinearGradient { LookSkin.current.orange }
    static var orangeRim: Color { LookSkin.current.orangeRim }
    /// A soft fill on the page: lighter on a dark page, darker on a light one.
    static func veil(_ amount: Double) -> Color { (LookSkin.current.light ? LookSkin.current.text : .white).opacity(amount) }
    /// Words over a dark foot of art, on every page.
    static var onArt: Color { LookSkin.current.light ? Color(red: 1, green: 0.98, blue: 0.94) : LookSkin.current.text }
    /// A dark hollow in a dark page (a search field); on a light page a faint one.
    static func well(_ amount: Double) -> Color { LookSkin.current.light ? LookSkin.current.text.opacity(0.07) : .black.opacity(amount) }
    /// What stands behind words to lift them off art: dark on a dark page, light on a light one.
    static var shade: Color { LookSkin.current.light ? .white : .black }
    /// A chosen word: white on a dark page, the page's own ink on a light one.
    static var bright: Color { LookSkin.current.light ? LookSkin.current.text : .white }
    /// Ember as a word, a small sign or the line under a chosen word. The Gate's ember is a pale gold that a light page swallows,
    /// so there it is the gold its lines are drawn in.
    static var emberWord: Color { LookSkin.current.light && LookSkin.look == .gate ? LookSkin.current.gold : LookSkin.current.ember }
    /// The system's own parts on a page: the keyboard, the text cursor, a blur, the clock.
    static var scheme: ColorScheme { LookSkin.current.light ? .light : .dark }
    /// Laid over a blur of what you were doing, so words can be read on it.
    static func haze(_ amount: Double) -> Color { LookSkin.current.light ? LookSkin.current.ground.opacity(0.8) : .black.opacity(amount) }
    static let barHeight: CGFloat = 46
    /// The main button's face, Ember (Caleb, 2026-12-30): fire glowing up through dark glass, brightest along the foot.
    static let emberGlass = LinearGradient(colors: [Color(red: 0.29, green: 0.08, blue: 0.04), Color(red: 0.56, green: 0.165, blue: 0.03)],
                                           startPoint: .top, endPoint: .bottom)
    static let emberFire = EllipticalGradient(stops: [.init(color: Color(red: 1, green: 0.88, blue: 0.60), location: 0),
                                                      .init(color: Color(red: 1, green: 0.60, blue: 0.21), location: 0.22),
                                                      .init(color: Color(red: 0.89, green: 0.31, blue: 0.06), location: 0.48),
                                                      .init(color: Color(red: 0.89, green: 0.31, blue: 0.06).opacity(0), location: 0.78)],
                                              center: UnitPoint(x: 0.5, y: 1.12), startRadiusFraction: 0, endRadiusFraction: 0.95)
    /// Arena's type: the serif display face for titles, names on plates and big numbers; a clean sans for labels, rows,
    /// captions and body (Caleb chose Arena's mix, 2026-10-22). From 17 pt up a size is a title; `title` sets a smaller
    /// serif heading on purpose, `label` a larger plain word.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { size >= 17 ? title(size, weight) : label(size, weight) }
    static func title(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { LookSkin.current.title(size, weight) }
    static func label(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { LookSkin.current.label(size, weight) }
    /// A small label on a menu page: no look writes one under 13 points.
    static func small(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { label(LookSkin.look == .today ? size : max(13, size), weight) }
    /// A name on the foot of a picture, and the shade under it: a light look's ink can't be read on dark art.
    static var caption: Color { LookSkin.current.light ? onArt : text }
    static var captionShade: Color { LookSkin.current.light ? Color.black.opacity(0.82) : ArenaGlass.ground.opacity(0.95) }
}

/// The phone's safe area for Arena's full-table layers. Their dim ignores the safe area so it reaches every edge, so their
/// content must clear the camera cutout and the home bar itself (Caleb, 2026-10-22: a title sat under the Dynamic
/// Island): a centred title starts at `top(_:)`, and in landscape a row of cards keeps `side` clear of the cutout. The
/// Arena board measures it from its own geometry and passes it down (`\.arenaSafeArea`); never read UIKit's window
/// insets in a body instead (that made the scry browser lose its cards, LESSONS 2026-10-22).
struct ArenaSafeArea: Equatable {
    var insets = EdgeInsets()

    /// Top padding for a layer's title: below the cutout, and never less than `minimum`.
    func top(_ minimum: CGFloat) -> CGFloat { max(minimum, insets.top + 8) }

    /// Room kept on both sides in landscape, where the cutout sits at one of them.
    var side: CGFloat { max(insets.leading, insets.trailing) }
}

private struct ArenaSafeAreaKey: EnvironmentKey {
    static let defaultValue = ArenaSafeArea()
}

extension EnvironmentValues {
    var arenaSafeArea: ArenaSafeArea {
        get { self[ArenaSafeAreaKey.self] }
        set { self[ArenaSafeAreaKey.self] = newValue }
    }
}

/// A choice screen stepped aside so the player can look at the table: the stack card, the piles and every card stay readable
/// until they go back (Caleb, 2026-12-30: "I should be able to look back on the board and see which card is still on the
/// stack"). The board owns the flag; the choice screens set it.
private struct ArenaPeekingKey: EnvironmentKey { static let defaultValue: Binding<Bool> = .constant(false) }

extension EnvironmentValues {
    var arenaPeeking: Binding<Bool> {
        get { self[ArenaPeekingKey.self] }
        set { self[ArenaPeekingKey.self] = newValue }
    }
}

/// Every choice screen's way to the table and back: a quiet word at the top while it asks, and a lit button in the corner
/// the main button leaves free while you look.
struct ArenaPeekButton: View {
    @Binding var peeking: Bool
    let landscape: Bool
    var back = String(localized: "Back to the choice")
    let identifier: String
    @Environment(\.arenaPeeking) private var shared

    var body: some View {
        Group {
            if peeking {
                Button(back) { toggle() }
                    .buttonStyle(ArenaPlaqueButtonStyle(kind: .primary, fontSize: 16))
                    .frame(width: 190, height: 48)
                    .accessibilityIdentifier(identifier)
                    .padding(.trailing, landscape ? 24 : 14).padding(.bottom, landscape ? 14 : 34)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            } else {
                Button(String(localized: "View Battlefield")) { toggle() }
                    .font(ArenaMenuStyle.font(LookSkin.look == .today ? 13 : 15, .bold))
                    .foregroundStyle(LookSkin.look == .today ? ArenaGlass.text : LookChip.words(on: false))
                    .padding(.horizontal, 14).frame(height: LookSkin.look == .today ? 32 : 36)
                    .background {
                        if LookSkin.look == .today {
                            Capsule().fill(ArenaMenuStyle.well(0.55)).overlay(Capsule().strokeBorder(ArenaGlass.hairline, lineWidth: 1))
                        } else { LookChip() }
                    }
                    .buttonStyle(BrandPressStyle())
                    .frame(minHeight: 44).contentShape(Rectangle())
                    .accessibilityIdentifier(identifier)
                    // Clear of the gear (top right in landscape): padded before it is placed, so it never widens the layer.
                    .padding(.top, landscape ? 4 : 50)
                    .padding(.trailing, landscape ? 120 : 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .onDisappear { if peeking { shared.wrappedValue = false } }
    }

    private func toggle() {
        GameAudio.shared.play(peeking ? .uiOpen : .uiClose)
        peeking.toggle()
        shared.wrappedValue = peeking
    }
}

/// A quiet gold line over a section or a value ("Ranked · Gold II"), in ordinary letters: small capitals read as fine print.
struct ArenaCaps: View {
    let text: String
    var size: CGFloat = 10.5

    var body: some View {
        Text(text)
            .font(ArenaMenuStyle.label(max(13, size + 2.5), .semibold))
            .foregroundStyle(ArenaMenuStyle.gold)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// A menu icon as an engraved metal emblem, lit gold when chosen (not a thin system glyph).
struct ArenaEmblem: View {
    let symbol: String
    var size: CGFloat = 19
    var lit = false

    var body: some View {
        Image(sign: symbol)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(lit ? AnyShapeStyle(ArenaMenuStyle.metal) : AnyShapeStyle(ArenaMenuStyle.pewter))
            .shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 0, y: 1)
            .shadow(color: lit ? ArenaMenuStyle.ember.opacity(0.6) : .clear, radius: 7)
            .opacity(lit ? 1 : 0.82)
            .accessibilityHidden(true)
    }
}

/// Something new waiting: a small lit diamond under an icon, where Arena puts it (no count bubble).
struct ArenaUnreadPip: View {
    var body: some View {
        Rectangle()
            .fill(LinearGradient(colors: [Color(red: 1, green: 0.82, blue: 0.5), ArenaMenuStyle.ember], startPoint: .top, endPoint: .bottom))
            .frame(width: 6.5, height: 6.5)
            .rotationEffect(.degrees(45))
            .shadow(color: ArenaMenuStyle.ember, radius: 3)
            .accessibilityHidden(true)
    }
}

// MARK: - Top bar

/// The tabs along the top of every menu page.
enum ArenaMenuTab: String, CaseIterable, Identifiable {
    case home, profile, decks, tables, ranked, learn

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return String(localized: "Home")
        case .profile: return String(localized: "Profile")
        case .decks: return String(localized: "Decks")
        case .tables: return String(localized: "Tables")
        case .ranked: return String(localized: "Ranked")
        case .learn: return String(localized: "Learn")
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .profile: return "person.fill"
        case .decks: return "rectangle.stack.fill"
        case .tables: return "person.3.fill"
        case .ranked: return "trophy.fill"
        case .learn: return "book.fill"
        }
    }
    /// The same symbol in outline, for the pages you're not on.
    var line: String { symbol.replacingOccurrences(of: ".fill", with: "") }

    /// The identifiers the older menu's buttons had, which UI tests still use.
    var identifier: String {
        switch self {
        case .home: return "menu.tab.home"
        case .profile: return "menu.profile"
        case .decks: return "menu.decks"
        case .tables: return "menu.tables"
        case .ranked: return "menu.tab.ranked"
        case .learn: return "menu.howToPlay"
        }
    }
}

/// The head of every page on an upright phone (Caleb, 2026-12-30: "a combination of old and new everywhere, I need it to be
/// unified"): you and your rank, then friends and settings. The same line, in the same place, whichever page is up.
struct MenuHeader: View {
    let name: String
    let rank: RankPosition?
    /// Set while placing, in place of the rank's own title.
    var rankTitle: String? = nil
    var friendsOnline = 0
    var unread = false
    /// The panel that is open lights its icon.
    var lit: String? = nil
    let profile: () -> Void
    let friends: () -> Void
    let settings: () -> Void
    /// The page it stands over, for the looks that name it there; nil is Home.
    var page: String? = nil

    var body: some View {
        if LookSkin.look == .today {
            today
        } else {
            LookHeader(model: LookHeaderModel(title: page ?? name, home: page == nil, name: name, rank: rank, rankTitle: rankTitle, friendsOnline: friendsOnline,
                                              unread: unread, lit: lit, profile: profile, friends: friends, settings: settings))
                .frame(height: ArenaMenuStyle.barHeight)
        }
    }

    private var today: some View {
        HStack(spacing: 4) {
            Button { GameAudio.shared.play(.uiOpen); profile() } label: {
                HStack(spacing: 9) {
                    if let rank { RankEmblem(tier: rank.tier, size: 36).saturation(rankTitle == nil ? 1 : 0) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).font(ArenaMenuStyle.title(17)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).accessibilityIdentifier("menu.brand")
                        if let rank { Text(rankTitle ?? rank.title).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1) }
                    }
                    .shadow(color: ArenaMenuStyle.shade.opacity(0.8), radius: 3)
                }
                .frame(minHeight: ArenaMenuStyle.barHeight).contentShape(Rectangle())
            }
            .buttonStyle(BrandPressStyle()).accessibilityElement(children: .combine).accessibilityHint(String(localized: "Opens your profile")).accessibilityIdentifier("home.profile")
            Spacer(minLength: 8)
            MenuIcon(symbol: "person.2.fill", label: String(localized: "Friends and messages"), identifier: "menu.friends", badge: friendsOnline, new: unread, lit: lit == "menu.friends", action: friends)
            MenuIcon(symbol: "gearshape.fill", label: String(localized: "Settings"), identifier: "menu.settings", lit: lit == "menu.settings", action: settings)
        }
        .padding(.leading, 16).padding(.trailing, 12).frame(height: ArenaMenuStyle.barHeight)
    }
}

/// A menu icon on a dark round, the only way an icon is drawn at the head of a page.
struct MenuIcon: View {
    let symbol: String
    let label: String
    let identifier: String
    var badge = 0
    var new = false
    var lit = false
    let action: () -> Void

    var body: some View {
        Button { GameAudio.shared.play(.uiOpen); action() } label: {
            Group {
                if LookSkin.look == .today {
                    Image(sign: symbol).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(lit ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                        .frame(width: 40, height: 40).background(Circle().fill(ArenaMenuStyle.veil(0.09)))
                } else {
                    LookIconFace(symbol: symbol, lit: lit).frame(width: 40, height: 40)
                }
            }
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text("\(badge)").font(ArenaMenuStyle.small(12, .bold)).foregroundStyle(Color(red: 0.03, green: 0.13, blue: 0.05)).monospacedDigit()
                            .padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19).background(Capsule().fill(Color(red: 0.50, green: 0.88, blue: 0.55))).offset(x: 4, y: -4)
                    } else if new { ArenaUnreadPip().offset(x: -2, y: 3) }
                }
                .frame(width: 46, height: ArenaMenuStyle.barHeight).contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle()).accessibilityLabel(label).accessibilityValue(new ? String(localized: "New") : "").accessibilityIdentifier(identifier)
    }
}

/// The bar over a page: upright the shared head (MenuHeader); sideways the pages, your rank and every utility.
struct ArenaTopBar: View {
    let selected: ArenaMenuTab?
    let compact: Bool
    let select: (ArenaMenuTab) -> Void
    var name = ""
    var rank: RankPosition? = nil
    /// Set while placing, in place of the rank's own title.
    var rankTitle: String? = nil
    var openRank: (() -> Void)? = nil
    var friendsOnline = 0
    var unread = false
    var messages: (() -> Void)? = nil
    var updates: (() -> Void)? = nil
    var downloads: (() -> Void)? = nil
    /// The utility a panel is open for (Options, news, downloads, messages) lights instead of a tab.
    var lit: String? = nil
    /// A page inside a tab (the leaderboard, the collection): a look heads it once, with the way back, not under the tab's name.
    var inner: (title: String, back: () -> Void)? = nil
    let settings: () -> Void

    var body: some View {
        Group { if compact { upright } else { wide } }.accessibilityElement(children: .contain)
    }

    @ViewBuilder private var upright: some View {
        if let inner, LookSkin.look != .today {
            LookPanelHead(model: LookPanelHeadModel(title: inner.title, back: nil, close: inner.back, closeIdentifier: "lobby.back"))
        } else {
            head
        }
    }

    private var head: some View {
        MenuHeader(name: name, rank: rank, rankTitle: rankTitle, friendsOnline: friendsOnline, unread: unread, lit: lit,
                   profile: { select(.profile) }, friends: { messages?() }, settings: settings, page: selected == .home ? nil : selected?.title)
    }

    private var wide: some View {
        HStack(spacing: 0) {
            BrandMark(size: 28, glint: false)
                .frame(width: 52, height: ArenaMenuStyle.barHeight)
                .accessibilityElement().accessibilityLabel("MagicMobile").accessibilityAddTraits(.isImage).accessibilityIdentifier("menu.brand")
            ForEach(ArenaMenuTab.allCases) { tab in ArenaTabButton(tab: tab, lit: selected == tab, compact: false, select: select) }
            Spacer(minLength: 4)
            if let rank {
                Button { GameAudio.shared.play(.uiOpen); openRank?() } label: {
                    HStack(spacing: 6) {
                        RankEmblem(tier: rank.tier, size: 26).saturation(rankTitle == nil ? 1 : 0)
                        Text(rankTitle ?? rank.title).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1)
                    }
                    .padding(.horizontal, 8).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .accessibilityLabel(String(localized: "Your rank, \(rankTitle ?? rank.title)")).accessibilityIdentifier("menu.rank")
            }
            if let messages { MenuIcon(symbol: "person.2.fill", label: String(localized: "Friends and messages"), identifier: "menu.friends", badge: friendsOnline, new: unread, lit: lit == "menu.friends", action: messages) }
            if let updates { MenuIcon(symbol: "newspaper.fill", label: String(localized: "Updates"), identifier: "menu.updates", lit: lit == "menu.updates", action: updates) }
            if let downloads { MenuIcon(symbol: "arrow.down.to.line", label: String(localized: "Downloads"), identifier: "menu.downloads", lit: lit == "menu.downloads", action: downloads) }
            MenuIcon(symbol: "gearshape.fill", label: String(localized: "Settings"), identifier: "menu.settings", lit: lit == "menu.settings", action: settings)
        }
        .frame(height: ArenaMenuStyle.barHeight)
        .background { ArenaTopBarBackground() }
    }
}

/// One of the menu's pages: a line symbol over its name, gold when it is the page you're on.
struct ArenaTabButton: View {
    let tab: ArenaMenuTab
    let lit: Bool
    let compact: Bool
    let select: (ArenaMenuTab) -> Void

    var body: some View {
        Button {
            guard !lit || tab == .learn else { return }
            GameAudio.shared.play(.uiTap)
            select(tab)
        } label: {
            VStack(spacing: compact ? 5 : 2) {
                Image(sign: lit ? tab.symbol : tab.line).font(.system(size: compact ? 20 : 16, weight: .medium)).frame(height: compact ? 24 : 20)
                Text(tab.title).font(ArenaMenuStyle.label(compact ? 11.5 : 10, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(lit ? ArenaMenuStyle.gold : ArenaMenuStyle.text.opacity(0.6))
            .shadow(color: lit ? ArenaMenuStyle.ember.opacity(0.75) : .clear, radius: 9)
            .frame(width: compact ? nil : 60).frame(maxWidth: compact ? .infinity : nil, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(lit ? [.isSelected] : [])
        .accessibilityIdentifier(tab.identifier)
    }
}

/// The menu's pages along the foot of an upright phone, under the thumb (Caleb, 2026-12-30: the bar on top "might look old").
struct ArenaBottomBar: View {
    let selected: ArenaMenuTab?
    let select: (ArenaMenuTab) -> Void
    static let height: CGFloat = 56

    var body: some View {
        if LookSkin.look == .today {
            today
        } else {
            LookTabBar(selected: selected, select: select).frame(height: Self.height).accessibilityElement(children: .contain)
        }
    }

    private var today: some View {
        HStack(spacing: 0) {
            ForEach([ArenaMenuTab.home, .decks, .tables, .ranked, .profile]) { ArenaTabButton(tab: $0, lit: selected == $0, compact: true, select: select) }
        }
        .padding(.horizontal, 8)
        .frame(height: Self.height)
        // The page's own dark, rising into the page with no edge: the bar is part of it (Caleb, 2026-12-30: "the home screen
        // looks weird with the navigation bar on the bottom").
        .background(alignment: .bottom) {
            LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0), location: 0), .init(color: ArenaGlass.ground.opacity(0.96), location: 0.3),
                                   .init(color: ArenaGlass.ground, location: 1)], startPoint: .top, endPoint: .bottom)
                .padding(.top, -26).ignoresSafeArea(edges: [.bottom, .horizontal]).allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
    }
}

/// The bar's backing: the page's own dark.
struct ArenaTopBarBackground: View {
    var body: some View {
        ArenaGlass.ground.opacity(0.94)
            .ignoresSafeArea(edges: [.top, .horizontal])
    }
}

enum ArenaButtonKind { case primary, secondary, danger, quiet, cool }

/// Arena's button (Caleb, 2026-12-30: Ember, in place of the flat orange pill of 2026-10-22): the call to action is dark
/// glass with fire glowing up through it, a hot line along its foot and a soft glow; the other choice is a dark glass pill edged in a pale line; danger is a deep red pill. No brass,
/// rivets, leather or stitching anywhere (those stay with the Hearth board). One face for every Arena button, menus and
/// board alike, so a table theme never changes them.
struct ArenaButtonFace<Label: View>: View {
    let label: Label
    var kind: ArenaButtonKind = .primary
    var font: Font
    var pressed = false
    /// Fill the frame the caller gives (plaques, Play); otherwise the pill hugs its word.
    var fills = true
    /// Filling: how far the pill sits inside its frame, top and bottom, so a 44 pt target can hold a slimmer pill.
    /// Hugging: the room above and below the word.
    var inset: CGFloat = 0
    /// Room beside the word; a small pill with a symbol needs less.
    var pad: CGFloat = 16
    var glow: Double = 1
    /// Play's slow sweep of light.
    var shine = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.brandAmbientMotion) private var ambient

    var body: some View {
        if LookSkin.look == .today {
            today
        } else {
            LookMenuButton(model: LookMenuButtonModel(kind: kind, font: font, pressed: pressed, enabled: isEnabled, fills: fills, inset: inset, pad: pad, play: shine),
                           label: AnyView(label))
                .contentShape(Rectangle())
        }
    }

    @ViewBuilder private var today: some View {
        // Off, the call to action is the quiet dark pill, dimmed: fire without colour looked like a grey bruise.
        let kind: ArenaButtonKind = self.kind == .primary && !isEnabled ? .secondary : self.kind
        let lit = kind == .primary
        label
            .font(font)
            .foregroundStyle(kind == .secondary || kind == .quiet ? Color(red: 0.95, green: 0.91, blue: 0.85) : kind == .primary ? Color(red: 1, green: 0.96, blue: 0.87) : Color.white)
            .shadow(color: kind == .primary ? Color(red: 0.35, green: 0.1, blue: 0).opacity(0.75) : .black.opacity(0.6), radius: 1.5, y: 1)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, pad)
            .padding(.vertical, fills ? 0 : inset)
            .frame(maxWidth: fills ? .infinity : nil, maxHeight: fills ? .infinity : nil)
            .background { if kind != .quiet { ArenaButtonArt(kind: kind, glow: lit ? glow : 0).padding(.vertical, edge) } }
            .overlay {
                if shine && lit && !reduceMotion && ambient { ShineSweep().clipShape(Capsule(style: .circular)).padding(.vertical, edge) }
            }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.45)
            .brightness(pressed ? 0.08 : 0)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: pressed)
    }

    /// The pill's distance from the frame's top and bottom: the inset when filling a frame, none when hugging the word.
    private var edge: CGFloat { fills ? inset : 0 }
}

/// A button's pill, painted once for its kind and height and stretched to its width. Drawn live, the call to action's fire was
/// painted again by the processor every time the board's button went dim and lit, most seconds of a game (Caleb's phone,
/// 2026-12-30: 7% of the main thread).
private struct ArenaButtonArt: View {
    let kind: ArenaButtonKind
    var glow: Double = 1
    @Environment(\.displayScale) private var scale
    /// How far the glow reaches past the pill.
    private static let reach: CGFloat = 26

    var body: some View {
        GeometryReader { proxy in
            let height = (proxy.size.height * scale).rounded() / scale
            if height >= 8 {
                ZStack {
                    if kind == .primary, glow > 0, let light = ArenaButtonPaint.image(.glow, kind, height: height, scale: 1) {
                        Image(uiImage: light).resizable(capInsets: EdgeInsets(top: 0, leading: height / 2 + Self.reach, bottom: 0, trailing: height / 2 + Self.reach))
                            .frame(width: proxy.size.width + 2 * Self.reach, height: height + 2 * Self.reach).opacity(glow)
                    }
                    if kind == .primary, let fire = ArenaButtonPaint.image(.fire, kind, height: 48, scale: 2) {
                        // The fire's light widens with the button, so it is stretched whole.
                        Image(uiImage: fire).resizable().frame(width: proxy.size.width, height: height).clipShape(Capsule(style: .circular))
                    }
                    if let pill = ArenaButtonPaint.image(.pill, kind, height: height, scale: scale) {
                        Image(uiImage: pill).resizable(capInsets: EdgeInsets(top: 0, leading: height / 2, bottom: 0, trailing: height / 2))
                            .frame(width: max(proxy.size.width, height), height: height)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

@MainActor
private enum ArenaButtonPaint {
    enum Part: Hashable { case pill, fire, glow }
    private struct Key: Hashable { let part: Part, kind: ArenaButtonKind, height: CGFloat, scale: CGFloat }
    private static var painted: [Key: UIImage] = [:]

    static func image(_ part: Part, _ kind: ArenaButtonKind, height: CGFloat, scale: CGFloat) -> UIImage? {
        let key = Key(part: part, kind: kind, height: height, scale: scale)
        if let known = painted[key] { return known }
        let renderer: ImageRenderer<AnyView>
        switch part {
        case .pill: renderer = ImageRenderer(content: AnyView(pill(kind).frame(width: height + 2, height: height)))
        case .fire: renderer = ImageRenderer(content: AnyView(Rectangle().fill(ArenaMenuStyle.emberGlass).overlay(Rectangle().fill(ArenaMenuStyle.emberFire)).frame(width: 220, height: height)))
        case .glow: renderer = ImageRenderer(content: AnyView(Capsule(style: .circular).fill(Color(red: 1, green: 0.47, blue: 0.12)).padding(.vertical, 2).frame(width: height + 2, height: height)
            .blur(radius: 10).opacity(0.55).padding(26)))
        }
        renderer.scale = scale
        guard let image = renderer.uiImage else { return nil }
        painted[key] = image
        return image
    }

    /// The pill and its rim; the call to action's fill is the fire behind it.
    private static func pill(_ kind: ArenaButtonKind) -> some View { ZStack { fill(kind); rim(kind) } }

    @ViewBuilder private static func fill(_ kind: ArenaButtonKind) -> some View {
        switch kind {
        case .primary:
            Color.clear
        case .danger:
            Capsule(style: .circular).fill(LinearGradient(colors: [Color(red: 0.78, green: 0.22, blue: 0.18), Color(red: 0.49, green: 0.09, blue: 0.07)],
                                          startPoint: .top, endPoint: .bottom))
        case .cool:
            Capsule(style: .circular).fill(LinearGradient(stops: [.init(color: Color(red: 0.55, green: 0.60, blue: 1), location: 0),
                                                  .init(color: Color(red: 0.31, green: 0.27, blue: 0.86), location: 0.5),
                                                  .init(color: Color(red: 0.19, green: 0.12, blue: 0.58), location: 1)],
                                          startPoint: .top, endPoint: .bottom))
        case .secondary, .quiet:
            Capsule(style: .circular).fill(LinearGradient(colors: [Color(red: 0.16, green: 0.17, blue: 0.20).opacity(0.98),
                                                   Color(red: 0.08, green: 0.085, blue: 0.10).opacity(0.98)],
                                          startPoint: .top, endPoint: .bottom))
        }
    }

    private static func rim(_ kind: ArenaButtonKind) -> some View {
        let edge: Color = switch kind {
        case .primary: Color(red: 1, green: 0.70, blue: 0.38).opacity(0.6)
        case .danger: Color(red: 1, green: 0.66, blue: 0.58).opacity(0.7)
        case .cool: Color(red: 0.76, green: 0.80, blue: 1).opacity(0.85)
        default: Color(red: 1, green: 0.9, blue: 0.75).opacity(0.5)
        }
        // Drawn inside the pill as plain strokes on round ends: `strokeBorder` on a capsule can leave a short upright line at
        // each end (Caleb, 2026-12-30: "make sure that the buttons do not have that at all").
        let pill = Capsule(style: .circular), line: CGFloat = kind == .secondary || kind == .primary ? 1 : 1.5
        return ZStack {
            pill.inset(by: line / 2).stroke(edge, lineWidth: line)
            if kind == .primary {
                pill.inset(by: 0.75).stroke(LinearGradient(colors: [.clear, Color(red: 1, green: 0.94, blue: 0.75).opacity(0.9)], startPoint: UnitPoint(x: 0.5, y: 0.72), endPoint: .bottom), lineWidth: 1.5)
            }
            // The top edge catches the light.
            pill.inset(by: 2).stroke(LinearGradient(colors: [.white.opacity(kind == .secondary ? 0.14 : kind == .primary ? 0.32 : 0.55), .clear],
                                                    startPoint: .top, endPoint: .center), lineWidth: 1)
        }
    }
}

/// Arena's button for menus and panels, in place of the Hearth board's `TavernButtonStyle` (same options).
struct ArenaButtonStyle: ButtonStyle {
    var kind: ArenaButtonKind = .primary
    var compact = false
    var fontSize: CGFloat?
    var fullWidth = false
    var height: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        ArenaButtonFace(label: configuration.label, kind: kind,
                        font: ArenaMenuStyle.title(fontSize ?? (compact ? 14 : 16), kind == .secondary ? .semibold : .bold),
                        pressed: configuration.isPressed, fills: fullWidth, inset: fullWidth ? 2 : (compact ? 7 : 10),
                        glow: compact ? 0.6 : 1)
            .frame(minWidth: compact ? 64 : 96, maxWidth: fullWidth ? .infinity : nil)
            .frame(height: height)
            .pressSound(kind == .secondary ? .uiBack : .uiConfirm, isPressed: configuration.isPressed)
    }
}

/// The Play plaque: Arena's orange pill with its glow and a slow sweep of light. `cancel` is the dark pill that stands in
/// while a search runs.
struct ArenaPlayButtonStyle: ButtonStyle {
    var cancel = false
    var fontSize: CGFloat = 21

    func makeBody(configuration: Configuration) -> some View {
        // Ember's slab carries its word large; a list's small button keeps its size.
        ArenaButtonFace(label: configuration.label, kind: cancel ? .secondary : .primary,
                        font: ArenaMenuStyle.title(LookSkin.look == .ember && !cancel && fontSize >= 21 ? fontSize * 1.45 : fontSize, .bold), pressed: configuration.isPressed, shine: true)
            .pressSound(cancel ? .uiBack : .uiConfirm, isPressed: configuration.isPressed)
    }
}

/// A small pill (filters, quiet links), the reference's dropdown chips: dark glass, orange when lit.
struct ArenaPillButtonStyle: ButtonStyle {
    var lit = false

    func makeBody(configuration: Configuration) -> some View {
        ArenaButtonFace(label: configuration.label, kind: lit ? .primary : .secondary, font: ArenaMenuStyle.font(12.5, .bold),
                        pressed: configuration.isPressed, fills: false, inset: 6, glow: 0.4)
            .frame(height: 44)
    }
}

/// The round close button, the same everywhere.
struct ArenaCloseButton: View {
    var identifier = "arena.close"
    let action: () -> Void

    var body: some View {
        Button {
            GameAudio.shared.play(.uiBack)
            action()
        } label: {
            Group {
                if LookSkin.look == .today {
                    Image(sign: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(ArenaMenuStyle.text)
                        .frame(width: 40, height: 40).background(Circle().fill(ArenaMenuStyle.veil(0.09)))
                } else {
                    LookIconFace(symbol: "xmark")
                }
            }
                .frame(width: 48, height: 48).contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(String(localized: "Close"))
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - Choices

/// A row of choices; the chosen one is filled gold with dark text.
struct ArenaSegmented<Value: Hashable>: View {
    let options: [(label: String, value: Value)]
    @Binding var selection: Value
    var identifier: String? = nil
    var stretch = false

    /// Arena's tab strip (its Play blade, its Decks filters, its social panel): the words in a row over a faint hairline,
    /// the chosen one bright with a glowing gold bar under it. No pills.
    var body: some View {
        HStack(spacing: stretch ? 0 : 18) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let on = option.value == selection
                Button {
                    GameAudio.shared.play(.uiTap)
                    selection = option.value
                } label: {
                    Group {
                        if LookSkin.look == .today {
                            Text(option.label)
                                .font(ArenaMenuStyle.font(14, on ? .bold : .semibold))
                                .foregroundStyle(on ? ArenaMenuStyle.text : ArenaMenuStyle.dim)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        } else {
                            LookWord(title: option.label, on: on, size: 15)
                        }
                    }
                        .padding(.horizontal, 4)
                        .frame(minWidth: 32, maxWidth: stretch ? .infinity : nil)
                        .frame(height: 40)
                        .overlay(alignment: .bottom) { if LookSkin.look == .today { ArenaTabBar(on: on) } }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityIdentifier(identifier.map { "\($0).\(option.label)" } ?? option.label)
            }
            if !stretch { Spacer(minLength: 0) }
        }
        .overlay(alignment: .bottom) { if LookSkin.look == .today { Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.35).offset(y: -2) } }
        .animation(.easeOut(duration: 0.16), value: selection)
    }
}

/// The glowing gold bar under a chosen tab.
struct ArenaTabBar: View {
    let on: Bool

    var body: some View {
        Capsule().fill(ArenaMenuStyle.gold).frame(height: 3).padding(.horizontal, 6)
            .shadow(color: ArenaMenuStyle.gold.opacity(0.9), radius: 5)
            .opacity(on ? 1 : 0)
            .offset(y: -1)
    }
}

/// One option in a panel's list: a diamond lit when chosen, the title, and a value on the right.
struct ArenaOptionRow: View {
    let title: String
    var detail: String? = nil
    var value: String? = nil
    var selected: Bool? = nil
    var chevron = false
    var identifier: String? = nil
    let action: () -> Void

    var body: some View {
        Button {
            GameAudio.shared.play(.uiTap)
            action()
        } label: {
            HStack(spacing: 10) {
                if let selected {
                    Rectangle()
                        .fill(selected ? AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.56), Color(red: 1, green: 0.6, blue: 0.24)],
                                                                      startPoint: .top, endPoint: .bottom))
                                       : AnyShapeStyle(Color.clear))
                        .frame(width: 9, height: 9)
                        .overlay(Rectangle().strokeBorder(selected ? Color(red: 1, green: 0.88, blue: 0.56) : ArenaMenuStyle.gold.opacity(0.6), lineWidth: 1.5))
                        .rotationEffect(.degrees(45))
                        .shadow(color: selected ? Color(red: 1, green: 0.6, blue: 0.24) : .clear, radius: 4)
                        .frame(width: 14)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(ArenaMenuStyle.font(14, selected == true ? .bold : .medium))
                        .foregroundStyle(selected == false ? ArenaMenuStyle.dim : ArenaMenuStyle.text)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if let detail {
                        Text(detail).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                Spacer(minLength: 6)
                if let value {
                    Text(value).font(ArenaMenuStyle.font(13, .bold)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1)
                }
                if chevron {
                    Image(sign: "chevron.right").font(.system(size: 11, weight: .heavy)).foregroundStyle(ArenaMenuStyle.gold.opacity(0.8))
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: detail == nil ? 38 : 46, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(ArenaMenuStyle.veil(0.07)).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityAddTraits(selected == true ? [.isSelected] : [])
        .accessibilityIdentifier(identifier ?? title)
    }
}

/// A switch with its name, the same everywhere (`SettingSwitchFace`). VoiceOver and UI tests meet a real Toggle; nothing of it
/// is drawn.
struct ArenaCheckbox: View {
    let title: String
    @Binding var isOn: Bool
    var subtitle: String? = nil
    var identifier: String? = nil
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 12) {
            // The name alone; the explanation is VoiceOver's hint (AGENTS.md: no secondary labels).
            Text(title).font(ArenaMenuStyle.label(16, .medium)).foregroundStyle(ArenaMenuStyle.text)
                .lineLimit(2).minimumScaleFactor(0.85)
            Spacer(minLength: 8)
            SettingSwitchFace(isOn: isOn)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .onTapGesture { if isEnabled { isOn.toggle() } }
        .accessibilityRepresentation {
            Toggle(title, isOn: $isOn)
                .accessibilityHint(subtitle ?? "")
                .accessibilityIdentifier(identifier ?? title)
        }
        .opacity(isEnabled ? 1 : 0.5)
    }
}

/// A level as Arena's thin line: an ember fill and a gold knob. The real Slider sits on top nearly invisible.
struct ArenaSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    let label: String
    var identifier: String? = nil
    /// What VoiceOver reads for the value, when a percentage isn't right ("AI skill: 3").
    var valueText: String? = nil

    var body: some View {
        GeometryReader { proxy in
            let fraction = CGFloat((value - range.lowerBound) / max(0.0001, range.upperBound - range.lowerBound))
            let knob: CGFloat = 16
            let travel = max(proxy.size.width - knob, 1)
            ZStack(alignment: .leading) {
                if LookSkin.look != .today {
                    LookSlider(fraction: fraction)
                } else {
                Capsule().fill(ArenaMenuStyle.veil(0.14)).frame(height: 3)
                Capsule().fill(LinearGradient(colors: [Color(red: 1, green: 0.66, blue: 0.32), ArenaMenuStyle.ember], startPoint: .leading, endPoint: .trailing))
                    .frame(width: knob / 2 + travel * fraction, height: 3)
                Rectangle()
                    .fill(ArenaMenuStyle.goldFill)
                    .frame(width: 11, height: 11)
                    .rotationEffect(.degrees(45))
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                    .frame(width: knob, height: knob)
                    .offset(x: travel * fraction)
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            // The drawn track is the control: a touch puts the knob under the finger (a hidden system slider had its own
            // thumb insets, so its value drifted from the drawing).
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let position = min(max((drag.location.x - knob / 2) / travel, 0), 1)
                value = range.lowerBound + Double(position) * (range.upperBound - range.lowerBound)
            })
        }
        .frame(height: 32)
        // VoiceOver and UI tests meet a real slider; nothing of it is drawn.
        .accessibilityRepresentation {
            Slider(value: $value, in: range) { Text(label) }
                .modifier(ArenaAccessibilityValue(text: valueText))
                .accessibilityIdentifier(identifier ?? label)
        }
    }
}

/// A count with glass − and + on either side of the value. The real Stepper sits on top nearly invisible.
struct ArenaStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var identifier: String? = nil
    var valueText: String? = nil
    /// Off when the title already says the value.
    var showsValue = true
    /// Narrower rings where a row is shared.
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.text)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 6)
            HStack(spacing: 0) {
                ring("minus", enabled: value > range.lowerBound) { value = max(range.lowerBound, value - 1) }
                if showsValue {
                    Text(valueText ?? "\(value)").font(ArenaMenuStyle.font(15, .bold)).monospacedDigit()
                        .foregroundStyle(ArenaMenuStyle.gold)
                        .frame(minWidth: 30)
                }
                ring("plus", enabled: value < range.upperBound) { value = min(range.upperBound, value + 1) }
            }
        }
        .frame(minHeight: 44)
        // VoiceOver and UI tests meet a real stepper; nothing of it is drawn (a hidden system stepper showed faintly
        // behind the rings, the judge, 2026-10-22).
        .accessibilityRepresentation {
            Stepper(title, value: $value, in: range)
                .accessibilityValue(valueText ?? "\(value)")
                .accessibilityIdentifier(identifier ?? title)
        }
        .opacity(isEnabled ? 1 : 0.5)
    }

    /// A drawn ring that is its own button: − or + one step.
    private func ring(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            GameAudio.shared.play(.uiTap)
            action()
        } label: {
            Image(sign: symbol)
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(ArenaMenuStyle.text)
                .frame(width: 28, height: 28)
                .background(Circle().fill(ArenaMenuStyle.veil(0.06)))
                .overlay(Circle().strokeBorder(ArenaGlass.hairline, lineWidth: 1))
                .opacity(enabled ? 1 : 0.35)
                .frame(width: compact ? 36 : 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// A search field as a dark capsule in the gold hairline.
struct ArenaSearchField: View {
    let placeholder: String
    @Binding var text: String
    var identifier: String? = nil
    var focus: FocusState<Bool>.Binding? = nil

    var body: some View {
        HStack(spacing: 8) {
            Image(sign: "magnifyingglass").font(.system(size: 13, weight: .bold)).foregroundStyle(ArenaMenuStyle.dim)
            field
                .font(ArenaMenuStyle.font(14, .medium))
                .foregroundStyle(ArenaMenuStyle.text)
                .tint(ArenaMenuStyle.gold)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .accessibilityIdentifier(identifier ?? placeholder)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(sign: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(ArenaMenuStyle.dim)
                        .frame(width: 30, height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Clear search"))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(Capsule().fill(ArenaMenuStyle.well(0.55)))
        .overlay(Capsule().strokeBorder(ArenaGlass.hairline, lineWidth: 1).opacity(0.7))
        .frame(minHeight: 44)
        // A tap anywhere on the capsule starts typing, not only on the words.
        .contentShape(Rectangle())
        .onTapGesture { focus?.wrappedValue = true }
    }

    @ViewBuilder private var field: some View {
        let prompt = Text(placeholder).foregroundStyle(ArenaMenuStyle.dim)
        if let focus {
            TextField(placeholder, text: $text, prompt: prompt).focused(focus)
        } else {
            TextField(placeholder, text: $text, prompt: prompt)
        }
    }
}

/// A section heading over a grid of deck boxes: a chevron, the title and how many.
struct ArenaSectionHeader: View {
    let title: String
    var count: Int? = nil
    var collapsed: Binding<Bool>? = nil

    var body: some View {
        // A heading that can't fold is plain text: a disabled button would dim it (the judge, 2026-10-22).
        if let collapsed {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { collapsed.wrappedValue.toggle() }
            } label: {
                label(chevron: true)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
        } else {
            label(chevron: false).accessibilityAddTraits(.isHeader)
        }
    }

    private func label(chevron: Bool) -> some View {
        HStack(spacing: 8) {
            if chevron {
                Image(sign: "chevron.down")
                    .font(.system(size: 11, weight: .heavy))
                    .rotationEffect(.degrees(collapsed?.wrappedValue == true ? -90 : 0))
                    .foregroundStyle(ArenaMenuStyle.gold)
            }
            Text(title).font(ArenaMenuStyle.font(18, .bold)).foregroundStyle(ArenaMenuStyle.text)
                .shadow(color: ArenaMenuStyle.shade, radius: 2)
            if let count {
                Text("\(count)").font(ArenaMenuStyle.font(13, .bold)).foregroundStyle(ArenaMenuStyle.dim).monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 36)
        .contentShape(Rectangle())
    }
}

// MARK: - Backdrops

/// The tavern room behind a menu page, darkened so the glass reads (`dim` 0 on the home page, about 0.8 behind a
/// panel or a page of its own).
struct ArenaRoomBackdrop: View {
    var dim: Double = 0

    var body: some View {
        ZStack {
            // The room is dark: a light look has its own ground there.
            if LookSkin.current.light { ArenaGlass.ground } else {
                BrandBackdrop(cards: false)
                if dim > 0 { Color.black.opacity(dim) }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A part of a page that holds together (a rank, a record). On a menu page it stands on the page itself, told apart by the
/// room around it (Caleb, 2026-12-30: only cards, art and buttons have edges); on a panel's glass it keeps a soft fill.
struct ArenaCard: ViewModifier {
    var padding: CGFloat = 14
    var cornerRadius: CGFloat = 14
    @Environment(\.arenaMenuBackdrop) private var onPage

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, onPage ? 0 : padding).padding(.vertical, onPage ? min(8, padding) : padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(ArenaMenuStyle.text)
            .background { if !onPage { RoundedRectangle(cornerRadius: max(cornerRadius, 20), style: .continuous).fill(ArenaMenuStyle.veil(0.045)) } }
    }
}

extension View {
    func arenaCard(padding: CGFloat = 14, cornerRadius: CGFloat = 14) -> some View {
        modifier(ArenaCard(padding: padding, cornerRadius: cornerRadius))
    }
}

/// The menu shell draws the room under its pages; a page shown inside it leaves its own backdrop out.
private struct ArenaMenuBackdropKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var arenaMenuBackdrop: Bool {
        get { self[ArenaMenuBackdropKey.self] }
        set { self[ArenaMenuBackdropKey.self] = newValue }
    }
}

/// An accessibility value only when there is one to give (otherwise the control keeps its own).
private struct ArenaAccessibilityValue: ViewModifier {
    let text: String?
    @ViewBuilder func body(content: Content) -> some View {
        if let text { content.accessibilityValue(text) } else { content }
    }
}

/// The foot of a scrolling page (and its head, with `top`) fades out over 36 pt, so a card running on past the edge never
/// rests cut by a hard line (the judge, 2026-10-22). Use as a `.mask`.
struct ArenaScrollFade: View {
    var depth: CGFloat = 36
    var top: CGFloat = 0
    /// Nothing shows this far down: a title stands there.
    var clear: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            if clear > 0 { Color.clear.frame(height: clear) }
            if top > 0 { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: top) }
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: depth)
        }
    }
}

/// A pill switch (web kit PillSwitch): two or three choices in a soft capsule, a lighter thumb sliding to the chosen one.
/// Read as a radio group: each choice is a button with the selected trait.
struct ArenaPillSwitch<Value: Hashable>: View {
    struct Option { let value: Value; let label: String; var symbol: String? = nil; let identifier: String }
    let label: String
    let options: [Option]
    @Binding var selection: Value
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        if LookSkin.look == .today { pill } else {
            LookWordRow(label: label, options: options.map { ($0.value, $0.label, $0.identifier) }, selection: $selection).opacity(isEnabled ? 1 : 0.5)
        }
    }

    private var pill: some View {
        let index = max(0, options.firstIndex { $0.value == selection } ?? 0)
        return GeometryReader { geometry in
            let inner = geometry.size.width - 6
            let width = inner / CGFloat(max(1, options.count))
            ZStack(alignment: .leading) {
                Capsule().fill(ArenaMenuStyle.veil(0.12))
                    .frame(width: width, height: geometry.size.height - 6)
                    .offset(x: 3 + width * CGFloat(index))
                    .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72), value: index)
                    .accessibilityHidden(true)
                HStack(spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                        let on = option.value == selection
                        Button {
                            guard !on else { return }
                            GameAudio.shared.play(.uiTap)
                            selection = option.value
                        } label: {
                            HStack(spacing: 6) {
                                if let symbol = option.symbol { Image(sign: symbol).font(.system(size: 12, weight: .bold)) }
                                Text(option.label).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .font(ArenaMenuStyle.font(13, .bold))
                            .foregroundStyle(on ? ArenaMenuStyle.gold : ArenaMenuStyle.dim)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(BrandPressStyle())
                        .accessibilityLabel(option.label)
                        .accessibilityAddTraits(on ? [.isSelected] : [])
                        .accessibilityIdentifier(option.identifier)
                    }
                }
                .padding(3)
            }
        }
        .frame(height: 40)
        .background(Capsule().fill(ArenaMenuStyle.veil(0.055)))
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
        .padding(.top, 4).padding(.bottom, 8)
    }
}

/// A seat's portrait (web SeatAvatar): the player's initial on their seat colour with a green dot while connected; an open
/// seat is a dashed ring.
struct ArenaSeatAvatar: View {
    var name: String?
    let seat: Int
    var connected: Bool? = nil
    /// 34 in a room, 30 on a table browser card.
    var size: CGFloat = 34
    private static let colours: [UInt32] = [0xE8BE70, 0x7FB0E8, 0x9FD28A, 0xE88A7F]

    var body: some View {
        Group {
            if LookSkin.look != .today {
                LookSeat(name: name, seat: seat % 4, size: size).overlay(alignment: .bottomTrailing) {
                    if let connected { Circle().fill(connected ? FriendOnlineDot.color : ArenaMenuStyle.dim).frame(width: 10, height: 10).offset(x: 2, y: 2) }
                }
            } else if let name {
                let colour = Color(hex: Self.colours[seat % 4])
                Text(name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?")
                    .font(ArenaMenuStyle.title(size > 34 ? size * 0.44 : min(15, size * 0.47))).foregroundStyle(Color(hex: 0x1C120A))
                    .frame(width: size, height: size)
                    .background(Circle().fill(RadialGradient(colors: [Color.white.opacity(0.53), .clear], center: UnitPoint(x: 0.35, y: 0.3),
                                                             startRadius: 0, endRadius: size * 14 / 34)).background(Circle().fill(colour)))
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.5), lineWidth: 2))
                    .background(Circle().stroke(colour.opacity(0.6), lineWidth: 1).padding(-1.5))
                    .overlay(alignment: .bottomTrailing) {
                        if let connected {
                            Circle().fill(connected ? Color(hex: 0x6FD27A) : Color(hex: 0x8A8178)).frame(width: 10, height: 10)
                                .overlay(Circle().strokeBorder(Color(hex: 0x15110D), lineWidth: 2))
                                .offset(x: 2, y: 2)
                        }
                    }
            } else {
                Circle().strokeBorder(ArenaMenuStyle.veil(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A house rule or a mood as a chip: gold while on, quiet glass while off; a button when it can change.
struct ArenaRuleChip: View {
    let text: String
    let on: Bool
    var toggle: (() -> Void)? = nil
    var identifier: String
    /// The table browser's cards use a smaller chip.
    var small = false

    init(text: String, on: Bool, toggle: (() -> Void)? = nil, identifier: String, small: Bool = false) {
        self.text = text; self.on = on; self.toggle = toggle; self.identifier = identifier; self.small = small
    }

    init(rule: PackDraft.HouseRule, on: Bool, toggle: (() -> Void)? = nil, identifier: String? = nil, small: Bool = false) {
        self.init(text: rule.chip, on: on, toggle: toggle, identifier: identifier ?? "rule.\(rule.rawValue)", small: small)
    }

    var body: some View {
        let classic = LookSkin.look == .today
        let face = Text(text).font(ArenaMenuStyle.label(small ? (classic ? 11.5 : 13) : 14.5, .semibold)).lineLimit(1).fixedSize()
            .foregroundStyle(!classic ? LookChip.words(on: on) : on ? Color(red: 0.11, green: 0.06, blue: 0.03) : ArenaMenuStyle.text.opacity(0.86))
            .padding(.horizontal, small ? 9 : 14).padding(.vertical, small ? 5 : 9)
            .lookChip(on: on) { Capsule().fill(on ? AnyShapeStyle(ArenaMenuStyle.goldFill) : AnyShapeStyle(ArenaMenuStyle.veil(0.08))) }
        if let toggle {
            Button { GameAudio.shared.play(.uiTap); toggle() } label: { face }
                .buttonStyle(BrandPressStyle())
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityIdentifier(identifier)
        } else {
            face.accessibilityIdentifier(identifier)
        }
    }
}
