import SwiftUI

// Finding a game (Caleb, 2026-12-30: "full redesign, rework of this"): one screen. Your deck's art at the top, the ways to
// play as words, the chosen way's options on the page itself, and Play at the foot. The deck is the one you came with;
// Change opens your decks over the page. Tables are a page of their own (TablesPage). No boxes: only cards, art and buttons
// have edges.

/// The page both ways of starting a game share: art to the top edge, then what the page asks, then one button.
/// Upright the art is a band across the top; sideways it is the left of the screen.
struct PlayScaffold<Hero: View, Words: View, Options: View, Foot: View>: View {
    let compact: Bool
    let art: PlayHeroArt
    var back: (() -> Void)?
    var backIdentifier = "lobby.back"
    /// The art takes most of an upright screen: a page with little to ask.
    var tall = false
    /// What a new look puts at the top in place of the art with `hero` on it.
    var stage: LookStageModel? = nil
    /// Which page a new look's ground is for.
    var page: LookPage = .play
    /// The draft's first page: a new look stands its packs, in 3D, at the top.
    var packs: LookPackStageModel? = nil
    @ViewBuilder let hero: () -> Hero
    @ViewBuilder let words: () -> Words
    @ViewBuilder let options: () -> Options
    @ViewBuilder let foot: () -> Foot
    @State private var typing = false

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            ZStack(alignment: .topLeading) {
                PageGround(page: page)
                if compact {
                    // The art starts at the very top of the screen, under the clock.
                    let height = typing ? 96 : tall ? proxy.size.height * 0.60 : max(176, min(300, proxy.size.height * 0.32))
                    VStack(spacing: 0) {
                        if LookSkin.look != .today, let stage, !typing {
                            // On a smaller phone the picture gives way, so every row stands clear of the button (pictures at 393 x 852, 2027-01-01).
                            // Tavern's candles are taller than the other looks' ways to choose.
                            let room = CGSize(width: proxy.size.width, height: (tall ? height : max(LookSkin.look == .tavern ? 204 : 236, min(360, proxy.size.height * 0.4, proxy.size.height - 516))) + top)
                            LookPlayStage(model: stage, size: room, top: top, back: back != nil).frame(width: room.width, height: room.height)
                        } else if LookSkin.look != .today, let packs, !typing {
                            let room = CGSize(width: proxy.size.width, height: max(270, min(440, proxy.size.height * 0.48)) + top)
                            LookPackStage(model: packs, size: room, top: top).frame(width: room.width, height: room.height)
                        } else {
                            heroBand.frame(height: height + top)
                        }
                        if !typing { words().padding(.top, 8) }
                        scroller
                        footer
                    }
                    .padding(.bottom, proxy.safeAreaInsets.bottom)
                    .ignoresSafeArea(edges: [.top, .bottom])
                } else {
                    HStack(spacing: 0) {
                        heroBand.frame(width: proxy.size.width * 0.42)
                        VStack(spacing: 0) { if !typing { words().padding(.top, 8) }; scroller; footer }.frame(maxWidth: .infinity)
                    }
                }
                if let back {
                    PlayBackButton(identifier: backIdentifier, action: back).padding(.leading, 10).padding(.top, compact ? 2 : 10)
                }
            }
        }
        .foregroundStyle(ArenaMenuStyle.text).tint(ArenaMenuStyle.gold)
        // The keyboard is up (a player's name): the art and the ways to play make room for the field.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in withAnimation(.easeOut(duration: 0.2)) { typing = true } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in withAnimation(.easeOut(duration: 0.2)) { typing = false } }
    }

    private var heroBand: some View {
        ZStack(alignment: .bottomLeading) {
            art.id(art.key).transition(.opacity)
                // On a new look's own ground the art fades into whatever is painted there; on a light page before the name starts, which is dark ink.
                .mask {
                    let painted = LookSkin.look != .today, early = LookSkin.current.light && !compact
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: !painted ? 1 : early ? 0.4 : 0.62), .init(color: painted ? .clear : .black, location: early ? 0.76 : 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .mask { if LookSkin.look == .today || compact { Color.black } else { LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) } }
                .overlay {
                    if LookSkin.look == .today {
                    LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0.5), location: 0), .init(color: .clear, location: 0.26),
                                           .init(color: .clear, location: 0.42), .init(color: ArenaGlass.ground.opacity(0.82), location: 0.8),
                                           .init(color: ArenaGlass.ground, location: 1)], startPoint: .top, endPoint: .bottom)
                    }
                }
                .overlay { if !compact, LookSkin.look == .today { LinearGradient(stops: [.init(color: .clear, location: 0.6), .init(color: ArenaGlass.ground, location: 1)], startPoint: .leading, endPoint: .trailing) } }
                .ignoresSafeArea(edges: compact ? [] : [.vertical, .leading])
                .accessibilityHidden(true)
            hero().padding(.horizontal, 20).padding(.bottom, compact ? 10 : 22)
        }
        .animation(.easeOut(duration: 0.25), value: art.key)
    }

    private var scroller: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { options() }
                .frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 26)
        }
        .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
        .mask(ArenaScrollFade(depth: 22))
        .accessibilityIdentifier("lobby.scroll")
    }

    private var footer: some View {
        VStack(spacing: 10) { foot() }
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, compact ? 10 : 16)
    }
}

