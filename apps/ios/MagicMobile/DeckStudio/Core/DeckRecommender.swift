import Foundation

/// What to put in a deck, best first, worked out on the phone from its commanders, the plan chosen and the cards already in
/// it (web recommend.ts, Android DeckRecommender.kt). The reading of rules text is done at build time:
/// scripts/decks/build_recommendations.py writes deck-recommendations.json and explains the scoring; its `Recommender` is
/// the reference, and parity/recommend-cases.json checks every port against it.
final class DeckRecommender: @unchecked Sendable {
    typealias Card = NativeDeckMetadataCatalogue.Card
    struct Theme: Identifiable, Equatable, Sendable { let id: String; let label: String }
    struct Pick: Identifiable { let card: Card; let score: Double; var id: String { card.name } }
    struct Input {
        var commanders: [String]
        var deck: [String] = []
        /// Theme ids of the plan chosen ("drain", "counter").
        var plan: [String] = []
        /// Below 1 makes room for what suits this commander over what everyone plays (Top picks: 0.3).
        var popular = 1.0
        var excluded: Set<String> = []
    }

    private struct Feature: Decodable {
        let id: String, label: String, rarity: Double
        init(from decoder: Decoder) throws {
            var row = try decoder.unkeyedContainer()
            id = try row.decode(String.self); label = try row.decode(String.self); rarity = try row.decode(Double.self)
        }
    }
    private struct Row: Decodable {
        let name: String, features: [Int]
        var lead: (themes: [Int], asks: [(feature: Int, weight: Double)])?
        var land: (colours: String, tapped: Bool)?
        init(from decoder: Decoder) throws {
            var row = try decoder.unkeyedContainer()
            name = try row.decode(String.self); features = try row.decode([Int].self)
            guard !row.isAtEnd else { return }
            var extra = try row.nestedUnkeyedContainer()
            if let colours = try? extra.decode(String.self) { land = (colours, try extra.decode(Bool.self)); return }
            let themes = try extra.decode([Int].self)
            lead = (themes, try extra.decode([[Double]].self).map { (Int($0[0]), $0[1]) })
        }
    }
    private struct File: Decodable { let schemaVersion: Int, weights: [String: Double], features: [Feature], cards: [Row] }

    private let features: [Feature], rows: [Row], place: [String: Int], usual: [Int]
    private let weights: [String: Double]
    private let combos: ComboIndex
    private let catalogue: NativeDeckMetadataCatalogue
    /// Each row's card, found once: a lookup by name for 15,000 cards is most of a ranking's time.
    private let cards: [Card?]

    init(data: Data, catalogue: NativeDeckMetadataCatalogue, combos: ComboIndex) throws {
        let file = try JSONDecoder().decode(File.self, from: data)
        guard file.schemaVersion == 1 else { throw DeckDataError(message: "Invalid deck-recommendations.json") }
        (features, rows, weights) = (file.features, file.cards, file.weights)
        (self.catalogue, self.combos) = (catalogue, combos)
        place = Dictionary(file.cards.enumerated().map { (frontFace($1.name), $0) }, uniquingKeysWith: { $1 })
        var usual = Array(repeating: 0, count: file.features.count)
        for row in file.cards { for feature in row.features { usual[feature] += 1 } }
        self.usual = usual
        cards = file.cards.map { catalogue.card(named: $0.name) }
    }

    private func row(_ name: String) -> Row? { place[frontFace(name)].map { rows[$0] } }
    private func identity(_ commanders: [String]) -> Set<String> { Set(commanders.flatMap { catalogue.card(named: $0)?.colorIdentity ?? [] }) }
    private func isLand(_ card: Card?) -> Bool { card?.types?.contains("LAND") == true }
    private func planFeatures(_ plan: [String]) -> [Int] { plan.compactMap { id in features.firstIndex { $0.id == id } } }

    /// The commander's own themes, most telling first: what its plans are made from.
    func themes(_ commanders: [String]) -> [Theme] {
        Set(commanders.flatMap { row($0)?.lead?.themes ?? [] })
            .sorted { features[$0].rarity != features[$1].rarity ? features[$0].rarity > features[$1].rarity : $0 < $1 }
            .map { Theme(id: features[$0].id, label: features[$0].label) }
    }

    /// What the deck so far does more than most cards do, once it has ten nonland cards.
    private func lean(_ deck: [String]) -> [Int: Double] {
        let played = deck.compactMap { place[frontFace($0)] }.filter { !isLand(cards[$0]) }
        guard played.count >= 10 else { return [:] }
        var count: [Int: Int] = [:]
        for index in played { for feature in rows[index].features { count[feature, default: 0] += 1 } }
        return count.compactMapValues { _ in 0.0 }.reduce(into: [:]) { lifts, entry in
            let lift = log(Double(count[entry.key]! + 1) / (Double(played.count * usual[entry.key]) / Double(rows.count) + 1))
            if lift > 0.4 { lifts[entry.key] = lift }
        }
    }

