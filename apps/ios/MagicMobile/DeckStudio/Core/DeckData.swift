import Foundation

/// The deck builder's offline data (scripts/decks/build_deck_data.py; web deckData.ts): the combos a deck holds, the ones
/// it is one card away from, and what it costs. Both files are built from bulk downloads at release time, so nothing is
/// looked up while you build.
/// - deck-combos.json: Commander Spellbook's combos of named cards only (2 to 4), legal in Commander, most played first.
/// - card-prices.json: one USD price per card from Scryfall, in cents, dated.
/// Checked by DeckDataTests.

/// A combo the deck can put together: its cards, what it does (best first) and its page on Commander Spellbook.
struct DeckCombo: Equatable, Identifiable, Sendable {
    let id: String
    let cards: [String]
    let results: [String]
    /// Mana it needs once the pieces are out.
    let manaValue: Int

    var link: URL? {
        id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.~")))
            .flatMap { URL(string: "https://commanderspellbook.com/combo/\($0)/") }
    }
}

/// A combo missing one card the deck could add.
struct NearCombo: Equatable, Identifiable, Sendable {
    let combo: DeckCombo
    let missing: String
    var id: String { combo.id }
}

/// "Prepare // Fight" and its front face both find a card.
func frontFace(_ name: String) -> String {
    name.range(of: " // ").map { String(name[..<$0.lowerBound]) } ?? name
}

struct DeckDataError: Error { let message: String }

final class ComboIndex: Sendable {
    private let combos: [DeckCombo]
    private let byCard: [String: [Int]]

    /// The compact wire form: `[id, [card index], [result index], manaValue]` against shared name tables.
    private struct Wire: Decodable {
        struct Combo: Decodable {
            let id: String, cards: [Int], results: [Int], manaValue: Int
            init(from decoder: Decoder) throws {
                var row = try decoder.unkeyedContainer()
                id = try row.decode(String.self); cards = try row.decode([Int].self)
                results = try row.decode([Int].self); manaValue = try row.decode(Int.self)
            }
        }
        let schemaVersion: Int
        let cards: [String]
        let results: [String]
        let combos: [Combo]
    }

    init(data: Data) throws {
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        guard wire.schemaVersion == 1 else { throw DeckDataError(message: "Invalid deck-combos.json") }
        let cardRange = wire.cards.indices, resultRange = wire.results.indices
        var combos: [DeckCombo] = []
        combos.reserveCapacity(wire.combos.count)
        var byCard: [String: [Int]] = [:]
        for row in wire.combos {
            guard row.cards.allSatisfy(cardRange.contains), row.results.allSatisfy(resultRange.contains) else {
                throw DeckDataError(message: "Invalid deck-combos.json")
            }
            let combo = DeckCombo(id: row.id, cards: row.cards.map { wire.cards[$0] }, results: row.results.map { wire.results[$0] },
                                  manaValue: row.manaValue)
            for card in combo.cards { byCard[frontFace(card), default: []].append(combos.count) }
            combos.append(combo)
        }
        self.combos = combos
        self.byCard = byCard
    }

    /// Each card this one combos with, and how much: combos more decks play count for more (DeckRecommender).
    func partners(_ name: String) -> [String: Double] {
        var out: [String: Double] = [:]
        for index in byCard[name] ?? [] {
            for card in combos[index].cards.map(frontFace) where card != name { out[card, default: 0] += 1 / (1 + Double(index) / 3000) }
        }
        return out
    }

    /// The combos in a deck (every card present) and the ones one card short, most played first. `allowed` keeps the
    /// missing card to ones the deck may add (its commander's colours); `limit` caps the near list.
    func find(_ names: some Sequence<String>, allowed: (String) -> Bool = { _ in true }, limit: Int = 12)
        -> (complete: [DeckCombo], near: [NearCombo]) {
        let have = Set(names.map(frontFace))
        var touched = Set<Int>()
        for name in have { touched.formUnion(byCard[name] ?? []) }
        var complete: [DeckCombo] = []
        var near: [NearCombo] = []
        // Indexes are in popularity order, so sorting them keeps the most played first.
        for index in touched.sorted() {
            let combo = combos[index]
            let missing = combo.cards.filter { !have.contains(frontFace($0)) }
            if missing.isEmpty { complete.append(combo) }
            else if missing.count == 1, near.count < limit, allowed(missing[0]) { near.append(NearCombo(combo: combo, missing: missing[0])) }
        }
        // A bigger combo that only repeats a smaller one's cards adds nothing to the list.
        let shown = complete.filter { combo in
            !complete.contains { other in
                other.id != combo.id && other.cards.count < combo.cards.count
                    && other.cards.allSatisfy(combo.cards.contains) && other.results.first == combo.results.first
            }
        }
        return (shown, near)
    }
}

