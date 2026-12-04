import SwiftUI

/// The Play panel's ways to play from Find Match (Draft only on an engine with the draft deck format).
enum ArenaPlayMode: String, CaseIterable, Identifiable {
    case quick, ranked, custom, draft
    var id: String { rawValue }

    var title: String {
        switch self {
        case .quick: return String(localized: "Quick")
        case .ranked: return String(localized: "Ranked")
        case .custom: return String(localized: "Custom")
        case .draft: return String(localized: "Draft")
        }
    }

    static let storageKey = "magicmobile.play.mode"
}

/// The tabs along the top of the Play panel.
enum ArenaPlayTab: String, CaseIterable, Identifiable {
    case find, friends, tables, recent
    var id: String { rawValue }

    var title: String {
        switch self {
        case .find: return String(localized: "Find Match")
        case .friends: return String(localized: "Friends")
        case .tables: return String(localized: "Tables")
        case .recent: return String(localized: "Recent")
        }
    }

    var symbol: String {
        switch self {
        case .find: return "shield.lefthalf.filled"
        case .friends: return "person.2.fill"
        case .tables: return "globe"
        case .recent: return "clock.arrow.circlepath"
        }
    }
}

/// A shelf of deck boxes in the picker.
struct ArenaDeckSection: Identifiable {
    let id: String
    let title: String
    let decks: [ArenaDeckBoxModel]
    /// The shelf starts with a "New deck" box.
    var offersNewDeck = false
}

/// A game from the profile's history, offered again from Recently Played.
struct ArenaRecentGame: Identifiable {
    let id: String
    let mode: PlayMode
    let deckID: String
    let deckName: String
    let commander: String?
    let colors: [String]
    let detail: String
    let won: Bool?

    var modeTitle: String {
        switch mode {
        case .quick: return String(localized: "Quick Match")
        case .ranked: return String(localized: "Ranked")
        case .casual: return String(localized: "Custom Table")
        }
    }
}

/// Everything the Play panel shows and does. The root view owns the state; the panel only draws it.
struct ArenaPlayPanelModel {
    var sections: [ArenaDeckSection]
    var selectedDeckID: Binding<String>
    var deckName: String?
    var deckBracket: CommanderBracket?
    var mode: Binding<ArenaPlayMode>
    var tab: Binding<ArenaPlayTab>
    // Quick Match
    var quickBracket: Binding<Int>
    var quickDeckID: Binding<String>
    var quickSkill: Binding<Int>
    /// "easy", "medium" or "hard" (the AI's deck by Power, its skill set with it), or "advanced" (the controls below).
    var quickLevel: Binding<String>
    var startingPlayer: Binding<String>
    /// The tables the season pass gave (SeasonPass.ownedTables): Quick Match and Ranked offer only these.
    var ownedTables: [String] = []
    // Ranked
    var rank: RankState
    var canSearchPeople: Bool
    var search: RankedMatchmaker.Phase?
    // A friend's challenge on its way
    var waitingFor: String?
    // Custom
    var playerMode: Binding<String>
    var mayStart: Bool
    var status: String?
    var recent: [ArenaRecentGame]
    let close: () -> Void
    let newDeck: () -> Void
    let explainBracket: () -> Void
    let startQuick: () -> Void
    let findRanked: () -> Void
    let cancelSearch: () -> Void
    let playAINow: () -> Void
    let cancelChallenge: () -> Void
    let openCustom: () -> Void
    /// Commander Draft needs an engine with the "draft" deck format; until then its gem is hidden.
    var draftReady = false
    /// A draft in progress (CommanderDraft.loadSaved): the plaque reads Continue.
    var draftSaved = false
    let openDraft: () -> Void
    let rankedHall: () -> Void
    let leaderboard: () -> Void
    let challengeFriend: () -> Void
    let hostOnline: () -> Void
    let joinOnline: () -> Void
    let gameCenter: () -> Void
    let chooseRecent: (ArenaRecentGame) -> Void
    /// The table browser: who is online and the public tables (nil until the server answers).
    var lobby: TableLobby? = nil
    var refreshLobby: () async -> Void = {}
    var joinPublic: (PublicTable) -> Void = { _ in }
    /// Opens a table this phone hosts with the chosen deck; a listed one shows in the table browser.
    var hostTable: (TableHostChoice) -> Void = { _ in }

    /// The opponents' bracket Quick Match resolves to (0 is "match my deck").
    var quickResolvedBracket: Int {
        quickBracket.wrappedValue == 0 ? min(4, deckBracket?.rawValue ?? 2) : quickBracket.wrappedValue
    }

    /// Ranked allows the deck at this tier.
    var rankedEligible: Bool { (deckBracket?.rawValue ?? 99) <= rank.deckLimitTier.maxDeckBracket }

    var busy: Bool { search != nil || waitingFor != nil }

    /// The chosen deck's box.
    var selectedDeck: ArenaDeckBoxModel? {
        sections.lazy.flatMap(\.decks).first { $0.id == selectedDeckID.wrappedValue }
    }
}

/// Who sits at a Custom Table (AI, an Online relay table, or Game Center) as a pill switch; the Play panel's Custom route
/// and the Custom Table share it.
struct ArenaPlayerModeSwitch: View {
    let mode: Binding<String>

    var body: some View {
        ArenaPillSwitch(label: String(localized: "Players"), options: [
            .init(value: "ai", label: String(localized: "AI"), symbol: "cpu", identifier: "custom.ai"),
            .init(value: "online", label: String(localized: "Online"), symbol: "globe", identifier: "custom.online"),
            .init(value: "gamecenter", label: String(localized: "Game Center"), symbol: "gamecontroller.fill", identifier: "custom.gameCenter"),
        ], selection: mode)
    }
}

/// The table for a game you set up yourself: Random, or one by name. Hearth keeps its own table, so this shows only on Arena.
struct ArenaTableRow: View {
    /// The tables offered (ArenaTableTheme raw values): every one for Advanced and the Custom Table, the season pass's
    /// own in Quick Match and Ranked.
    var tables: [String]? = nil
    @AppStorage(ArenaTableDraw.pickKey) private var pick = ArenaTableDraw.random
    @AppStorage(BoardMode.key) private var mode = BoardMode.defaultValue

    var body: some View {
        if BoardMode.resolved(mode) == .arena {
            let offered = ArenaTableTheme.allCases.filter { tables?.contains($0.rawValue) ?? true }
            let chosen = ArenaTableTheme(rawValue: pick).flatMap { offered.contains($0) ? $0 : nil }
            TavernMenu(arrowEdge: .top, scrollHeight: 300, scrollAnchor: AnyHashable(pick)) {
                TavernMenuItem(title: String(localized: "Random"), systemImage: chosen == nil ? "diamond.fill" : nil) {
                    pick = ArenaTableDraw.random
                }
                .id(AnyHashable(ArenaTableDraw.random))
                ForEach(offered) { table in
                    TavernMenuItem(title: table.title, systemImage: table == chosen ? "diamond.fill" : nil) { pick = table.rawValue }
                        .id(AnyHashable(table.rawValue))
                }
            } label: {
                HStack(spacing: 8) {
                    Text(String(localized: "Table")).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.text)
                        .lineLimit(1).fixedSize()
                    Spacer(minLength: 6)
                    Text(chosen?.title ?? String(localized: "Random")).font(ArenaMenuStyle.font(13, .bold)).foregroundStyle(ArenaMenuStyle.gold)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .heavy)).foregroundStyle(ArenaMenuStyle.gold.opacity(0.8))
                }
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1) }
                .contentShape(Rectangle())
            }
            .accessibilityLabel(String(localized: "Table, \(chosen?.title ?? String(localized: "Random"))"))
            .accessibilityIdentifier("table.pick")
        }
    }
}

