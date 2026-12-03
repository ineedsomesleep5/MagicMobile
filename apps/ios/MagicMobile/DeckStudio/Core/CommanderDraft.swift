import Foundation

/// Commander Draft (docs/COMMANDER_DRAFT.md), a port of the web's core/draft/commanderDraft.ts: eight drafters, three
/// 20-card packs with two commanders each, two picks a turn passing left, right, left, then a 60-card deck in the engine's
/// "draft" format. Packs come from the cards the app's own decks play. Seeded with the web's mulberry32, so a seed gives
/// the same draft on every platform (CommanderDraftTests checks the web's values).
enum CommanderDraft {
    static let drafters = 8
    static let packs = 3
    static let packSize = 20
    static let commandersPerPack = 2
    static let picksPerTurn = 2
    /// The deck: its commander and at least this many more cards (60 in all).
    static let deckMain = 59
    static let basics: [(color: String, land: String)] = [("W", "Plains"), ("U", "Island"), ("B", "Swamp"), ("R", "Mountain"), ("G", "Forest")]
    static func basic(for color: String) -> String? { basics.first { $0.color == color }?.land }

    typealias Catalogue = NativeDeckMetadataCatalogue

    /// The web's seededRandom (core/deckStudio/analysis.ts, mulberry32), bit for bit.
    static func seededRandom(_ seed: Int) -> () -> Double {
        var state = UInt32(truncatingIfNeeded: seed)
        return {
            state = state &+ 0x6d2b79f5
            var t = state
            t = (t ^ (t >> 15)) &* (t | 1)
            t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
            return Double(t ^ (t >> 14)) / 4_294_967_296
        }
    }

    /// JavaScript's `localeCompare` (ICU, en): ties in a sort.
    private static let locale = Locale(identifier: "en_US")
    static func localeAscending(_ a: String, _ b: String) -> Bool { a.compare(b, locale: locale) == .orderedAscending }
    private static func localeOrder(_ a: String, _ b: String) -> Int {
        switch a.compare(b, locale: locale) {
        case .orderedAscending: return -1
        case .orderedDescending: return 1
        case .orderedSame: return 0
        }
    }

    static func isCommander(_ name: String, _ catalogue: Catalogue) -> Bool {
        catalogue.card(named: name).map(DeckStudioCatalogueSearch.isCommanderCandidate) ?? false
    }
    private static func identity(_ name: String, _ catalogue: Catalogue) -> [String] { catalogue.card(named: name)?.colorIdentity ?? ["?"] }

    // MARK: Pool

    /// The cards packs are made from: what the app's decks play, how many of them, and which can lead a deck.
    struct Pool {
        let cards: [String]
        let commanders: [String]
        let played: [String: Int]
    }