    func recommend(_ input: Input) -> [Pick] {
        let identity = identity(input.commanders)
        var themes = Set(planFeatures(input.plan)), asks: [Int: Double] = [:]
        for name in input.commanders {
            guard let lead = row(name)?.lead else { continue }
            themes.formUnion(lead.themes)
            for ask in lead.asks { asks[ask.feature] = max(asks[ask.feature] ?? 0, ask.weight) }
        }
        let leads = Set(input.commanders.map(frontFace)), have = leads.union(input.deck.map(frontFace)), lean = lean(input.deck)
        var combo: [String: Double] = [:], near: [String: Double] = [:]
        for name in have.sorted() {
            for (other, value) in combos.partners(name) {
                if leads.contains(name) { combo[other, default: 0] += value } else { near[other, default: 0] += value }
            }
        }
        func weight(_ key: String) -> Double { weights[key] ?? 0 }
        let (themeWeight, colours, fixing, oneColour, tapped) = (weight("theme"), weight("colours"), weight("fixing"), weight("oneColour"), weight("tapped"))
        let (comboWeight, deckCombo, deckWeight) = (weight("combo"), weight("deckCombo"), weight("deck"))
        // One flag per feature: a set lookup for every feature of every card would be the slow part.
        let isTheme = features.indices.map(themes.contains), asked = features.indices.map { asks[$0] ?? 0 }, leaning = features.indices.map { lean[$0] ?? 0 }
        var out: [Pick] = []
        for (index, row) in rows.enumerated() {
            guard let card = cards[index], let own = card.colorIdentity, own.allSatisfy(identity.contains) else { continue }
            let name = frontFace(row.name)
            if have.contains(name) || input.excluded.contains(row.name) || input.excluded.contains(name) { continue }
            var shared = 0.0, themed = 0, ask = 0.0, lift = 0.0
            for feature in row.features {
                let rarity = features[feature].rarity
                if rarity != 0 { themed += 1 }
                if isTheme[feature] { shared += rarity }
                ask += asked[feature]; lift += leaning[feature]
            }
            var score = -log(Double(index + 1)) * input.popular + themeWeight * shared / Double(4 + themed).squareRoot() + min(5, ask)
            if isLand(card) {
                let land = row.land ?? ("", false), made = land.colours.filter { identity.contains(String($0)) }.count
                if !land.colours.isEmpty, made == 0 { score += oneColour }
                else if identity.count > 1 { score += made > 1 ? fixing * Double(made) / Double(identity.count) : oneColour }
                if land.tapped { score += tapped }
            } else if own.count > 1 { score += colours * Double(own.count) / Double(identity.count) }
            score += comboWeight * log1p(combo[name] ?? 0) + deckCombo * log1p(near[name] ?? 0)
            if !lean.isEmpty { score += deckWeight * lift / Double(4 + row.features.count).squareRoot() }
            out.append(Pick(card: card, score: (score * 1e6).rounded() / 1e6))
        }
        return out.sorted { $0.score != $1.score ? $0.score > $1.score : $0.card.name.utf16.lexicographicallyPrecedes($1.card.name.utf16) }
    }

    /// The best cards for one theme of the plan: its cover.
    func showing(theme: String, _ input: Input) -> [Pick] {
        guard let feature = features.firstIndex(where: { $0.id == theme }) else { return [] }
        var input = input
        input.plan = [theme]; input.popular = 0.3
        return recommend(input).filter { pick in !isLand(pick.card) && row(pick.card.name)?.features.contains(feature) == true }
    }

    private static let roleReasons: [(String, String)] = [
        ("boardWipe", String(localized: "Clears the table")), ("interaction", String(localized: "Answers a threat")),
        ("ramp", String(localized: "Gets you mana sooner")), ("cardFlow", String(localized: "Finds more cards")),
        ("protection", String(localized: "Keeps your team safe")),
    ]

    /// One short line on why a card is here: a combo first, then what the commander wants, then its job.
    func reason(_ card: Card, _ input: Input) -> String {
        let near = Set((input.commanders + input.deck).map(frontFace))
        if let partner = combos.partners(frontFace(card.name)).filter({ near.contains($0.key) && $0.value >= 0.4 })
            .min(by: { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }) {
            return String(localized: "Combos with \(partner.key.components(separatedBy: ",")[0])")
        }
        let row = row(card.name)
        if isLand(card) {
            let identity = identity(input.commanders), made = (row?.land?.colours ?? "").filter { identity.contains(String($0)) }.count
            if identity.count > 1, made == identity.count { return String(localized: "Makes all your colors") }
            return made > 1 ? String(localized: "Makes two of your colors") : String(localized: "A land that does more")
        }
        var wants: [Int: Double] = [:]
        for name in input.commanders {
            guard let lead = self.row(name)?.lead else { continue }
            for feature in lead.themes { wants[feature] = max(wants[feature] ?? 0, features[feature].rarity) }
            for ask in lead.asks { wants[ask.feature, default: 0] += 3 * ask.weight }
        }
        for feature in planFeatures(input.plan) { wants[feature, default: 0] += 6 }
        let said = (row?.features ?? []).filter { wants[$0] != nil && (!features[$0].label.isEmpty || features[$0].id.hasPrefix("type:")) }
            .min { wants[$0]! != wants[$1]! ? wants[$0]! > wants[$1]! : $0 < $1 }
        func say(_ feature: Int) -> String {
            features[feature].label.isEmpty ? String(localized: "One of your \(String(features[feature].id.dropFirst(5))) cards") : features[feature].label
        }
        if let said, wants[said]! >= 3 { return say(said) }
        if let role = Self.roleReasons.first(where: { card.roles.contains($0.0) }) { return role.1 }
        if let said, wants[said]! >= 1 { return say(said) }
        return String(localized: "Fits your colors")
    }
}