/// Arena's Play panel (Caleb, 2026-10-22): the room darkened, your decks as boxes on the left, and on the right the
/// blade, lit along its seam, with the tabs, the ways to play, their options and the Play plaque. In portrait the
/// blade is a sheet along the bottom. A search waits inside the blade: Play turns into Cancel under a timer.
struct ArenaPlayPanel: View {
    let model: ArenaPlayPanelModel
    let compact: Bool
    /// The Tables tab shows the tables on the left; Change swaps in the decks until one is picked (web PlayPanel).
    @State private var choosingDeck = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.78)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            if compact {
                VStack(spacing: 0) {
                    left.overlay { searchScrim }
                    blade.frame(height: 392)
                }
            } else {
                HStack(spacing: 0) {
                    left.overlay { searchScrim }
                    blade.frame(width: 248)
                }
            }
        }
        .onChange(of: model.tab.wrappedValue) { choosingDeck = false }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("play.panel")
    }

    @ViewBuilder private var left: some View {
        if model.tab.wrappedValue == .tables && !choosingDeck {
            ArenaTableLobby(model: model, compact: compact)
        } else {
            ArenaDeckPicker(model: model, compact: compact, choosing: choosingDeck, picked: { choosingDeck = false })
        }
    }

    private var blade: some View {
        ArenaPlayBlade(model: model, compact: compact, choosingDeck: choosingDeck, changeDeck: { choosingDeck.toggle() })
    }

    /// A search dims the whole deck side evenly, over solid boxes (the judge, 2026-10-22: lowered opacity let the room show
    /// through the boxes, and a scrim on the shelves alone showed its edges).
    @ViewBuilder private var searchScrim: some View {
        if model.busy {
            Color.black.opacity(0.55).ignoresSafeArea().allowsHitTesting(false).transition(.opacity)
        }
    }
}

// MARK: - Deck picker

/// The left of the panel: the way to play in a few words, and every deck as a box, by shelf.
struct ArenaDeckPicker: View {
    let model: ArenaPlayPanelModel
    let compact: Bool
    /// Picking the deck for the Tables tab (its Change): "Your Deck", and a pick goes back to the tables.
    var choosing = false
    var picked: () -> Void = {}
    @State private var collapsed: Set<String> = []

    private var heading: String {
        if choosing { return String(localized: "Your Deck") }
        switch model.tab.wrappedValue {
        case .friends: return String(localized: "Play with Friends")
        case .tables: return String(localized: "Open Tables")
        case .recent: return String(localized: "Recently Played")
        case .find:
            switch model.mode.wrappedValue {
            case .quick: return String(localized: "Quick Match")
            case .ranked: return String(localized: "Ranked")
            case .custom: return String(localized: "Custom Table")
            case .draft: return String(localized: "Commander Draft")
            }
        }
    }


    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if model.tab.wrappedValue == .recent {
                ArenaRecentShelf(model: model, compact: compact)
            } else {
                deckShelves
            }
        }
        // The heading stays at the top whatever the shelf below it measures.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("play.decks")
    }

    private var deckShelves: some View {
            GeometryReader { proxy in
                let gap: CGFloat = compact ? 10 : 12
                let usable = proxy.size.width - (compact ? 32 : 48)
                let columns = max(2, Int((usable + gap) / ((compact ? 118 : 112) + gap)))
                let boxWidth = floor((usable - gap * CGFloat(columns - 1)) / CGFloat(columns))
                ScrollViewReader { reader in
                    ScrollView {
                        // The shelves themselves are not lazy, so the chosen deck's shelf can be scrolled to before it shows.
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(model.sections) { section in
                                ArenaSectionHeader(title: section.title, count: section.decks.count,
                                                   collapsed: Binding(get: { collapsed.contains(section.id) },
                                                                      set: { if $0 { collapsed.insert(section.id) } else { collapsed.remove(section.id) } }))
                                    .id("shelf-\(section.id)")
                                if !collapsed.contains(section.id) {
                                    // Rows leave room for an open box's lid to rise.
                                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(boxWidth), spacing: gap, alignment: .top), count: columns),
                                              alignment: .leading, spacing: ArenaBoxGeometry(width: boxWidth).rise + 8) {
                                        if section.offersNewDeck {
                                            Button(action: model.newDeck) { ArenaNewDeckBox(width: boxWidth) }
                                                .buttonStyle(BrandPressStyle())
                                                .accessibilityIdentifier("play.newDeck")
                                        }
                                        ForEach(section.decks) { deck in
                                            deckButton(deck, width: boxWidth)
                                        }
                                    }
                                    .padding(.top, ArenaBoxGeometry(width: boxWidth).rise + 12)
                                    .padding(.bottom, 10)
                                }
                            }
                        }
                        .padding(.horizontal, compact ? 16 : 24)
                        .padding(.bottom, 20)
                    }
                    .scrollIndicators(.hidden)
                    // The boxes fade into the blade below rather than stopping under their pips (the judge, 2026-10-22).
                    .mask(ArenaScrollFade(depth: 30))

                    .task {
                        // Once the shelves are laid out, bring the chosen deck into view, a little above the middle.
                        try? await Task.sleep(for: .milliseconds(250))
                        if let shelf = shelf(of: model.selectedDeckID.wrappedValue) { reader.scrollTo(shelf, anchor: .top) }
                    }
                    // A deck chosen elsewhere (Recently Played) comes into view; one already showing stays put.
                    .onChange(of: model.selectedDeckID.wrappedValue) { _, id in
                        withAnimation(.easeOut(duration: 0.3)) { reader.scrollTo(id) }
                    }
                }
            }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(heading).font(ArenaMenuStyle.font(compact ? 22 : 24, .bold)).foregroundStyle(ArenaMenuStyle.text)
                    .shadow(color: .black, radius: 2)
                    .accessibilityAddTraits(.isHeader)
                // The table's size only on Find Match, where the mode decides it (Quick and Ranked one opponent, Custom up to
                // four); Friends and Recently Played depend on what you pick there.
                let oneOpponent = model.mode.wrappedValue != .custom
                let showsRules = model.tab.wrappedValue == .find
                let rules = ArenaCaps(text: oneOpponent ? String(localized: "100 cards · 1v1") : String(localized: "100 cards · up to 4 players"), size: 9.5)
                // Upright the line keeps its place on every tab, so the shelves start at the same height.
                if compact { rules.opacity(showsRules ? 1 : 0).accessibilityHidden(!showsRules) }
                HStack(spacing: 8) {
                    if !compact && showsRules { rules }
                    if let bracket = model.deckBracket {
                        Button(action: model.explainBracket) {
                            HStack(spacing: 4) {
                                Text(bracket.title).font(ArenaMenuStyle.font(10.5, .bold)).foregroundStyle(ArenaMenuStyle.text)
                                Image(systemName: "info.circle").font(.system(size: 10, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold)
                            }
                            .padding(.horizontal, 8).frame(height: 20)
                            .background(Capsule().fill(Color.white.opacity(0.06)))
                            .overlay(Capsule().strokeBorder(ArenaGlass.hairline, lineWidth: 1))
                            .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(BrandPressStyle())
                        .accessibilityLabel(String(localized: "\(bracket.title). Bracket details"))
                        .accessibilityIdentifier("play.deck.bracket")
                    }
                }
            }
            Spacer(minLength: 8)
            ArenaCloseButton(identifier: "lobby.back", action: model.close)
                .disabled(model.busy)
        }
        .padding(.leading, compact ? 16 : 24)
        .padding(.trailing, compact ? 8 : 12)
        .padding(.top, compact ? 10 : 12)
        .padding(.bottom, 4)
    }

    /// The shelf a deck sits on, as its heading's scroll id.
    private func shelf(of deckID: String) -> String? {
        model.sections.first { $0.decks.contains { $0.id == deckID } }.map { "shelf-\($0.id)" }
    }

    private func deckButton(_ deck: ArenaDeckBoxModel, width: CGFloat) -> some View {
        let selected = deck.id == model.selectedDeckID.wrappedValue
        return Button {
            GameAudio.shared.play(.uiTap)
            model.selectedDeckID.wrappedValue = deck.id
            if choosing { picked() }
        } label: {
            ArenaDeckBox(deck: deck, selected: selected, width: width)
        }
        .buttonStyle(BrandPressStyle())
        .disabled(model.busy)
        .id(deck.id)
        .accessibilityIdentifier("play.deck.\(deck.id)")
    }
}

