import SwiftUI

/// The ways to play (Draft only on an engine with the draft deck format).
enum ArenaPlayMode: String, CaseIterable, Identifiable {
    case quick, ranked, custom, draft, friends
    var id: String { rawValue }

    var title: String {
        switch self {
        case .quick: return String(localized: "Quick")
        case .ranked: return String(localized: "Ranked")
        case .custom: return String(localized: "Custom")
        case .draft: return String(localized: "Draft")
        case .friends: return String(localized: "Friends")
        }
    }

    static let storageKey = "magicmobile.play.mode"
}

/// The pages for finding a game: setting one up, the open tables, and hosting one.
enum ArenaPlayTab: String, CaseIterable, Identifiable {
    case find, tables, host
    var id: String { rawValue }
}

/// A shelf of deck boxes in the picker.
struct ArenaDeckSection: Identifiable {
    let id: String
    let title: String
    let decks: [ArenaDeckBoxModel]
    /// The shelf starts with a "New deck" box.
    var offersNewDeck = false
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
    // Custom: your own table against the AI, its seats and rules drawn by the root, which owns them
    var customTable = AnyView(EmptyView())
    var mayStartCustom = false
    /// Says so when XMage won't accept the deck, with the way to its cards; nothing otherwise.
    var deckCheck = AnyView(EmptyView())
    var mayStart: Bool
    var status: String?
    let close: () -> Void
    let newDeck: () -> Void
    let explainBracket: () -> Void
    let startQuick: () -> Void
    let findRanked: () -> Void
    let cancelSearch: () -> Void
    let playAINow: () -> Void
    let cancelChallenge: () -> Void
    let startCustom: () -> Void
    /// Commander Draft needs an engine with the "draft" deck format; until then its gem is hidden.
    var draftReady = false
    /// A draft in progress (CommanderDraft.loadSaved): the plaque reads Continue.
    var draftSaved = false
    let openDraft: () -> Void
    let rankedHall: () -> Void
    let leaderboard: () -> Void
    let challengeFriend: () -> Void
    let joinCode: (String) -> Void
    let gameCenter: () -> Void
    /// The table browser: who is online and the public tables (nil until the server answers).
    var lobby: TableLobby? = nil
    var refreshLobby: () async -> Void = {}
    var joinPublic: (PublicTable) -> Void = { _ in }
    /// Opens a table this phone hosts with the chosen deck; a listed one shows in the table browser.
    var hostTable: (TableHostChoice) -> Void = { _ in }
    /// Quick Matches to play again, both decks as they were.
    var recent: [RecentTable] = []
    var playAgain: (RecentTable) -> Void = { _ in }

    /// The opponents' bracket Quick Match resolves to (0 is "match my deck").
    var quickResolvedBracket: Int {
        quickBracket.wrappedValue == 0 ? deckBracket?.rawValue ?? 2 : quickBracket.wrappedValue
    }

    /// Ranked allows the deck at this tier.
    var rankedEligible: Bool { (deckBracket?.rawValue ?? 99) <= rank.deckLimitTier.maxDeckBracket }

    var busy: Bool { search != nil || waitingFor != nil }

    /// The deck you would bring to a table.
    var tableDeck: TableDeck { TableDeck(bracket: deckBracket?.rawValue, isPrecon: selectedDeck?.isPrecon ?? false) }

    /// The chosen deck's box.
    var selectedDeck: ArenaDeckBoxModel? {
        sections.lazy.flatMap(\.decks).first { $0.id == selectedDeckID.wrappedValue }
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
        // A new look plays on its own table.
        if BoardMode.resolved(mode) == .arena, LookSkin.look == .today {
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
                PlayRowLabel(title: String(localized: "Table"), value: chosen?.title ?? String(localized: "Random"))
            }
            .accessibilityLabel(String(localized: "Table, \(chosen?.title ?? String(localized: "Random"))"))
            .accessibilityIdentifier("table.pick")
        }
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
                Text(String(localized: "Setting the table…")).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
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
                        Text(String(localized: "Searching…")).font(ArenaMenuStyle.title(18)).foregroundStyle(ArenaMenuStyle.text)
                        Text(String(format: "%d:%02d", elapsed / 60, elapsed % 60))
                            .font(ArenaMenuStyle.title(18)).monospacedDigit().foregroundStyle(ArenaMenuStyle.gold)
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