/// What stands behind a page's title: a commander's art, or a picture shipped with the app.
struct PlayHeroArt: View {
    var commander: String? = nil
    var colors: [String] = []
    var shipped: ArenaHomeArt? = nil
    var key: String { shipped?.asset ?? commander ?? "none" }

    var body: some View {
        if let shipped { ArenaFocusedArt(art: shipped) }
        else { ArenaArt(name: commander ?? "", colors: colors, variant: .inspection, focus: 0.16) }
    }
}

struct PlayBackButton: View {
    var symbol = "chevron.left"
    var identifier = "lobby.back"
    let action: () -> Void

    var body: some View {
        Button { GameAudio.shared.play(.uiBack); action() } label: {
            Group {
                if LookSkin.look == .today {
                    Image(sign: symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(ArenaMenuStyle.text)
                        .frame(width: 40, height: 40).background(Circle().fill(Color(red: 0.12, green: 0.13, blue: 0.16).opacity(0.82)))
                } else {
                    LookIconFace(symbol: symbol)
                }
            }
            .frame(width: 48, height: 48).contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(String(localized: "Back")).accessibilityIdentifier(identifier)
    }
}

/// Your deck on the page's art: its name, its bracket, its colours, and Change.
struct PlayDeckTitle: View {
    let name: String?
    let colors: [String]
    let bracket: CommanderBracket?
    let explain: () -> Void
    /// Nil while the deck can't change (a table is starting).
    var change: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Text(name ?? String(localized: "Choose a deck")).font(ArenaMenuStyle.title(29)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(2).minimumScaleFactor(0.7).shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 5, y: 1)
                    .accessibilityIdentifier("play.deck.name")
                ArenaPips(colors: colors, size: 17)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                if let bracket {
                    Button(action: explain) {
                        HStack(spacing: 5) {
                            Text(bracket.title).font(ArenaMenuStyle.font(14, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            Image(sign: "info.circle").font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(SwellStyle.bracket(bracket.rawValue)).shadow(color: ArenaMenuStyle.shade, radius: 3)
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(BrandPressStyle())
                    .accessibilityLabel(String(localized: "\(bracket.title). Bracket details")).accessibilityIdentifier("play.deck.bracket")
                }
                Spacer(minLength: 0)
                if let change {
                    Button(String(localized: "Change deck")) { GameAudio.shared.play(.uiOpen); change() }
                        .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true)).accessibilityIdentifier("play.changeDeck")
                }
            }
        }
    }
}

/// The ways to play as pictures, all of them in view (Caleb, 2026-12-30: "each mode to have a nice card, that would be better
/// than simple text"): the chosen one opens wide and lights up, the others stand slim beside it.
struct PlayModeCards: View {
    let modes: [ArenaPlayMode]
    @Binding var selection: ArenaPlayMode
    var height: CGFloat = 118
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = 8, room = proxy.size.width - gap * CGFloat(max(0, modes.count - 1))
            // The chosen card is worth two of the others.
            let slim = room / (CGFloat(modes.count) + 1)
            HStack(spacing: gap) { ForEach(modes) { mode in card(mode, width: mode == selection ? slim * 2 : slim) } }
        }
        .frame(height: height).padding(.horizontal, 20)
        .accessibilityElement(children: .contain)
    }

    fileprivate var options: [LookOption] {
        modes.map { mode in LookOption(id: mode.rawValue, title: mode.title, on: mode == selection, identifier: "play.\(mode.rawValue)", art: mode.art) { selection = mode } }
    }

    private func card(_ mode: ArenaPlayMode, width: CGFloat) -> some View {
        let on = mode == selection, shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button {
            GameAudio.shared.play(.uiTap); GameHaptics.selection()
            withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.84)) { selection = mode }
        } label: {
            ZStack(alignment: .bottom) {
                ArenaFocusedArt(art: mode.art).saturation(on ? 1 : 0.55).brightness(on ? 0 : -0.1)
                LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: ArenaMenuStyle.captionShade, location: 0.95)], startPoint: .top, endPoint: .bottom)
                Text(mode.title).font(ArenaMenuStyle.title(on ? 19 : 13.5)).foregroundStyle(on ? .white : ArenaMenuStyle.caption.opacity(0.88))
                    .lineLimit(1).minimumScaleFactor(0.7).shadow(color: .black, radius: 3).padding(.horizontal, 3).padding(.bottom, on ? 10 : 11)
            }
            .frame(width: width, height: height)
            .clipShape(shape)
            .overlay(shape.strokeBorder(on ? ArenaMenuStyle.emberWord : .clear, lineWidth: 2))
            .shadow(color: on ? ArenaMenuStyle.ember.opacity(0.5) : .clear, radius: 9)
            .contentShape(shape)
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(mode.title).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("play.\(mode.rawValue)")
    }
}

extension ArenaPlayMode {
    /// The picture on this way's card, shipped with the app.
    var art: ArenaHomeArt {
        switch self {
        case .quick: ArenaHomeArt(asset: "home-art-krenko", focus: UnitPoint(x: 0.5, y: 0.36))
        case .ranked: ArenaHomeArt(asset: "home-art-miirym", focus: UnitPoint(x: 0.5, y: 0.38))
        case .custom: ArenaHomeArt(asset: "home-art-edgar-markov", focus: UnitPoint(x: 0.5, y: 0.3))
        case .draft: ArenaHomeArt(asset: "home-art-atraxa", focus: UnitPoint(x: 0.5, y: 0.2))
        case .friends: ArenaHomeArt(asset: "home-art-yshtola", focus: UnitPoint(x: 0.53, y: 0.24))
        }
    }
}