// MARK: - Recently played

/// Recently Played's left side, as Arena's: a tall tile for each recent table (its deck's art and box, the way you
/// played, whom you met), or an empty tile that points to Find Match.
struct ArenaRecentShelf: View {
    let model: ArenaPlayPanelModel
    let compact: Bool

    @ViewBuilder var body: some View {
        if model.recent.isEmpty {
            // Not in a scroll view: a sideways one cut the second line (the judge, 2026-10-22).
            empty
        } else {
            shelf
        }
    }

    private var shelf: some View {
        ScrollView(compact ? .horizontal : .vertical) {
            let layout = compact ? AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                                 : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            Group {
                if model.recent.isEmpty {
                    empty
                } else if compact {
                    layout { ForEach(model.recent) { tile($0) } }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 12, alignment: .top)],
                              alignment: .leading, spacing: 14) {
                        ForEach(model.recent) { tile($0) }
                    }
                }
            }
            .padding(.horizontal, compact ? 16 : 24)
            .padding(.vertical, 10)
        }
        .scrollIndicators(.hidden)
    }

    private func isChosen(_ game: ArenaRecentGame) -> Bool {
        guard game.deckID == model.selectedDeckID.wrappedValue else { return false }
        switch game.mode {
        case .quick: return model.mode.wrappedValue == .quick
        case .ranked: return model.mode.wrappedValue == .ranked
        case .casual: return model.mode.wrappedValue == .custom
        }
    }

    private func tile(_ game: ArenaRecentGame) -> some View {
        let chosen = isChosen(game)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button {
            GameAudio.shared.play(.uiTap)
            model.chooseRecent(game)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                ArenaArt(name: game.commander ?? "", colors: game.colors)
                    .frame(height: 120)
                    .overlay(alignment: .bottomLeading) {
                        ArenaPips(colors: game.colors, size: 14).padding(8)
                    }
                    .clipShape(shape)
                ArenaCaps(text: game.modeTitle, size: 9)
                Text(game.deckName).font(ArenaMenuStyle.font(14, .bold)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
                HStack(spacing: 6) {
                    Text(game.detail).font(ArenaMenuStyle.font(11, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1)
                    Spacer(minLength: 0)
                    if let won = game.won {
                        Text(won ? String(localized: "Won") : String(localized: "Lost"))
                            .font(ArenaMenuStyle.font(11, .bold))
                            .foregroundStyle(won ? ArenaMenuStyle.win : ArenaMenuStyle.loss)
                    }
                }
            }
            .padding(8)
            .frame(width: compact ? 168 : nil)
            .background(shape.fill(Color.black.opacity(0.45)))
            .overlay(shape.strokeBorder(chosen ? AnyShapeStyle(Color(red: 1, green: 0.88, blue: 0.56)) : AnyShapeStyle(ArenaGlass.hairline),
                                        lineWidth: chosen ? 1.6 : 0.8).opacity(chosen ? 1 : 0.6))
            .shadow(color: chosen ? Color(red: 1, green: 0.78, blue: 0.36).opacity(0.5) : .clear, radius: 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
        .accessibilityIdentifier("recent.\(game.id)")
    }

    /// No games yet: one quiet line in the middle (the judge, 2026-10-22: no dashed tile, no second Find Match; the
    /// blade's plaque leads there).
    private var empty: some View {
        VStack(spacing: 10) {
            ArenaEmblem(symbol: "clock.arrow.circlepath", size: 30)
            Text(String(localized: "No tables yet"))
                .font(ArenaMenuStyle.font(17, .bold)).foregroundStyle(ArenaMenuStyle.text)
        }
        .frame(maxWidth: 300)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, compact ? 0 : 40)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recent.empty")
    }
}

// MARK: - Blade

/// The right of the panel (the bottom in portrait): tabs, the ways to play, options, and the Play plaque.
struct ArenaPlayBlade: View {
    let model: ArenaPlayPanelModel
    let compact: Bool
    /// The Tables tab's deck banner: Change shows the decks on the left (Done while they show).
    var choosingDeck = false
    var changeDeck: () -> Void = {}
    @State private var friendWay: ArenaFriendWay = .challenge
    /// The table hosted from the Tables tab.
    @State private var host = TableHostChoice()

    var body: some View {
        VStack(spacing: 0) {
            tabs
            if model.tab.wrappedValue == .find { modes }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { options }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 18)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("lobby.scroll")
            footer
        }
        .background { bladeBackground }
        .overlay(alignment: compact ? .top : .leading) { ArenaSeam(vertical: !compact) }
        // The table browser refreshes every 15 s while its tab is open (the heartbeat keeps it otherwise).
        .task(id: model.tab.wrappedValue) {
            guard model.tab.wrappedValue == .tables else { return }
            while !Task.isCancelled {
                await model.refreshLobby()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    private var bladeBackground: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: compact ? 18 : 0, topTrailingRadius: compact ? 18 : 0, style: .continuous)
        return shape
            .fill(LinearGradient(colors: [Color(red: 0.085, green: 0.085, blue: 0.11).opacity(0.98), Color(red: 0.035, green: 0.035, blue: 0.047).opacity(0.99)],
                                 startPoint: .top, endPoint: .bottom))
            .ignoresSafeArea(edges: compact ? .bottom : [.bottom, .trailing])
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(ArenaPlayTab.allCases) { tab in
                let on = model.tab.wrappedValue == tab
                Button {
                    GameAudio.shared.play(.uiTap)
                    model.tab.wrappedValue = tab
                } label: {
                    VStack(spacing: 4) {
                        ArenaEmblem(symbol: tab.symbol, size: 18, lit: on)
                        Text(tab.title).font(ArenaMenuStyle.font(10, .semibold))
                            .foregroundStyle(on ? Color.white : ArenaMenuStyle.dim)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: compact ? 50 : 56)
                    .background(on ? Color.white.opacity(0.05) : .clear)
                    .overlay(alignment: .bottom) { ArenaTabBar(on: on).padding(.horizontal, 8) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .disabled(model.busy)
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityIdentifier("play.tab.\(tab.rawValue)")
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.35) }
        .padding(.top, compact ? 4 : 0)
    }

    private var modes: some View {
        HStack(spacing: 6) {
            ForEach(ArenaPlayMode.allCases.filter { $0 != .draft || model.draftReady }) { mode in
                let on = model.mode.wrappedValue == mode
                Button {
                    GameAudio.shared.play(.uiTap)
                    model.mode.wrappedValue = mode
                } label: {
                    VStack(spacing: 4) {
                        ArenaModeGem(mode: mode, rank: model.rank.shownPosition, lit: on, size: compact ? 34 : 40)
                        Text(mode.title).font(ArenaMenuStyle.font(11, .semibold))
                            .foregroundStyle(on ? Color.white : ArenaMenuStyle.dim)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.07))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ArenaGlass.hairline, lineWidth: 0.8).opacity(0.6))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .disabled(model.busy)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityIdentifier("play.\(mode.rawValue)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .opacity(model.busy ? 0.4 : 1)
    }

    // MARK: Options

    @ViewBuilder private var options: some View {
        switch model.tab.wrappedValue {
        case .find:
            switch model.mode.wrappedValue {
            case .quick: quickOptions
            case .ranked: rankedOptions
            case .custom: customOptions
            case .draft: EmptyView()
            }
        case .friends: friendsOptions
        case .tables: hostOptions
        case .recent: recentOptions
        }
    }

    /// Hosting from the Tables tab (web HostOptions): how many players, Public or code only, and the house rules.
    @ViewBuilder private var hostOptions: some View {
        ArenaBladeHead(text: String(localized: "Host a table"))
        ArenaPillSwitch(label: String(localized: "Players"),
                        options: [2, 3, 4].map { .init(value: $0, label: "\($0)", identifier: "tables.host.seats.\($0)") },
                        selection: $host.seats)
        ArenaPillSwitch(label: String(localized: "Who can join"), options: [
            .init(value: true, label: String(localized: "Public"), identifier: "tables.host.public"),
            .init(value: false, label: String(localized: "Code only"), identifier: "tables.host.code"),
        ], selection: $host.listed)
        ArenaBladeHead(text: String(localized: "House rules"))
        FlowChips(spacing: 6) {
            ForEach(PackDraft.HouseRule.allCases) { rule in
                let on = host.rules.contains(rule)
                ArenaRuleChip(rule: rule, on: on, toggle: {
                    if on { host.rules.removeAll { $0 == rule } } else { host.rules.append(rule) }
                }, identifier: "tables.rule.\(rule.rawValue)")
            }
        }
        .padding(.top, 2).padding(.bottom, 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tables.host.rules")
    }

    private static let quickLevels: [(value: String, name: String)] = [
        ("easy", String(localized: "Easy")), ("medium", String(localized: "Medium")), ("hard", String(localized: "Hard")),
        ("advanced", String(localized: "Advanced")),
    ]

    /// Quick Match (docs/DECK_POWER.md): Easy, Medium or Hard, then who goes first. Advanced adds the opponent's bracket
    /// as five gems, the opponent's deck on one line and the AI's skill.
    @ViewBuilder private var quickOptions: some View {
        let advanced = model.quickLevel.wrappedValue == "advanced"
        ArenaBladeHead(text: String(localized: "Opponent"))
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
            ForEach(Self.quickLevels, id: \.value) { item in levelTile(item.name, value: item.value) }
        }
        if advanced {
            let brackets = CommanderBracket.allCases.filter { $0 != .cedh }
            let chosen = brackets.first { $0.rawValue == model.quickBracket.wrappedValue }
            let matched = model.deckBracket.map { String(localized: "Match my deck · B\(min(4, $0.rawValue))") } ?? String(localized: "Match my deck")
            ArenaBladeHead(text: chosen.map { String(localized: "Bracket · \($0.name)") } ?? String(localized: "Bracket · Match my deck"))
            HStack(spacing: 4) {
                bracketGem(String(localized: "Match"), value: 0, label: matched)
                ForEach(brackets, id: \.rawValue) { bracket in
                    bracketGem("\(bracket.rawValue)", value: bracket.rawValue, label: bracket.name)
                }
            }
            opponentDeckRow
            ArenaTableRow()
            ArenaStepper(title: String(localized: "AI skill"), value: model.quickSkill, range: 1...10, identifier: "quick.skill", compact: true)
                .accessibilityHint(String(localized: "3 is a fair fight. Higher skill thinks longer."))
        } else if !model.ownedTables.isEmpty {
            ArenaTableRow(tables: model.ownedTables)
        }
        ArenaBladeHead(text: String(localized: "Who goes first"))
        whoGoesFirst
    }

    /// Easy, Medium, Hard or Advanced as a tile with how hard it is in lit diamonds (Advanced, set by hand, shows
    /// sliders); gold when chosen (web play blade, 2026-12-02).
    private func levelTile(_ name: String, value: String) -> some View {
        let on = model.quickLevel.wrappedValue == value
        let ink = Color(red: 0.11, green: 0.06, blue: 0.03)
        let pips = ["easy": 1, "medium": 2, "hard": 3][value]
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button {
            GameAudio.shared.play(.uiTap)
            model.quickLevel.wrappedValue = value
        } label: {
            HStack(spacing: 6) {
                Text(name).font(ArenaMenuStyle.font(13, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                if let pips {
                    HStack(spacing: 4) {
                        ForEach(1...3, id: \.self) { index in
                            let lit = index <= pips
                            RoundedRectangle(cornerRadius: 1)
                                .fill(lit ? AnyShapeStyle(on ? AnyShapeStyle(ink) : AnyShapeStyle(ArenaMenuStyle.goldFill)) : AnyShapeStyle(Color.clear))
                                .overlay(RoundedRectangle(cornerRadius: 1).strokeBorder(on ? ink.opacity(0.45) : ArenaMenuStyle.gold.opacity(0.45),
                                                                                       lineWidth: lit ? 0 : 1))
                                .frame(width: 7, height: 7).rotationEffect(.degrees(45))
                        }
                    }
                } else {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 13, weight: .semibold)).opacity(0.8)
                }
            }
            .foregroundStyle(on ? ink : ArenaMenuStyle.dim)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(shape.fill(on ? AnyShapeStyle(ArenaMenuStyle.goldFill) : AnyShapeStyle(Color.black.opacity(0.38))))
            .overlay(shape.strokeBorder(on ? AnyShapeStyle(Color(red: 1, green: 0.95, blue: 0.78)) : AnyShapeStyle(ArenaMenuStyle.gold.opacity(0.2)),
                                        lineWidth: on ? 1.4 : 0.9))
            .shadow(color: on ? ArenaMenuStyle.gold.opacity(0.35) : .clear, radius: 6)
            .contentShape(shape)
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("quick.level.\(value)")
    }

    /// The opponent's deck as one of the blade's rows (the judge, 2026-10-22: no form dropdown): a tap lists the
    /// decks at that bracket in the glass pop-over, the chosen one with a gold diamond.
    private var opponentDeckRow: some View {
        let pool = AIDeckPool.pool(for: model.quickResolvedBracket)
        let chosen = pool.first { $0.id == model.quickDeckID.wrappedValue }
        return TavernMenu(arrowEdge: .top, scrollHeight: 300, scrollAnchor: AnyHashable(model.quickDeckID.wrappedValue)) {
            TavernMenuItem(title: String(localized: "Surprise me"), systemImage: chosen == nil ? "diamond.fill" : nil) {
                model.quickDeckID.wrappedValue = ""
            }
            .id(AnyHashable(""))
            ArenaCaps(text: String(localized: "Bracket \(model.quickResolvedBracket) decks"), size: 9.5).padding(.top, 4)
            ForEach(pool, id: \.id) { deck in
                TavernMenuItem(title: "\(deck.name) · \(deck.commander)", systemImage: deck.id == chosen?.id ? "diamond.fill" : nil) {
                    model.quickDeckID.wrappedValue = deck.id
                }
                .id(AnyHashable(deck.id))
            }
        } label: {
            HStack(spacing: 8) {
                Text(String(localized: "Opponent")).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(1).fixedSize()
                Spacer(minLength: 6)
                Text(chosen?.name ?? String(localized: "Surprise me")).font(ArenaMenuStyle.font(13, .bold)).foregroundStyle(ArenaMenuStyle.gold)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .heavy)).foregroundStyle(ArenaMenuStyle.gold.opacity(0.8))
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "Opponent deck, \(chosen?.name ?? String(localized: "Surprise me"))"))
        .accessibilityIdentifier("quick.deck")
    }

    /// Who goes first as a two-way segment: Choose at the table, or everyone rolls a D20.
    private var whoGoesFirst: some View {
        let roll = model.startingPlayer.wrappedValue == "roll"
        let ink = Color(red: 0.11, green: 0.06, blue: 0.03)
        return HStack(spacing: 3) {
            ForEach([("choose", String(localized: "Choose")), ("roll", String(localized: "Roll D20"))], id: \.0) { value, name in
                let on = (value == "roll") == roll
                Button {
                    GameAudio.shared.play(.uiTap)
                    model.startingPlayer.wrappedValue = value
                } label: {
                    HStack(spacing: 6) {
                        if value == "roll" { Image(systemName: "dice.fill").font(.system(size: 12, weight: .bold)) }
                        Text(name).font(ArenaMenuStyle.font(12.5, .bold)).lineLimit(1)
                    }
                    .foregroundStyle(on ? ink : ArenaMenuStyle.dim)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(on ? AnyShapeStyle(ArenaMenuStyle.goldFill) : AnyShapeStyle(Color.clear)))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color(red: 1, green: 0.95, blue: 0.78), lineWidth: on ? 1.2 : 0))
                    .contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityIdentifier("quick.startingPlayer.\(value)")
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.38)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ArenaMenuStyle.gold.opacity(0.2), lineWidth: 0.9))
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Who goes first"))
        .accessibilityIdentifier("quick.startingPlayer")
    }

    /// One of the opponent's brackets as a round gem, gold when chosen.
    private func bracketGem(_ text: String, value: Int, label: String) -> some View {
        let on = model.quickBracket.wrappedValue == value
        return Button {
            GameAudio.shared.play(.uiTap)
            model.quickBracket.wrappedValue = value
        } label: {
            Text(text)
                .font(ArenaMenuStyle.font(value == 0 ? 9.5 : 14, .bold))
                .foregroundStyle(on ? Color(red: 0.11, green: 0.06, blue: 0.03) : ArenaMenuStyle.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 36, height: 36)
                .background(Circle().fill(on ? AnyShapeStyle(ArenaMenuStyle.goldFill) : AnyShapeStyle(Color.black.opacity(0.45))))
                .overlay(Circle().strokeBorder(on ? AnyShapeStyle(ArenaMenuStyle.metal) : AnyShapeStyle(ArenaGlass.hairline),
                                               lineWidth: on ? 1.4 : 0.9))
                .shadow(color: on ? ArenaMenuStyle.gold.opacity(0.5) : .clear, radius: 5)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("quick.bracket.\(value)")
    }

    /// Ranked: your standing, the one format, and the ways to the season and the leaderboard side by side.
    @ViewBuilder private var rankedOptions: some View {
        let rank = model.rank
        ArenaBladeHead(text: String(localized: "Ranked Commander · 1v1"))
        HStack(spacing: 12) {
            // Searching, the footer grows: the standing shrinks to its badge and title.
            RankBadge(position: rank.shownPosition, size: model.search == nil ? 42 : 30, showsPips: model.search == nil, unplaced: rank.isPlacing)
            VStack(alignment: .leading, spacing: 2) {
                Text(rank.shownTitle).font(ArenaMenuStyle.font(16, .bold)).foregroundStyle(ArenaMenuStyle.text)
                Text(String(localized: "\(rank.wins) wins · \(rank.losses) losses"))
                    .font(ArenaMenuStyle.font(11, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
            }
        }
        .padding(.top, 4).padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ranked.standing")
        if model.search == nil {
            if !model.rankedEligible, let bracket = model.deckBracket {
                Label(String(localized: "\(bracket.title) is above \(rank.deckLimitTier.name)'s limit (Bracket \(rank.deckLimitTier.maxDeckBracket)). Choose another deck."),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(ArenaMenuStyle.font(11.5, .semibold))
                    .foregroundStyle(Color(red: 1, green: 0.72, blue: 0.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 4)
                    .accessibilityIdentifier("ranked.ineligible")
            }
            if !model.ownedTables.isEmpty { ArenaTableRow(tables: model.ownedTables) }
            // Only the offline case is said: the normal search needs no explaining.
            if !model.canSearchPeople {
                Text(String(localized: "Profiles are offline: an AI takes the seat, and counts the same."))
                    .font(ArenaMenuStyle.font(11, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 6)
            }
            HStack(spacing: 8) {
                Button(String(localized: "Season"), action: model.rankedHall)
                    .buttonStyle(ArenaPillButtonStyle())
                    .accessibilityIdentifier("ranked.hall")
                Button(String(localized: "Leaderboard"), action: model.leaderboard)
                    .buttonStyle(ArenaPillButtonStyle())
                    .accessibilityIdentifier("ranked.leaderboard")
            }
        }
    }

    /// The three ways to fill the table, each one line (AGENTS.md: no secondary labels).
    @ViewBuilder private var customOptions: some View {
        ArenaBladeHead(text: String(localized: "Players"))
        ArenaPlayerModeSwitch(mode: model.playerMode)
    }

    @ViewBuilder private var friendsOptions: some View {
        ArenaBladeHead(text: String(localized: "With friends"))
        ForEach(ArenaFriendWay.allCases) { way in
            ArenaOptionRow(title: way.title, selected: friendWay == way, identifier: "friends.\(way.rawValue)") {
                friendWay = way
            }
        }
    }

    /// The chosen table's deck as an open box (the deck you'd play next while there are none yet), the way it was played
    /// and the deck's bracket.
    private var recentOptions: some View {
        VStack(spacing: 8) {
            if let deck = model.selectedDeck {
                ArenaDeckBox(deck: deck, selected: true, width: 120)
                    .padding(.top, ArenaBoxGeometry(width: 120).rise * 1.5 + 12)
            }
            // With no tables yet the box speaks for itself; after a game it names the way you played.
            if !model.recent.isEmpty {
                ArenaCaps(text: model.mode.wrappedValue == .ranked ? String(localized: "Ranked") : model.mode.wrappedValue == .custom
                          ? String(localized: "Custom Table") : String(localized: "Quick Match"), size: 10)
            }
            if let bracket = model.deckBracket {
                Text(bracket.title).font(ArenaMenuStyle.font(12, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 8) {
            if let phase = model.search {
                ArenaSearchStatus(phase: phase, playAINow: model.playAINow)
            } else if let friend = model.waitingFor {
                VStack(spacing: 2) {
                    Text(String(localized: "Waiting for \(friend)…")).font(ArenaMenuStyle.font(14, .bold)).foregroundStyle(ArenaMenuStyle.text)
                    Text(String(localized: "Your challenge is on its way.")).font(ArenaMenuStyle.font(11, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("challenge.waiting")
            } else {
                if model.tab.wrappedValue == .find, let deck = model.selectedDeck { deckBanner(deck) }
                if model.tab.wrappedValue == .tables, let deck = model.selectedDeck {
                    deckBanner(deck).overlay(alignment: .topTrailing) { changePill.padding(8) }
                }
                if let status = model.status {
                    Text(status).font(ArenaMenuStyle.font(11, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                        .lineLimit(2).multilineTextAlignment(.center)
                }
            }
            plaque
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, compact ? 6 : 14)
        .background(alignment: .top) { Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.3) }
    }

    /// The deck you'll play, as an art banner over the Play plaque (Arena keeps your deck beside the button).
    private func deckBanner(_ deck: ArenaDeckBoxModel) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ZStack(alignment: .bottom) {
            ArenaArt(name: deck.commander ?? "", colors: deck.colors, focus: 0.3)
            LinearGradient(colors: [Color(red: 0.03, green: 0.024, blue: 0.02).opacity(0.88), Color(red: 0.03, green: 0.024, blue: 0.02).opacity(0.35),
                                    Color(red: 0.03, green: 0.024, blue: 0.02).opacity(0.15)], startPoint: .leading, endPoint: .trailing)
            HStack(spacing: 8) {
                Text(deck.name).font(.system(size: 15, weight: .bold, design: .serif)).foregroundStyle(.white)
                    .shadow(color: .black, radius: 2, y: 1).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 6)
                ArenaPips(colors: deck.colors, size: 12)
            }
            .padding(.horizontal, 12).padding(.bottom, 10)
        }
        .frame(height: compact ? 52 : 64)
        .clipShape(shape)
        .overlay(shape.strokeBorder(ArenaMenuStyle.gold.opacity(0.4), lineWidth: 0.9))
        .shadow(color: .black.opacity(0.45), radius: 8, y: 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Your deck, \(deck.name)"))
        .accessibilityIdentifier("play.blade.deck")
    }

    /// The deck banner's Change on the Tables tab; Done while the decks show.
    private var changePill: some View {
        Button {
            GameAudio.shared.play(.uiTap)
            changeDeck()
        } label: {
            Text(choosingDeck ? String(localized: "Done") : String(localized: "Change"))
                .font(ArenaMenuStyle.font(11, .bold))
                .foregroundStyle(choosingDeck ? Color(hex: 0x1C0F08) : Color(hex: 0xFFE2AA))
                .padding(.horizontal, 10).frame(height: 24)
                .background(Capsule().fill(choosingDeck ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFE08F), Color(hex: 0xCC8F38)],
                                                                                         startPoint: .top, endPoint: .bottom))
                                                         : AnyShapeStyle(Color.black.opacity(0.62))))
                .overlay(Capsule().strokeBorder(Color(hex: 0xE8BE70).opacity(choosingDeck ? 0 : 0.55), lineWidth: 0.8))
                // A larger touch than the pill shows.
                .contentShape(Rectangle().inset(by: -10))
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityAddTraits(choosingDeck ? [.isSelected] : [])
        .accessibilityIdentifier("tables.deck.change")
    }

    @ViewBuilder private var plaque: some View {
        if model.search != nil {
            Button(String(localized: "Cancel"), action: model.cancelSearch)
                .buttonStyle(ArenaPlayButtonStyle(cancel: true, fontSize: 19))
                .frame(height: 46)
                .disabled({ if case .matched = model.search { return true }; return false }())
                .accessibilityIdentifier("ranked.search.cancel")
        } else if model.waitingFor != nil {
            Button(String(localized: "Withdraw"), action: model.cancelChallenge)
                .buttonStyle(ArenaPlayButtonStyle(cancel: true, fontSize: 19))
                .frame(height: 46)
                .accessibilityIdentifier("challenge.cancel")
        } else {
            let (title, identifier, enabled, action) = primary
            Button(title, action: action)
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 20))
                .frame(height: 46)
                .disabled(!enabled)
                .accessibilityIdentifier(identifier)
        }
    }

    private var primary: (String, String, Bool, () -> Void) {
        switch model.tab.wrappedValue {
        case .tables:
            return (String(localized: "Host Table"), "tables.host", model.mayStart, { [host] in model.hostTable(host) })
        case .friends:
            switch friendWay {
            case .challenge: return (String(localized: "Challenge"), "play.friends", true, model.challengeFriend)
            case .host: return (String(localized: "Host Table"), "play.friends", true, model.hostOnline)
            case .join: return (String(localized: "Join Table"), "play.friends", true, model.joinOnline)
            case .gamecenter: return (String(localized: "Game Center"), "play.friends", true, model.gameCenter)
            }
        case .recent where model.recent.isEmpty:
            return (String(localized: "Find Match"), "play.recent", true, { model.tab.wrappedValue = .find })
        case .recent, .find:
            switch model.mode.wrappedValue {
            case .quick: return (String(localized: "Play"), "quick.start", model.mayStart, model.startQuick)
            case .ranked: return (String(localized: "Find Match"), "ranked.find", model.mayStart && model.rankedEligible, model.findRanked)
            case .custom: return (String(localized: "Set Up Table"), "play.start", true, model.openCustom)
            case .draft: return (model.draftSaved ? String(localized: "Continue Draft") : String(localized: "Draft"), "draft.open", true, model.openDraft)
            }
        }
    }
}

/// A way to play as a cut gem: an ember flame for Quick, your rank's emblem for Ranked, a table for Custom, a stack of
/// packs for Draft.
struct ArenaModeGem: View {
    let mode: ArenaPlayMode
    let rank: RankPosition
    let lit: Bool
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.24, green: 0.16, blue: 0.10), Color(red: 0.07, green: 0.05, blue: 0.04)],
                                     center: .init(x: 0.4, y: 0.3), startRadius: 0, endRadius: 22))
            Circle().strokeBorder(lit ? AnyShapeStyle(ArenaMenuStyle.metal) : AnyShapeStyle(ArenaGlass.hairline), lineWidth: lit ? 1.6 : 1)
            switch mode {
            case .quick:
                Image(systemName: "bolt.fill").font(.system(size: 17, weight: .black))
                    .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.56), ArenaMenuStyle.ember], startPoint: .top, endPoint: .bottom))
            case .ranked:
                RankEmblem(tier: rank.tier, size: size * 0.8)
            case .custom:
                Image(systemName: "person.3.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(ArenaMenuStyle.metal)
            case .draft:
                Image(systemName: "rectangle.stack.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(ArenaMenuStyle.metal)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: lit ? ArenaMenuStyle.ember.opacity(0.55) : .clear, radius: 8)
        .accessibilityHidden(true)
    }
}