struct CardPrices: Sendable {
    let asOf: String
    private let cents: [String: Int]

    private struct Wire: Decodable { let schemaVersion: Int; let currency: String; let pricesAsOf: String; let cents: [String: Int] }

    init(data: Data) throws {
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        guard wire.schemaVersion == 1, wire.currency == "USD" else { throw DeckDataError(message: "Invalid card-prices.json") }
        asOf = wire.pricesAsOf
        cents = wire.cents
    }

    private static let basics: Set<String> = ["Plains", "Island", "Swamp", "Mountain", "Forest", "Wastes",
        "Snow-Covered Plains", "Snow-Covered Island", "Snow-Covered Swamp", "Snow-Covered Mountain", "Snow-Covered Forest", "Snow-Covered Wastes"]

    /// One copy's price in cents, or nil when Scryfall had none. Basic lands count as free.
    func card(_ name: String) -> Int? { cents[name] ?? cents[frontFace(name)] }

    /// A deck's estimate: the cards with a price, and how many copies had none.
    func deck(_ entries: some Sequence<(name: String, quantity: Int)>) -> (cents: Int, unpriced: Int) {
        var total = 0, unpriced = 0
        for entry in entries {
            if let price = card(entry.name) { total += price * entry.quantity }
            else if !Self.basics.contains(entry.name) { unpriced += entry.quantity }
        }
        return (total, unpriced)
    }

    /// A deck list's estimate (its commander and every entry), for the Decks shelf.
    func deck(_ list: DeckList) -> Int {
        deck(((list.commander.map { [$0] } ?? []) + list.entries).map { (name: $0.cardName, quantity: $0.quantity) }).cents
    }
}

enum DeckDataFormat {
    /// The Decks page's budget steps, in cents.
    static let budgets = [5_000, 10_000, 25_000, 50_000, 100_000]

    /// "$1,234" (whole dollars, as an estimate reads).
    static func dollars(_ cents: Int) -> String {
        let whole = Int((Double(cents) / 100).rounded(.toNearestOrAwayFromZero))
        var digits = String(abs(whole)), grouped = ""
        while digits.count > 3 { grouped = "," + digits.suffix(3) + grouped; digits.removeLast(3) }
        return (whole < 0 ? "-$" : "$") + digits + grouped
    }

    /// Short date for "Prices from Dec 2": the file's own date ("2026-12-02").
    static func priceDate(_ iso: String) -> String {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        guard parts.count == 3, (1...12).contains(parts[1]) else { return iso }
        return "\(months[parts[1] - 1]) \(parts[2])"
    }
}

/// Loads each file once, off the main thread; a missing or broken file leaves its feature off (the builder works
/// without them) and is tried again on the next request.
actor DeckDataStore {
    static let shared = DeckDataStore()
    private var combos: Task<ComboIndex?, Never>?
    private var prices: Task<CardPrices?, Never>?
    private var faces: Task<CardFaces?, Never>?
    private var recommendations: Task<DeckRecommender?, Never>?

    private static func resource(_ name: String) -> Data? {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: name, withExtension: "json") else { return nil }
        return try? Data(contentsOf: url, options: .mappedIfSafe)
    }

    func comboIndex() async -> ComboIndex? {
        let task = combos ?? Task.detached(priority: .utility) { Self.resource("deck-combos").flatMap { try? ComboIndex(data: $0) } }
        combos = task
        let value = await task.value
        if value == nil { combos = nil }
        return value
    }

    /// Power, toughness and artists for the showcase card look.
    func cardFaces() async -> CardFaces? {
        let task = faces ?? Task.detached(priority: .utility) { Self.resource("card-faces").flatMap { try? CardFaces(data: $0) } }
        faces = task
        let value = await task.value
        if value == nil { faces = nil }
        return value
    }

    /// The deck builder's recommendations; they need the catalogue the builder has open.
    func recommender(_ catalogue: NativeDeckMetadataCatalogue) async -> DeckRecommender? {
        if let recommendations { return await recommendations.value }
        guard let combos = await comboIndex() else { return nil }
        let task = recommendations ?? Task.detached(priority: .userInitiated) {
            Self.resource("deck-recommendations").flatMap { try? DeckRecommender(data: $0, catalogue: catalogue, combos: combos) }
        }
        recommendations = task
        let value = await task.value
        if value == nil { recommendations = nil }
        return value
    }

    func cardPrices() async -> CardPrices? {
        let task = prices ?? Task.detached(priority: .utility) { Self.resource("card-prices").flatMap { try? CardPrices(data: $0) } }
        prices = task
        let value = await task.value
        if value == nil { prices = nil }
        return value
    }
}