/// Choices as words side by side, the chosen one lit over an ember line.
struct PlayWords<Value: Hashable>: View {
    let options: [(value: Value, title: String, identifier: String)]
    @Binding var selection: Value
    var size: CGFloat = 17

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(options, id: \.value) { option in
                        let on = option.value == selection
                        Button {
                            GameAudio.shared.play(.uiTap); GameHaptics.selection()
                            withAnimation(.easeOut(duration: 0.2)) { selection = option.value; reader.scrollTo(option.value) }
                        } label: {
                            Group {
                                if LookSkin.look == .today {
                                    Text(option.title).font(ArenaMenuStyle.title(size, .semibold)).foregroundStyle(on ? ArenaMenuStyle.bright : ArenaMenuStyle.dim)
                                        .lineLimit(1).fixedSize().padding(.bottom, 7)
                                        .overlay(alignment: .bottom) { Capsule().fill(on ? ArenaMenuStyle.emberWord : .clear).frame(height: 3).shadow(color: on ? ArenaMenuStyle.ember : .clear, radius: 5) }
                                } else {
                                    LookWord(title: option.title, on: on, size: size)
                                }
                            }
                                .padding(.horizontal, 9).frame(minHeight: 48).contentShape(Rectangle())
                        }
                        .buttonStyle(BrandPressStyle()).id(option.value)
                        .accessibilityAddTraits(on ? [.isSelected] : []).accessibilityIdentifier(option.identifier)
                    }
                }
                .padding(.horizontal, 11)
            }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }
}

/// A setting on one line: what it is, what it is set to; a tap changes it.
struct PlayRow: View {
    let title: String
    let value: String
    var symbol = "chevron.right"
    var identifier: String
    let action: () -> Void

    var body: some View {
        Button { GameAudio.shared.play(.uiTap); action() } label: { PlayRowLabel(title: title, value: value, symbol: symbol) }
            .buttonStyle(BrandPressStyle())
            .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(value).accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(identifier)
    }
}

struct PlayRowLabel: View {
    let title: String
    var value = ""
    var symbol = "chevron.right"

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(ArenaMenuStyle.label(16, .medium)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).fixedSize()
            Spacer(minLength: 8)
            Text(value).font(ArenaMenuStyle.title(16, .semibold)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1).minimumScaleFactor(0.75)
            Image(sign: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold.opacity(0.8))
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .overlay(alignment: .bottom) { RowRule(strength: 0.08) }
        .contentShape(Rectangle())
    }
}

/// A heading on the page.
struct PlayHead: View {
    let text: String
    var body: some View {
        Group { if LookSkin.look == .today { Text(text).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text) } else { LookHead(title: text) } }
            .padding(.top, 20).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
    }
}

/// What parts a row from the next: a hairline, or the look's own.
struct RowRule: View {
    var strength = 0.08
    var body: some View { if LookSkin.look == .today { Rectangle().fill(ArenaMenuStyle.veil(strength)).frame(height: 1) } else { LookRule() } }
}

// MARK: - Setting up a game

/// Play: the chosen way's options over your deck, and the button that starts it.
struct ArenaPlayPanel: View {
    let model: ArenaPlayPanelModel
    let compact: Bool
    @State private var choosingDeck = false
    /// The table hosted from here.
    @State private var host = TableHostChoice()
    @State private var enteringCode = false