/// The blade's lit edge: an ember seam that flickers like a flame.
struct ArenaSeam: View {
    let vertical: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.brandAmbientMotion) private var ambient

    var body: some View {
        if reduceMotion || !ambient {
            seam(0)
        } else {
            AmbientLoop(period: 1.8) { phase in seam(0.5 - 0.5 * cos(2 * .pi * phase)) }
        }
    }

    private func seam(_ flicker: Double) -> some View {
        let line = LinearGradient(colors: [ArenaMenuStyle.seam.opacity(0.55), Color(red: 1, green: 0.84, blue: 0.5), ArenaMenuStyle.seam,
                                           Color(red: 1, green: 0.7, blue: 0.3), ArenaMenuStyle.seam.opacity(0.6)],
                                  startPoint: vertical ? .top : .leading, endPoint: vertical ? .bottom : .trailing)
        // A burning edge: a bright core, an ember glow around it, a wider haze.
        return Rectangle()
            .fill(line)
            .frame(width: vertical ? 3.5 : nil, height: vertical ? nil : 3.5)
            .shadow(color: ArenaMenuStyle.seam.opacity(0.7 + 0.3 * flicker), radius: 7 + 2 * flicker)
            .shadow(color: Color(red: 1, green: 0.35, blue: 0.1).opacity(0.55), radius: 20)
            .ignoresSafeArea(edges: vertical ? .bottom : [])
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A ranked search in the blade: how long it has run, and the AI on offer.
struct ArenaSearchStatus: View {
    let phase: RankedMatchmaker.Phase
    let playAINow: () -> Void

    var body: some View {
        switch phase {
        case .matched(let ticket):
            VStack(spacing: 2) {
                Text(String(localized: "Challenger found")).font(ArenaMenuStyle.font(14, .bold)).foregroundStyle(ArenaMenuStyle.text)
                Text(ticket.opponent ?? String(localized: "Another player")).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                Text(String(localized: "Setting the table…")).font(ArenaMenuStyle.font(11, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("ranked.search")
        default:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let since: Date = { if case .searching(let start) = phase { return start }; return context.date }()
                let elapsed = max(0, Int(context.date.timeIntervalSince(since)))
                let left = max(0, Int(RankedMatchmaker.searchSeconds) - elapsed)
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Text(String(localized: "Searching…")).font(ArenaMenuStyle.font(14, .bold)).foregroundStyle(ArenaMenuStyle.text)
                        Text(String(format: "%d:%02d", elapsed / 60, elapsed % 60))
                            .font(ArenaMenuStyle.font(14, .bold)).monospacedDigit().foregroundStyle(ArenaMenuStyle.gold)
                    }
                    // The countdown rides on the button, not a line of its own (the judge, 2026-10-22).
                    Button(String(localized: "Play the AI now · \(left) s"), action: playAINow)
                        .buttonStyle(ArenaPillButtonStyle())
                        .accessibilityIdentifier("ranked.search.ai")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("ranked.search")
        }
    }
}

/// The ways to play with friends in the Play panel's Friends tab.
enum ArenaFriendWay: String, CaseIterable, Identifiable {
    case challenge, host, join, gamecenter
    var id: String { rawValue }

    var title: String {
        switch self {
        case .challenge: return String(localized: "Challenge a friend")
        case .host: return String(localized: "Host an online table")
        case .join: return String(localized: "Join with a code")
        case .gamecenter: return String(localized: "Game Center")
        }
    }

}

/// A blade section's title with a gold hairline after it (web play blade, 2026-12-02).
struct ArenaBladeHead: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            ArenaCaps(text: text, size: 9.5).fixedSize()
            LinearGradient(colors: [ArenaMenuStyle.gold.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
        }
        .padding(.top, 12).padding(.bottom, 6)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The Tables tab's left side (web TableLobby, after Caleb's Manafold screenshots in our own look): who is online, then
/// every public table and draft room with a seat open as a card with its host, who sits there, the open seats, the bracket
/// and the house rules, and Join. Joining plays the deck chosen in the blade. Draft rooms show only when Draft is available.
struct ArenaTableLobby: View {
    let model: ArenaPlayPanelModel
    let compact: Bool
    @State private var filter: TableKind? = nil

    private var tables: [PublicTable] {
        (model.lobby?.tables ?? []).filter { (model.draftReady || $0.listing.kind != .draft) && (filter == nil || $0.listing.kind == filter) }
    }

    var body: some View {
        GeometryReader { proxy in
            // The filter sits in the header when there is room, under it on a narrower side, and not at all on a phone held
            // upright (web: hidden under 480 px).
            let inline = proxy.size.width >= 520
            VStack(alignment: .leading, spacing: 0) {
                header(filterInline: inline)
                if model.draftReady && !inline && proxy.size.width >= 480 {
                    filterSwitch.padding(.horizontal, compact ? 16 : 24)
                }
                if tables.isEmpty { empty } else { grid(width: proxy.size.width) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tables.lobby")
    }

    private func header(filterInline: Bool) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "Open Tables")).font(ArenaMenuStyle.font(compact ? 22 : 24, .bold)).foregroundStyle(ArenaMenuStyle.text)
                    .shadow(color: .black, radius: 2)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 10) {
                    if let lobby = model.lobby {
                        HStack(spacing: 6) {
                            Circle().fill(Color(hex: 0x6FD27A)).frame(width: 7, height: 7).shadow(color: Color(hex: 0x6FD27A).opacity(0.8), radius: 3)
                            Text(String(localized: "\(lobby.online) online")).font(ArenaMenuStyle.font(12.5, .semibold))
                                .foregroundStyle(Color.white.opacity(0.78)).lineLimit(1).fixedSize()
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("tables.online")
                    }
                    if let bracket = model.deckBracket {
                        Button(action: model.explainBracket) {
                            HStack(spacing: 4) {
                                Text(bracket.title).font(ArenaMenuStyle.font(10.5, .bold)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
                                Image(systemName: "info.circle").font(.system(size: 10, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold)
                            }
                            .padding(.horizontal, 8).frame(height: 20)
                            .background(Capsule().fill(Color.white.opacity(0.06)))
                            .overlay(Capsule().strokeBorder(ArenaGlass.hairline, lineWidth: 1))
                            .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(BrandPressStyle())
                        .accessibilityLabel(String(localized: "Your deck: \(bracket.title). Bracket details"))
                        .accessibilityIdentifier("tables.deck.bracket")
                    }
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            if model.draftReady && filterInline { filterSwitch.frame(minWidth: 180, maxWidth: 240) }
            ArenaCloseButton(identifier: "lobby.back", action: model.close)
        }
        .padding(.leading, compact ? 16 : 24)
        .padding(.trailing, compact ? 8 : 12)
        .padding(.top, compact ? 10 : 12)
    }

    private var filterSwitch: some View {
        ArenaPillSwitch(label: String(localized: "Show"), options: [
            .init(value: nil, label: String(localized: "All"), identifier: "tables.filter.all"),
            .init(value: .game, label: String(localized: "Games"), identifier: "tables.filter.game"),
            .init(value: .draft, label: String(localized: "Drafts"), identifier: "tables.filter.draft"),
        ], selection: $filter)
    }

    /// Cards at least 240 wide, as many to a row as fit; a row's cards share its height, so their Join plaques line up.
    private func grid(width: CGFloat) -> some View {
        let gap: CGFloat = compact ? 10 : 14
        let inset: CGFloat = compact ? 12 : 24
        let columns = max(1, Int((width - inset * 2 + gap) / (240 + gap)))
        let rows = stride(from: 0, to: tables.count, by: columns).map { Array(tables[$0..<min(tables.count, $0 + columns)]) }
        return ScrollView {
            Grid(alignment: .topLeading, horizontalSpacing: gap, verticalSpacing: gap) {
                ForEach(rows, id: \.first?.id) { row in
                    GridRow {
                        ForEach(row) { table in ArenaLobbyTable(table: table, compact: compact) { model.joinPublic(table) } }
                        ForEach(row.count..<columns, id: \.self) { _ in Color.clear.frame(height: 1) }
                    }
                }
            }
            .padding(.horizontal, inset)
            .padding(.top, compact ? 10 : 12)
            .padding(.bottom, compact ? 20 : 24)
        }
        .scrollIndicators(.hidden)
        .mask(ArenaScrollFade(depth: 24))
        .accessibilityIdentifier("tables.list")
    }

    private var empty: some View {
        VStack(spacing: 10) {
            ArenaEmblem(symbol: "globe", size: 30)
            Text(String(localized: "No open tables"))
                .font(ArenaMenuStyle.font(17, .bold)).foregroundStyle(ArenaMenuStyle.text)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, compact ? 0 : 40)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tables.empty")
    }
}

/// One public table (web LobbyTable): its kind and how long it has waited, the host, the seats (people, then dashed open
/// seats), the house rules, and Join.
struct ArenaLobbyTable: View {
    let table: PublicTable
    let compact: Bool
    let join: () -> Void

    var body: some View {
        let listing = table.listing
        let taken = listing.seats - listing.openSeats
        let people = [table.host] + listing.players
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ArenaCaps(text: listing.kind == .draft ? String(localized: "Commander Draft") : String(localized: "Commander"), size: 9)
                Spacer(minLength: 0)
                if let since = table.since {
                    Text(TableLobby.waitedFor(since)).font(ArenaMenuStyle.font(11, .semibold)).foregroundStyle(ArenaMenuStyle.dim).monospacedDigit()
                }
            }
            Text(table.host).font(.system(size: 18, weight: .bold, design: .serif)).foregroundStyle(.white)
                .lineLimit(1).truncationMode(.tail)
            if let bracket = listing.bracket.flatMap(CommanderBracket.init(rawValue:)) {
                Text(bracket.title).font(ArenaMenuStyle.font(11.5, .semibold)).foregroundStyle(Color(hex: 0xFFE2AA))
                    .lineLimit(1).padding(.top, -4)
            }
            HStack(spacing: compact ? 5 : 7) {
                ForEach(0..<listing.seats, id: \.self) { seat in
                    ArenaSeatAvatar(name: seat < taken ? (seat < people.count ? people[seat] : "") : nil, seat: seat, size: compact ? 26 : 30)
                }
                Spacer(minLength: 4)
                Text("\(taken)/\(listing.seats)").font(ArenaMenuStyle.font(12, .bold)).foregroundStyle(ArenaMenuStyle.dim).monospacedDigit()
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "\(taken) of \(listing.seats) seats taken"))
            if !listing.rules.isEmpty {
                FlowChips(spacing: 5) {
                    ForEach(listing.rules) { rule in
                        ArenaRuleChip(rule: rule, on: true, identifier: "tables.\(listing.code).\(rule.rawValue)", small: true)
                    }
                }
            }
            Spacer(minLength: 0)
            HStack {
                Spacer(minLength: 0)
                Button(String(localized: "Join"), action: join)
                    .buttonStyle(ArenaPlayButtonStyle(fontSize: 16))
                    .frame(width: 112, height: 38)
                    .accessibilityIdentifier("tables.join.\(listing.code)")
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, compact ? 10 : 14)
        .padding(.top, compact ? 11 : 13)
        .padding(.bottom, compact ? 10 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(shape.fill(LinearGradient(colors: [Color(red: 26 / 255, green: 28 / 255, blue: 36 / 255).opacity(0.9),
                                                       Color(red: 10 / 255, green: 11 / 255, blue: 15 / 255).opacity(0.94)],
                                              startPoint: .top, endPoint: .bottom)))
        .overlay(shape.strokeBorder(Color(hex: 0xE8BE70).opacity(0.32), lineWidth: 0.9))
        .shadow(color: .black.opacity(0.45), radius: 12, y: 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tables.\(listing.code)")
    }
}