    static func pool(_ catalogue: Catalogue, curated: [DeckList]) -> Pool {
        var played: [String: Int] = [:]
        for list in curated {
            let names = (list.commander.map { [$0] } ?? []) + list.entries
            for name in Set(names.map(\.cardName)) {
                guard let card = catalogue.card(named: name), card.types != nil, card.colorIdentity != nil,
                      card.typeLine?.range(of: #"\bBasic\b"#, options: .regularExpression) == nil else { continue }
                played[card.name, default: 0] += 1
            }
        }
        // JavaScript's default sort: UTF-16 code units.
        let names = played.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
        let commanders = names.filter { isCommander($0, catalogue) }
        let leads = Set(commanders)
        return Pool(cards: names.filter { !leads.contains($0) }, commanders: commanders, played: played)
    }

    // MARK: Drafting

    struct State: Equatable {
        let seed: Int
        /// 0 to `packs`; `packs` once the draft is over.
        var round: Int
        /// packs[drafter]: the pack in front of each drafter this round.
        var packs: [[String]]
        /// picks[drafter], in pick order; drafter 0 is you.
        var picks: [[String]]
        /// Packs not yet opened: unopened[round - 1][drafter].
        var unopened: [[[String]]]

        var isOver: Bool { round >= CommanderDraft.packs }
        /// "Pack 2 · Pick 3" numbers, from 1.
        var pickNumber: (pack: Int, pick: Int) {
            (min(CommanderDraft.packs, round + 1), (CommanderDraft.packSize - (packs.first?.count ?? 0)) / CommanderDraft.picksPerTurn + 1)
        }
        /// How many cards this turn takes.
        var need: Int { min(CommanderDraft.picksPerTurn, packs.first?.count ?? 0) }
    }

    struct PickError: LocalizedError {
        let errorDescription: String?
    }

    /// Opens a draft: every pack is made now, from the seed.
    static func start(_ pool: Pool, seed: Int) -> State {
        let random = seededRandom(seed)
        func take(_ from: [String], _ n: Int) -> [String] {
            var out: [String] = []
            var seen = Set<String>()
            while out.count < min(n, from.count) {
                let name = from[Int(floor(random() * Double(from.count)))]
                if seen.insert(name).inserted { out.append(name) }
            }
            return out
        }
        let rounds = (0..<packs).map { _ in
            (0..<drafters).map { _ in take(pool.commanders, commandersPerPack) + take(pool.cards, packSize - commandersPerPack) }
        }
        return State(seed: seed, round: 0, packs: rounds[0], picks: Array(repeating: [], count: drafters), unopened: Array(rounds.dropFirst()))
    }

    /// Colours a drafter is in: its first commander's identity, else none yet.
    private static func drafterColors(_ picks: [String], _ catalogue: Catalogue) -> Set<String>? {
        for name in picks {
            if let card = catalogue.card(named: name), DeckStudioCatalogueSearch.isCommanderCandidate(card) { return Set(card.colorIdentity ?? []) }
        }
        return nil
    }

    /// How much an AI drafter wants a card: how often the app's decks play it, and whether it fits the colours it's in.
    private static func score(_ name: String, colors: Set<String>?, pool: Pool, catalogue: Catalogue) -> Double {
        guard let card = catalogue.card(named: name) else { return 0 }
        let identity = card.colorIdentity ?? []
        let base = log2(1 + Double(pool.played[name] ?? 0))
        if DeckStudioCatalogueSearch.isCommanderCandidate(card) {
            // The first commander sets the plan; another is worth taking only in the same colours.
            guard let colors else { return base + 6 }
            return identity.allSatisfy(colors.contains) ? base + 1 : base * 0.3
        }
        guard let colors else { return base + (identity.count <= 1 ? 0.5 : 0) }
        return identity.allSatisfy(colors.contains) ? base + 2 : base * 0.25
    }

    /// One turn: you take `mine` (two cards from your pack), each AI drafter takes its best two, and the packs pass (left on
    /// packs 1 and 3, right on 2). An empty pack opens the next round.
    static func pick(_ state: State, mine: [String], pool: Pool, catalogue: Catalogue) throws -> State {
        guard !state.isOver else { throw PickError(errorDescription: "The draft is over") }
        let need = state.need
        guard mine.count == need, Set(mine).count == need, mine.allSatisfy(state.packs[0].contains) else {
            throw PickError(errorDescription: "Pick \(need) \(need == 1 ? "card" : "cards") from your pack")
        }
        var picks = state.picks
        let packs = state.packs.enumerated().map { drafter, pack -> [String] in
            let chosen: [String]
            if drafter == 0 {
                chosen = mine
            } else {
                let colors = drafterColors(picks[drafter], catalogue)
                var scores: [String: Double] = [:]
                for name in pack { scores[name] = score(name, colors: colors, pool: pool, catalogue: catalogue) }
                chosen = Array(pack.sorted { a, b in
                    let (sa, sb) = (scores[a]!, scores[b]!)
                    return sa != sb ? sa > sb : localeAscending(a, b)
                }.prefix(need))
            }
            picks[drafter].append(contentsOf: chosen)
            return pack.filter { !chosen.contains($0) }
        }
        let direction = state.round == 1 ? -1 : 1
        let passed = packs.indices.map { packs[($0 - direction + drafters) % drafters] }
        var next = state
        next.picks = picks
        if !passed[0].isEmpty {
            next.packs = passed
            return next
        }
        next.round += 1
        next.packs = state.unopened.first ?? []
        next.unopened = Array(state.unopened.dropFirst())
        return next
    }

    // MARK: Decks

    /// A drafted deck: its commander, the drafted cards it plays (with copies) and its basic lands, in the order they came.
    struct Deck: Equatable {
        struct Basic: Equatable {
            let name: String
            var count: Int
        }
        var commander: String
        var cards: [String]
        var basics: [Basic]

        var size: Int { 1 + cards.count + basics.reduce(0) { $0 + $1.count } }
        var basicCount: Int { basics.reduce(0) { $0 + $1.count } }
        func count(of basic: String) -> Int { basics.first { $0.name == basic }?.count ?? 0 }
        mutating func setBasic(_ basic: String, _ count: Int) {
            if let index = basics.firstIndex(where: { $0.name == basic }) { basics[index].count = count }
            else { basics.append(Basic(name: basic, count: count)) }
        }
    }

    /// What keeps a deck from the table, or nothing: the same three rules the engine checks.
    static func problems(_ deck: Deck, catalogue: Catalogue) -> [String] {
        var problems: [String] = []
        let lead = catalogue.card(named: deck.commander)
        if lead.map(DeckStudioCatalogueSearch.isCommanderCandidate) != true { problems.append("Choose a commander") }
        let colors = Set(lead?.colorIdentity ?? [])
        var seen = Set<String>()
        let outside = deck.cards.filter { seen.insert($0).inserted }.filter { !identity($0, catalogue).allSatisfy(colors.contains) }
        if !outside.isEmpty { problems.append("Outside your colors: \(outside.joined(separator: ", "))") }
        for basic in deck.basics where basic.count > 0 && basic.name != "Wastes" {
            let color = basics.first { $0.land == basic.name }?.color
            if color.map(colors.contains) != true { problems.append("\(basic.name) is outside your colors") }
        }
        let short = deckMain + 1 - deck.size
        if short > 0 { problems.append("\(short) more \(short == 1 ? "card" : "cards") to 60") }
        return problems
    }

    /// The commanders a drafter could lead with, best first: the one most of its picks can join.
    static func commanderOptions(_ picks: [String], catalogue: Catalogue) -> [String] {
        var seen = Set<String>()
        let leads = picks.filter { seen.insert($0).inserted }.compactMap { catalogue.card(named: $0) }
            .filter(DeckStudioCatalogueSearch.isCommanderCandidate)
        let fits = Dictionary(leads.map { lead in
            (lead.name, picks.filter { identity($0, catalogue).allSatisfy { lead.colorIdentity?.contains($0) == true } }.count)
        }, uniquingKeysWith: { first, _ in first })
        return leads.sorted { a, b in
            let (fa, fb) = (fits[a.name]!, fits[b.name]!)
            return fa != fb ? fa > fb : localeAscending(a.name, b.name)
        }.map(\.name)
    }

    /// Builds a 60-card deck from picks: the best commander, its on-colour drafted cards (17 lands' room kept, the cheapest
    /// and most played first once there are too many), then basics split by the colours' mana symbols.
    static func buildDeck(_ picks: [String], pool: Pool, catalogue: Catalogue, commander: String? = nil) -> Deck? {
        guard let name = commander ?? commanderOptions(picks, catalogue: catalogue).first, let lead = catalogue.card(named: name) else { return nil }
        let leadColors = lead.colorIdentity ?? []
        var rest = picks
        // JavaScript's splice(indexOf(...), 1): a missing name drops the last card.
        if let index = rest.firstIndex(of: lead.name) { rest.remove(at: index) } else if !rest.isEmpty { rest.removeLast() }
        let fit = rest.filter { identity($0, catalogue).allSatisfy(leadColors.contains) }
        func isLand(_ name: String) -> Bool { catalogue.card(named: name)?.types?.contains("LAND") == true }
        func heavy(_ name: String) -> Int { (catalogue.card(named: name)?.manaValue ?? 0) > 5 ? 1 : 0 }
        let lands = fit.filter(isLand)
        let spells = fit.filter { !isLand($0) }.sorted { a, b in
            let order = (pool.played[b] ?? 0) - (pool.played[a] ?? 0) - heavy(b) + heavy(a)
            return order != 0 ? order < 0 : localeOrder(a, b) < 0
        }.prefix(deckMain - 17)
        let cards = Array(spells) + lands.prefix(max(0, deckMain - spells.count))
        return Deck(commander: lead.name, cards: cards, basics: splitBasics(deckMain - cards.count, identity: leadColors, cards: cards, catalogue: catalogue))
    }

    /// Basic lands for the room left, shared by how many of each colour's symbols the cards show; colourless gets Wastes.
    static func splitBasics(_ room: Int, identity: [String], cards: [String], catalogue: Catalogue) -> [Deck.Basic] {
        let colors = identity.filter { basic(for: $0) != nil }
        guard room > 0 else { return [] }
        guard !colors.isEmpty else { return [Deck.Basic(name: "Wastes", count: room)] }
        var weight = Dictionary(colors.map { ($0, 1) }, uniquingKeysWith: { first, _ in first })
        for name in cards {
            for symbol in catalogue.card(named: name)?.manaCost ?? "" where "WUBRG".contains(symbol) {
                weight[String(symbol)]? += 1
            }
        }
        let total = colors.reduce(0) { $0 + weight[$1]! }
        var given = 0
        return colors.enumerated().map { index, color in
            let n = index == colors.count - 1 ? room - given : Int(floor(Double(room * weight[color]!) / Double(total) + 0.5))
            given += n
            return Deck.Basic(name: basic(for: color)!, count: n)
        }
    }

    /// The deck as a DeckList for OnDeviceDeckResolver.resolve (its result goes to the engine with format "draft").
    static func deckList(_ deck: Deck, name: String) -> DeckList {
        var order: [String] = []
        var counts: [String: Int] = [:]
        func add(_ card: String, _ n: Int) {
            if counts[card] == nil { order.append(card) }
            counts[card, default: 0] += n
        }
        for card in deck.cards { add(card, 1) }
        for basic in deck.basics where basic.count > 0 { add(basic.name, basic.count) }
        return DeckList(name: name, commander: DeckEntry(cardName: deck.commander, quantity: 1, section: "commander"),
                        entries: order.map { DeckEntry(cardName: $0, quantity: counts[$0]!, section: "deck") })
    }

    /// A commander for a drafter that took none: one nobody drafted, picked from the seed.
    static func spareCommander(_ state: State, pool: Pool) -> String? {
        let taken = Set(state.picks.joined())
        let free = pool.commanders.filter { !taken.contains($0) }
        return free.isEmpty ? nil : free[Int(floor(seededRandom(state.seed + 7)() * Double(free.count)))]
    }

    // MARK: Saving and the gate

    /// A draft is kept as its seed and your picks, so it replays after a relaunch.
    struct Saved: Codable, Equatable {
        var seed: Int
        var turns: [[String]]
    }

    static let storageKey = "magicmobile.draft.v1"

    static func loadSaved(_ defaults: UserDefaults = .standard) -> Saved? {
        defaults.data(forKey: storageKey).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
    }

    static func save(_ saved: Saved?, _ defaults: UserDefaults = .standard) {
        if let saved, let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: storageKey) }
        else { defaults.removeObject(forKey: storageKey) }
    }

    /// Replays a saved draft; a pick that no longer fits (new cards since) starts a fresh one.
    static func replay(_ saved: Saved, pool: Pool, catalogue: Catalogue) -> State? {
        var state = start(pool, seed: saved.seed)
        for turn in saved.turns {
            guard let next = try? pick(state, mine: turn, pool: pool, catalogue: catalogue) else { return nil }
            state = next
        }
        return state
    }

    /// A new draft's seed, as the web picks one (0 ..< 2^31).
    static func newSeed() -> Int { Int.random(in: 0..<(1 << 31)) }

    /// The dac400b engine has no "draft" deck format (it rejects the deck's "format" key), so Draft shows only on a newer
    /// engine. Tests and previews turn it on with this default (`-magicmobile.draft.enabled YES`).
    static let enabledKey = "magicmobile.draft.enabled"

    static func isReady(upstreamCommit: String?, defaults: UserDefaults = .standard) -> Bool {
        if defaults.bool(forKey: enabledKey) { return true }
        guard let upstreamCommit, !upstreamCommit.isEmpty else { return false }
        return !upstreamCommit.hasPrefix("dac400b")
    }
}