    var body: some View {
        ZStack {
            switch model.tab.wrappedValue {
            case .find: setup
            case .tables: TablesPage(model: model, compact: compact, changeDeck: { choosingDeck = true }, enterCode: { enteringCode = true })
            case .host: hosting
            }
            if choosingDeck {
                PlayDeckChooser(model: model, compact: compact, close: { choosingDeck = false })
                    .transition(.move(edge: .bottom).combined(with: .opacity)).zIndex(2)
            }
            if enteringCode {
                TableCodePanel(join: { code in enteringCode = false; model.joinCode(code) }, close: { enteringCode = false })
                    .transition(.opacity).zIndex(3)
            }
        }
        // Draft is one touch away from here.
        .onAppear { PackFan.warm() }
        .animation(.spring(response: 0.36, dampingFraction: 0.9), value: choosingDeck)
        .animation(.easeOut(duration: 0.2), value: enteringCode)
        // The open tables refresh every 15 s while they show (the heartbeat keeps them otherwise).
        .task(id: model.tab.wrappedValue) {
            guard model.tab.wrappedValue == .tables else { return }
            while !Task.isCancelled {
                await model.refreshLobby()
                try? await Task.sleep(for: .seconds(15))
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("play.panel")
    }

    private var mode: ArenaPlayMode { model.mode.wrappedValue }

    private var heroArt: PlayHeroArt {
        if model.tab.wrappedValue == .find, mode == .draft {
            return PlayHeroArt(shipped: ArenaHomeArt(asset: "home-art-atraxa", focus: UnitPoint(x: 0.5, y: 0.2)))
        }
        return PlayHeroArt(commander: model.selectedDeck?.commander, colors: model.selectedDeck?.colors ?? [])
    }

    private var deckTitle: some View {
        PlayDeckTitle(name: model.deckName, colors: model.selectedDeck?.colors ?? [], bracket: model.deckBracket, explain: model.explainBracket,
                      change: model.busy ? nil : { choosingDeck = true })
    }

    private var stage: LookStageModel {
        let drafting = model.tab.wrappedValue == .find && mode == .draft
        let deck = model.selectedDeck.map { LookDeckTileModel(name: $0.name, commander: $0.commander, colors: $0.colors, bracket: model.deckBracket) }
        return LookStageModel(art: heroArt, deck: drafting ? nil : deck,
                              name: drafting ? String(localized: "Commander Draft") : model.deckName ?? String(localized: "Choose a deck"),
                              explain: drafting || model.deckBracket == nil ? nil : model.explainBracket, change: drafting || model.busy ? nil : { choosingDeck = true })
    }

    private var setup: some View {
        PlayScaffold(compact: compact, art: heroArt, back: model.busy ? nil : model.close, tall: mode == .draft, stage: stage) {
            if mode == .draft {
                Text(String(localized: "Commander Draft")).font(ArenaMenuStyle.title(29)).shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 5, y: 1)
            } else { deckTitle }
        } words: {
            let ways = PlayModeCards(modes: ArenaPlayMode.allCases.filter { $0 != .draft || model.draftReady }, selection: model.mode, height: compact ? 118 : 84)
            Group { if LookSkin.look != .today && compact { LookChoice(kind: .mode, options: ways.options).accessibilityElement(children: .contain) } else { ways } }
                .disabled(model.busy).opacity(model.busy ? 0.4 : 1)
        } options: {
            if mode != .draft { model.deckCheck }
            switch mode {
            case .quick: PlayQuickOptions(model: model)
            case .ranked: ranked
            case .custom: model.customTable
            case .draft: EmptyView()
            case .friends: friends
            }
        } foot: { foot }
    }

    // MARK: Ranked

    @ViewBuilder private var ranked: some View {
        let rank = model.rank
        VStack(spacing: 10) {
            RankBadge(position: rank.shownPosition, size: model.search == nil ? 96 : 64, showsPips: true, unplaced: rank.isPlacing)
            Text(rank.shownTitle).font(ArenaMenuStyle.title(27)).foregroundStyle(ArenaMenuStyle.text)
            Text(String(localized: "\(rank.wins) wins · \(rank.losses) losses")).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim)
        }
        .frame(maxWidth: .infinity).padding(.top, 6).padding(.bottom, 14)
        .accessibilityElement(children: .combine).accessibilityIdentifier("ranked.standing")
        if model.search == nil {
            if !model.rankedEligible, let bracket = model.deckBracket {
                Label(String(localized: "\(bracket.title) is above \(rank.deckLimitTier.name)'s limit (Bracket \(rank.deckLimitTier.maxDeckBracket)). Choose another deck."),
                      sign: "exclamationmark.triangle.fill")
                    .font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(LookSkin.current.light ? DeckStudioPalette.warning : Color(red: 1, green: 0.72, blue: 0.5))
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
                    .accessibilityIdentifier("ranked.ineligible")
            }
            if !model.canSearchPeople {
                Text(String(localized: "Profiles are offline: an AI takes the seat, and counts the same."))
                    .font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim).fixedSize(horizontal: false, vertical: true).padding(.bottom, 6)
            }
            if !model.ownedTables.isEmpty { ArenaTableRow(tables: model.ownedTables) }
            let season = PlayRow(title: String(localized: "Season"), value: "", identifier: "ranked.hall", action: model.rankedHall)
            let leaderboard = PlayRow(title: String(localized: "Leaderboard"), value: "", identifier: "ranked.leaderboard", action: model.leaderboard)
            if LookSkin.look == .today { season; leaderboard } else {
                // Side by side, or the second lies under Find Match.
                ViewThatFits(in: .horizontal) { HStack(spacing: 24) { season; leaderboard }; VStack(spacing: 0) { season; leaderboard } }
            }
        }
    }

    // MARK: Friends

    private var friends: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            way(String(localized: "Challenge a friend"), "challenge", ArenaHomeArt(asset: "home-art-ur-dragon", focus: UnitPoint(x: 0.64, y: 0.3)), model.challengeFriend)
            way(String(localized: "Host a table"), "host", ArenaHomeArt(asset: "home-art-edgar-markov", focus: UnitPoint(x: 0.5, y: 0.3))) { host.listed = false; model.tab.wrappedValue = .host }
            way(String(localized: "Join with a code"), "join", ArenaHomeArt(asset: "home-art-giada", focus: UnitPoint(x: 0.62, y: 0.42))) { enteringCode = true }
            way(String(localized: "Game Center"), "gamecenter", ArenaHomeArt(asset: "home-art-krenko", focus: UnitPoint(x: 0.5, y: 0.4)), model.gameCenter)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain).accessibilityIdentifier("play.friends.ways")
    }

    private func way(_ title: String, _ identifier: String, _ art: ArenaHomeArt, _ action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button { GameAudio.shared.play(.uiOpen); action() } label: {
            if LookSkin.look != .today {
                LookDoor(title: title) { ArenaFocusedArt(art: art) }.frame(height: compact ? 158 : 112).contentShape(Rectangle())
            } else {
            ZStack(alignment: .bottomLeading) {
                ArenaFocusedArt(art: art)
                LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: ArenaGlass.ground.opacity(0.95), location: 0.95)], startPoint: .top, endPoint: .bottom)
                Text(title).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text).multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.8)
                    .shadow(color: ArenaMenuStyle.shade, radius: 3).padding(12)
            }
            .frame(height: compact ? 144 : 104).clipShape(shape).contentShape(shape)
            }
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityAddTraits(.isButton).accessibilityIdentifier("friends.\(identifier)")
    }

    // MARK: The button

    @ViewBuilder private var foot: some View {
        if let phase = model.search {
            ArenaSearchStatus(phase: phase, playAINow: model.playAINow)
            big(String(localized: "Cancel"), "ranked.search.cancel", cancel: true, action: model.cancelSearch)
                .disabled({ if case .matched = model.search { return true }; return false }())
        } else if let friend = model.waitingFor {
            VStack(spacing: 2) {
                Text(String(localized: "Waiting for \(friend)…")).font(ArenaMenuStyle.title(17)).foregroundStyle(ArenaMenuStyle.text)
                Text(String(localized: "Your challenge is on its way.")).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
            .accessibilityElement(children: .combine).accessibilityIdentifier("challenge.waiting")
            big(String(localized: "Withdraw"), "challenge.cancel", cancel: true, action: model.cancelChallenge)
        } else {
            if let status = model.status {
                Text(status).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(2).multilineTextAlignment(.center)
            }
            switch mode {
            case .quick: big(String(localized: "Play"), "quick.start", action: model.startQuick).disabled(!model.mayStart)
            case .ranked: big(String(localized: "Find Match"), "ranked.find", action: model.findRanked).disabled(!model.mayStart || !model.rankedEligible)
            case .custom: big(String(localized: "Play"), "play.start", action: model.startCustom).disabled(!model.mayStartCustom).accessibilityLabel("Start game")
            case .draft: big(model.draftSaved ? String(localized: "Continue Draft") : String(localized: "Draft"), "draft.open", action: model.openDraft)
            case .friends: EmptyView()
            }
        }
    }

    private func big(_ title: String, _ identifier: String, cancel: Bool = false, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(ArenaPlayButtonStyle(cancel: cancel, fontSize: 24)).frame(height: compact ? 60 : 50)
            .accessibilityIdentifier(identifier)
    }

    // MARK: Hosting a table

    private var hosting: some View {
        PlayScaffold(compact: compact, art: heroArt, back: { model.tab.wrappedValue = .tables }, stage: stage) { deckTitle } words: {
            Text(String(localized: "Host a table")).font(ArenaMenuStyle.title(23)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 8).accessibilityAddTraits(.isHeader)
        } options: {
            HStack(alignment: .top, spacing: 26) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(localized: "Players")).font(ArenaMenuStyle.label(13, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
                    PlayNumbers(options: [2, 3, 4], selection: $host.seats, identifier: "tables.host.seats")
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(localized: "Who can join")).font(ArenaMenuStyle.label(13, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
                    PlayWords(options: [(true, String(localized: "Anyone"), "tables.host.public"), (false, String(localized: "Code only"), "tables.host.code")], selection: $host.listed)
                        .padding(.leading, -20)
                }
            }
            PlayHead(text: host.brackets?.title ?? String(localized: "Any bracket")).accessibilityIdentifier("tables.brackets.title")
            PlayBracketPicker(brackets: $host.brackets)
            PlayHead(text: String(localized: "Mood"))
            FlowChips(spacing: 8) {
                ForEach(TableTag.allCases) { tag in
                    ArenaRuleChip(text: tag.title, on: host.tags.contains(tag), toggle: { host.tags = TableTag.toggled(tag, in: host.tags) }, identifier: "tables.tag.\(tag.rawValue)")
                }
            }
            .accessibilityElement(children: .contain).accessibilityIdentifier("tables.host.tags")
            PlayHead(text: String(localized: "House rules"))
            FlowChips(spacing: 8) {
                ForEach(PackDraft.HouseRule.allCases) { rule in
                    let on = host.rules.contains(rule)
                    ArenaRuleChip(rule: rule, on: on, toggle: { if on { host.rules.removeAll { $0 == rule } } else { host.rules.append(rule) } }, identifier: "tables.rule.\(rule.rawValue)")
                }
            }
            .accessibilityElement(children: .contain).accessibilityIdentifier("tables.host.rules")
        } foot: {
            // The host plays by the table's terms too.
            if let refusal = host.refusal(model.tableDeck) {
                Text(String(localized: "Your deck doesn't fit: \(refusal)")).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                    .lineLimit(1).minimumScaleFactor(0.8).accessibilityIdentifier("tables.host.refusal")
            }
            big(String(localized: "Open the table"), "tables.host") { model.hostTable(host) }
                .disabled(!model.mayStart || host.refusal(model.tableDeck) != nil)
        }
    }
}

/// A few numbers side by side, the chosen one large and lit.
struct PlayNumbers: View {
    let options: [Int]
    @Binding var selection: Int
    let identifier: String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { value in
                let on = value == selection
                Button { GameAudio.shared.play(.uiTap); GameHaptics.selection(); withAnimation(.easeOut(duration: 0.2)) { selection = value } } label: {
                    Group {
                        if LookSkin.look == .today {
                            Text("\(value)").font(ArenaMenuStyle.title(on ? 27 : 21)).monospacedDigit().foregroundStyle(on ? ArenaMenuStyle.gold : ArenaMenuStyle.dim)
                                .shadow(color: on ? ArenaMenuStyle.gold.opacity(0.5) : .clear, radius: 8)
                        } else {
                            LookWord(title: "\(value)", on: on, size: 21)
                        }
                    }
                        .frame(width: 42, height: 48).contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle()).accessibilityAddTraits(on ? [.isSelected] : []).accessibilityIdentifier("\(identifier).\(value)")
            }
        }
        .padding(.leading, -12)
    }
}

/// The five brackets a host takes, each in its own colour: tap one for only that, another to stretch the range, none for any
/// deck.
struct PlayBracketPicker: View {
    @Binding var brackets: TableBrackets?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(CommanderBracket.allCases) { bracket in
                let on = brackets?.allows(bracket.rawValue) ?? false, tone = SwellStyle.bracket(bracket.rawValue)
                // Each name has its own width and the space is shared out between them, so all five are the same size.
                if bracket != .exhibition { Spacer(minLength: 3) }
                Button {
                    GameAudio.shared.play(.uiTap); GameHaptics.selection()
                    withAnimation(.easeOut(duration: 0.2)) { brackets = TableBrackets.tapped(bracket.rawValue, in: brackets) }
                } label: {
                    VStack(spacing: 3) {
                        Text("\(bracket.rawValue)").font(ArenaMenuStyle.title(on ? 30 : 23)).foregroundStyle(on ? tone : ArenaMenuStyle.dim)
                            .shadow(color: on ? tone.opacity(0.6) : .clear, radius: 8).frame(height: 34)
                        Text(bracket.name).font(ArenaMenuStyle.label(13, .semibold)).foregroundStyle(on ? ArenaMenuStyle.text : ArenaMenuStyle.dim).lineLimit(1).minimumScaleFactor(0.62)
                    }
                    .frame(minWidth: 40, minHeight: 56).contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .accessibilityLabel(bracket.title).accessibilityAddTraits(on ? [.isSelected] : []).accessibilityIdentifier("tables.bracket.\(bracket.rawValue)")
            }
        }
    }
}

/// Quick Match (docs/DECK_POWER.md): how strong the opponent is, who goes first and the table. Fine-tune adds the opponent's
/// bracket, their deck and the AI's skill.
struct PlayQuickOptions: View {
    let model: ArenaPlayPanelModel
    private var tuned: Bool { model.quickLevel.wrappedValue == "advanced" }
    private static let levels: [(value: String, name: String, pips: Int)] = [
        ("easy", String(localized: "Easy"), 1), ("medium", String(localized: "Medium"), 2), ("hard", String(localized: "Hard"), 3),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "Opponent")).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
            if LookSkin.look == .today {
                HStack(spacing: 0) { ForEach(Self.levels, id: \.value) { level in word(level.name, level.value, level.pips) } }.padding(.top, 4).padding(.bottom, 6)
            } else {
                LookChoice(kind: .level, options: Self.levels.map { level in
                    LookOption(id: level.value, title: level.name, on: model.quickLevel.wrappedValue == level.value, identifier: "quick.level.\(level.value)", level: level.pips) { model.quickLevel.wrappedValue = level.value }
                })
                .padding(.vertical, 6).accessibilityElement(children: .contain)
            }
            first
            if tuned { tuning } else if !model.ownedTables.isEmpty { ArenaTableRow(tables: model.ownedTables) }
            PlayRow(title: String(localized: "Fine-tune the opponent"), value: tuned ? String(localized: "On") : "", symbol: tuned ? "xmark" : "slider.horizontal.3", identifier: "quick.level.advanced") {
                withAnimation(.easeOut(duration: 0.2)) { model.quickLevel.wrappedValue = tuned ? "medium" : "advanced" }
            }
            if !model.recent.isEmpty { again }
        }
    }

    /// The last tables, your commander facing theirs; a tap deals the same two decks again.
    private var again: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlayHead(text: String(localized: "Play again"))
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(model.recent) { table in
                        Button { GameAudio.shared.play(.uiConfirm); model.playAgain(table) } label: {
                            VStack(spacing: 6) {
                                HStack(spacing: -14) {
                                    ArenaArt(name: table.commander ?? "", focus: 0.2).frame(width: 58, height: 58).clipShape(Circle())
                                    ArenaArt(name: table.opponentCommander ?? "", focus: 0.2).frame(width: 58, height: 58).clipShape(Circle())
                                        .overlay(Circle().strokeBorder(ArenaGlass.ground, lineWidth: 2)).zIndex(-1)
                                }
                                Text(table.opponentName).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
                                Text(table.won == nil ? String(localized: "Draw") : table.won == true ? String(localized: "Won") : String(localized: "Lost"))
                                    .font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(table.won == true ? ArenaMenuStyle.gold : ArenaMenuStyle.dim)
                            }
                            .frame(width: 112).contentShape(Rectangle())
                        }
                        .buttonStyle(BrandPressStyle())
                        .accessibilityElement(children: .ignore).accessibilityLabel(String(localized: "Play \(table.deckName) against \(table.opponentName) again")).accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier("quick.again.\(table.opponentDeckID)")
                    }
                }
            }
            .scrollIndicators(.hidden).scrollClipDisabled()
        }
    }

    private func word(_ name: String, _ value: String, _ pips: Int) -> some View {
        let on = model.quickLevel.wrappedValue == value
        return Button {
            GameAudio.shared.play(.uiTap); GameHaptics.selection()
            withAnimation(.easeOut(duration: 0.18)) { model.quickLevel.wrappedValue = value }
        } label: {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(1...3, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 1.5).fill(index <= pips ? AnyShapeStyle(ArenaMenuStyle.goldFill) : AnyShapeStyle(ArenaMenuStyle.veil(0.18)))
                            .frame(width: 9, height: 9).rotationEffect(.degrees(45))
                    }
                }
                .opacity(on ? 1 : 0.6)
                Text(name).font(ArenaMenuStyle.title(on ? 22 : 18)).foregroundStyle(on ? ArenaMenuStyle.bright : ArenaMenuStyle.dim).frame(height: 26)
                Capsule().fill(on ? ArenaMenuStyle.emberWord : .clear).frame(width: 46, height: 3).shadow(color: on ? ArenaMenuStyle.ember : .clear, radius: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 68).contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("quick.level.\(value)")
    }

    private var first: some View { PlayFirstRow(choice: model.startingPlayer) }

    @ViewBuilder private var tuning: some View {
        let brackets = CommanderBracket.allCases, own = model.deckBracket?.rawValue
        PlayHead(text: brackets.first { $0.rawValue == model.quickBracket.wrappedValue }?.title ?? String(localized: "Their deck matches yours"))
        HStack(spacing: 0) {
            ForEach(brackets) { bracket in
                let on = model.quickBracket.wrappedValue == bracket.rawValue || (model.quickBracket.wrappedValue == 0 && own == bracket.rawValue)
                Button {
                    GameAudio.shared.play(.uiTap)
                    withAnimation(.easeOut(duration: 0.2)) { model.quickBracket.wrappedValue = model.quickBracket.wrappedValue == bracket.rawValue ? 0 : bracket.rawValue }
                } label: {
                    Text("\(bracket.rawValue)").font(ArenaMenuStyle.title(on ? 30 : 23)).foregroundStyle(on ? SwellStyle.bracket(bracket.rawValue) : ArenaMenuStyle.dim)
                        .shadow(color: on ? SwellStyle.bracket(bracket.rawValue).opacity(0.6) : .clear, radius: 8).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle()).accessibilityLabel(bracket.title).accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityIdentifier("quick.bracket.\(bracket.rawValue)")
            }
        }
        opponentDeck
        ArenaTableRow()
        ArenaStepper(title: String(localized: "AI skill"), value: model.quickSkill, range: 1...10, identifier: "quick.skill", compact: true)
            .accessibilityHint(String(localized: "3 is a fair fight. Higher skill thinks longer."))
    }

    private var opponentDeck: some View {
        let pool = AIDeckPool.pool(for: model.quickResolvedBracket), chosen = pool.first { $0.id == model.quickDeckID.wrappedValue }
        return TavernMenu(arrowEdge: .top, scrollHeight: 300, scrollAnchor: AnyHashable(model.quickDeckID.wrappedValue)) {
            TavernMenuItem(title: String(localized: "Surprise me"), systemImage: chosen == nil ? "diamond.fill" : nil) { model.quickDeckID.wrappedValue = "" }
                .id(AnyHashable(""))
            ForEach(pool, id: \.id) { deck in
                TavernMenuItem(title: "\(deck.name) · \(deck.commander)", systemImage: deck.id == chosen?.id ? "diamond.fill" : nil) { model.quickDeckID.wrappedValue = deck.id }
                    .id(AnyHashable(deck.id))
            }
        } label: { PlayRowLabel(title: String(localized: "Their deck"), value: chosen?.name ?? String(localized: "Surprise me")) }
        .accessibilityLabel(String(localized: "Opponent deck, \(chosen?.name ?? String(localized: "Surprise me"))")).accessibilityIdentifier("quick.deck")
    }
}

/// Who goes first, on one line: a tap turns it between the D20 and your choice.
struct PlayFirstRow: View {
    let choice: Binding<String>
    var body: some View {
        let roll = choice.wrappedValue == "roll"
        PlayRow(title: String(localized: "Who goes first"), value: roll ? String(localized: "Roll a D20") : String(localized: "I choose"),
                symbol: roll ? "dice.fill" : "hand.point.up.left.fill", identifier: "quick.startingPlayer") { choice.wrappedValue = roll ? "choose" : "roll" }
    }
}

// MARK: - Your decks

/// Your decks over the page: a tap brings one and closes.
struct PlayDeckChooser: View {
    let sections: [ArenaDeckSection]
    let selected: Binding<String>
    let compact: Bool
    /// Nil in a table's room, where building a new deck would leave the table.
    let newDeck: (() -> Void)?
    let close: () -> Void

    init(model: ArenaPlayPanelModel, compact: Bool, close: @escaping () -> Void) {
        self.init(sections: model.sections, selected: model.selectedDeckID, compact: compact, newDeck: model.newDeck, close: close)
    }
    init(sections: [ArenaDeckSection], selected: Binding<String>, compact: Bool, newDeck: (() -> Void)?, close: @escaping () -> Void) {
        self.sections = sections; self.selected = selected; self.compact = compact; self.newDeck = newDeck; self.close = close
    }

    /// The chooser in a new look: a tap takes the deck.
    private func lookDecks(_ newDeck: (() -> Void)?) -> LookDecksModel {
        LookDecksModel(
            place: .chooser, title: String(localized: "Your decks"),
            groups: sections.map { section in
                LookDecksModel.Group(title: section.title, decks: section.decks.map { deck in
                    LookDeck(id: deck.id, tile: LookDeckTileModel(name: deck.name, commander: deck.commander, colors: deck.colors, tag: deck.tag,
                                                                  bracket: deck.bracket.flatMap(CommanderBracket.init(rawValue:)), chosen: deck.id == selected.wrappedValue),
                             playing: deck.id == selected.wrappedValue, open: deck.id == selected.wrappedValue)
                })
            },
            touch: { deck, face in
                AnyView(Button { GameAudio.shared.play(.uiConfirm); GameHaptics.selection(); selected.wrappedValue = deck.id; close() } label: { face }
                    .buttonStyle(BrandPressStyle()).accessibilityElement(children: .ignore)
                    .accessibilityLabel(deck.tile.commander.map { "\(deck.tile.name), \($0)" } ?? deck.tile.name)
                    .accessibilityAddTraits(deck.tile.chosen ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("play.deck.\(deck.id)"))
            },
            newDeck: newDeck.map { action in
                AnyView(Button(action: action) { Label(String(localized: "New deck"), sign: "plus") }
                    .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true, fontSize: 16)).accessibilityIdentifier("play.newDeck"))
            },
            close: AnyView(PlayBackButton(symbol: "xmark", identifier: "play.decks.close", action: close)))
    }

    var body: some View {
        Group {
            if LookSkin.look != .today && compact {
                GeometryReader { proxy in LookDecksPage(model: lookDecks(newDeck), size: proxy.size) }.background { LookGround(page: .decks) }
            } else {
                grid
            }
        }
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityIdentifier("play.decks")
    }

    private var grid: some View {
        VStack(spacing: 0) {
            HStack {
                Text(String(localized: "Your decks")).font(ArenaMenuStyle.title(27)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
                Spacer()
                PlayBackButton(symbol: "xmark", identifier: "play.decks.close", action: close)
            }
            .padding(.leading, 20).padding(.trailing, 10).padding(.top, compact ? 4 : 10)
            GeometryReader { proxy in
                let gap: CGFloat = 12, usable = proxy.size.width - 40, columns = max(2, Int((usable + gap) / (156 + gap)))
                let width = floor((usable - gap * CGFloat(columns - 1)) / CGFloat(columns))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(sections) { section in
                            Text(section.title).font(ArenaMenuStyle.title(20)).foregroundStyle(ArenaMenuStyle.text).padding(.top, 10).accessibilityAddTraits(.isHeader)
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: gap, alignment: .top), count: columns), alignment: .leading, spacing: gap) {
                                if section.offersNewDeck, let newDeck {
                                    Button(action: newDeck) { ArenaNewDeckTile(width: width) }.buttonStyle(BrandPressStyle()).accessibilityIdentifier("play.newDeck")
                                }
                                ForEach(section.decks) { deck in
                                    Button {
                                        GameAudio.shared.play(.uiConfirm); GameHaptics.selection()
                                        selected.wrappedValue = deck.id; close()
                                    } label: { ArenaDeckTile(deck: deck, selected: deck.id == selected.wrappedValue, width: width) }
                                        .buttonStyle(BrandPressStyle()).accessibilityIdentifier("play.deck.\(deck.id)")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20).padding(.bottom, 30)
                }
                .scrollIndicators(.hidden).mask(ArenaScrollFade(depth: 22))
            }
        }
        .background(PageGround(page: .sheet))
    }
}

/// The six letters of a friend's table.
struct TableCodePanel: View {
    let join: (String) -> Void
    let close: () -> Void
    @State private var code = ""
    @FocusState private var typing: Bool

    var body: some View {
        ZStack {
            ArenaMenuStyle.haze(0.82).ignoresSafeArea().onTapGesture(perform: close).accessibilityHidden(true)
            VStack(spacing: 22) {
                Text(String(localized: "Table code")).font(ArenaMenuStyle.title(27)).foregroundStyle(ArenaMenuStyle.text)
                TextField("", text: $code, prompt: Text("ABC234").foregroundStyle(ArenaMenuStyle.text.opacity(0.22)))
                    .font(ArenaMenuStyle.title(42, .black)).tracking(6).multilineTextAlignment(.center).foregroundStyle(ArenaMenuStyle.gold)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled().focused($typing).submitLabel(.join)
                    .onSubmit { if code.count == 6 { join(code) } }
                    .onChange(of: code) { _, value in
                        let clean = String(value.uppercased().filter { "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".contains($0) }.prefix(6))
                        if clean != value { code = clean }
                    }
                    .overlay(alignment: .bottom) { Capsule().fill(ArenaMenuStyle.emberWord).frame(height: 2).offset(y: 6) }
                    .frame(maxWidth: 300)
                    .accessibilityLabel(String(localized: "Table code")).accessibilityIdentifier("ondevice.relay.code")
                HStack(spacing: 12) {
                    Button(String(localized: "Cancel"), action: close).buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 17, fullWidth: true))
                    Button(String(localized: "Join")) { join(code) }.buttonStyle(ArenaButtonStyle(kind: .primary, fontSize: 17, fullWidth: true))
                        .disabled(code.count != 6).accessibilityIdentifier("ondevice.relay.join")
                }
                .frame(maxWidth: 340)
            }
            .padding(24)
        }
        .onAppear { typing = true }
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityAction(.escape, close)
    }
}
