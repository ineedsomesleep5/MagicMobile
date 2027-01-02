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
        /// Also scores the cards already in the deck.
        var held = false
        /// False ranks without combos (Fill, where the bracket has none).
        var combos = true
    }
    /// A card in the deck and up to three that do its job and suit the deck better.
    struct Upgrade: Identifiable { let card: Card; let better: [Card]; var id: String { card.name } }
    /// What the player asks the list for: every part must hold.
    struct Filter: Equatable {
        var text = "", costs: Set<Int> = [], colours: Set<String> = [], wants: [String] = [], fresh = false, gems = false
        var words: [String] { text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init) }
        /// How many parts are set, the typed words apart.
        var count: Int { costs.count + colours.count + wants.count + (fresh ? 1 : 0) + (gems ? 1 : 0) }
        var isEmpty: Bool { count == 0 && words.isEmpty }
    }
    /// "Hidden gems" are past this many places in the popularity order.
    private static let gemsAfter = 1500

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
    /// What a filled deck is made of (Fill to 100).
    private struct Template: Decodable { let lands: Int, special: [Int], least: [String: Int], most: [String: Int], five: Int, six: Int, basics: [String: String] }
    private static let jobs = ["ramp", "cardFlow", "interaction", "boardWipe"]
    private struct File: Decodable { let schemaVersion: Int, weights: [String: Double], reach: [String: Double], fresh: [Int], fill: Template, features: [Feature], cards: [Row] }

    private let features: [Feature], rows: [Row], place: [String: Int], usual: [Int]
    private let weights: [String: Double]
    /// Rows of cards first printed in the last six months.
    private let fresh: Set<Int>
    private let template: Template
    /// How much a card's colours hold its popularity down: -ln of the share of decks that could play it, by "WUBRG" letters.
    private let reach: [Double]
    private let combos: ComboIndex
    private let catalogue: NativeDeckMetadataCatalogue
    /// Each row's card, found once: a lookup by name for 15,000 cards is most of a ranking's time.
    private let cards: [Card?]

    init(data: Data, catalogue: NativeDeckMetadataCatalogue, combos: ComboIndex) throws {
        let file = try JSONDecoder().decode(File.self, from: data)
        guard file.schemaVersion == 2 else { throw DeckDataError(message: "Invalid deck-recommendations.json") }
        (features, rows, weights) = (file.features, file.cards, file.weights)
        (self.catalogue, self.combos) = (catalogue, combos)
        fresh = Set(file.fresh)
        template = file.fill
        place = Dictionary(file.cards.enumerated().map { (frontFace($1.name), $0) }, uniquingKeysWith: { $1 })
        var usual = Array(repeating: 0, count: file.features.count)
        for row in file.cards { for feature in row.features { usual[feature] += 1 } }
        self.usual = usual
        let cards = file.cards.map { catalogue.card(named: $0.name) }
        self.cards = cards
        reach = cards.map { card in file.reach["WUBRG".map(String.init).filter { card?.colorIdentity?.contains($0) == true }.joined()] ?? 0 }
    }

    private func row(_ name: String) -> Row? { place[frontFace(name)].map { rows[$0] } }
    private func identity(_ commanders: [String]) -> Set<String> { Set(commanders.flatMap { catalogue.card(named: $0)?.colorIdentity ?? [] }) }
    private func isLand(_ card: Card?) -> Bool { card?.types?.contains("LAND") == true }
    private func planFeatures(_ plan: [String]) -> [Int] { plan.compactMap { id in features.firstIndex { $0.id == id } } }

    /// The commander's own themes, most telling first: what its plans are made from. A community tag counts towards the
    /// score but has no name to show, so it is never a plan.
    func themes(_ commanders: [String]) -> [Theme] {
        Set(commanders.flatMap { row($0)?.lead?.themes ?? [] }).filter { !features[$0].label.isEmpty }
            .sorted { features[$0].rarity != features[$1].rarity ? features[$0].rarity > features[$1].rarity : $0 < $1 }
            .map { Theme(id: features[$0].id, label: features[$0].label) }
    }

    /// What the deck so far does more than most cards do, once it has ten nonland cards.
    private func lean(_ deck: [String]) -> (lifts: [Int: Double], played: Int) {
        let played = deck.compactMap { place[frontFace($0)] }.filter { !isLand(cards[$0]) }
        guard played.count >= 10 else { return ([:], 0) }
        var count: [Int: Int] = [:]
        for index in played { for feature in rows[index].features { count[feature, default: 0] += 1 } }
        let lifts = count.reduce(into: [Int: Double]()) { lifts, entry in
            let lift = log(Double(entry.value + 1) / (Double(played.count * usual[entry.key]) / Double(rows.count) + 1))
            if lift > 0.4 { lifts[entry.key] = lift }
        }
        return (lifts, played.count)
    }

    func recommend(_ input: Input) -> [Pick] {
        let identity = identity(input.commanders)
        var themes = Set(planFeatures(input.plan)), asks: [Int: Double] = [:]
        for name in input.commanders {
            guard let lead = row(name)?.lead else { continue }
            themes.formUnion(lead.themes)
            for ask in lead.asks { asks[ask.feature] = max(asks[ask.feature] ?? 0, ask.weight) }
        }
        let leads = Set(input.commanders.map(frontFace)), have = leads.union(input.deck.map(frontFace))
        let (lean, played) = lean(input.deck)
        // The fuller the deck, the more it speaks for itself: a deck may ignore what its commander usually does.
        let voice = 1 - (weights["handover"] ?? 0) * min(1, Double(played) / 60)
        var combo: [String: Double] = [:], near: [String: Double] = [:]
        for name in have.sorted() {
            let partners = combos.partners(name)
            if leads.contains(name) { for (other, value) in partners { combo[other, default: 0] += value }; continue }
            // A card in hundreds of combos says little about any one partner, so each deck card has one vote to share out.
            let votes = 1 + partners.sorted { $0.key < $1.key }.reduce(0) { $0 + $1.value }
            for (other, value) in partners { near[other, default: 0] += value / votes }
        }
        func weight(_ key: String) -> Double { weights[key] ?? 0 }
        let (themeWeight, enough, beyond) = (weight("theme"), weight("enough"), weight("beyond"))
        let (fixing, oneColour, tapped) = (weight("fixing"), weight("oneColour"), weight("tapped")), spare = weight("spare")
        let (comboWeight, deckCombo, deckWeight) = (weight("combo"), weight("deckCombo"), weight("deck"))
        // One flag per feature: a set lookup for every feature of every card would be the slow part.
        let isTheme = features.indices.map(themes.contains), asked = features.indices.map { asks[$0] ?? 0 }, leaning = features.indices.map { lean[$0] ?? 0 }
        var out: [Pick] = []
        for (index, row) in rows.enumerated() {
            guard let card = cards[index], let own = card.colorIdentity, own.allSatisfy(identity.contains) else { continue }
            let name = frontFace(row.name)
            if (have.contains(name) && !(input.held && !leads.contains(name))) || input.excluded.contains(row.name) || input.excluded.contains(name) { continue }
            var shared = 0.0, themed = 0, ask = 0.0, lift = 0.0
            for feature in row.features {
                let rarity = features[feature].rarity
                if rarity != 0 { themed += 1 }
                if isTheme[feature] { shared += rarity }
                ask += asked[feature]; lift += leaning[feature]
            }
            var score = (reach[index] - log(Double(index + 1))) * input.popular
            score += voice * (themeWeight * shared / Double(4 + themed).squareRoot() + min(ask, enough) + beyond * max(0, ask - enough))
            if isLand(card) {
                let land = row.land ?? ("", false), made = land.colours.filter { identity.contains(String($0)) }.count
                if !land.colours.isEmpty, made == 0 { score += oneColour }
                else if identity.count > 1 { score += made > 1 ? fixing * Double(made) / Double(identity.count) : oneColour }
                // A land for several colours is only a plain land in a deck of one.
                if identity.count == 1, land.colours.count > 1 { score += spare }
                if land.tapped { score += tapped }
            }
            if input.combos { score += voice * comboWeight * log1p(combo[name] ?? 0) + deckCombo * log1p(near[name] ?? 0) }
            if !lean.isEmpty { score += deckWeight * lift / Double(4 + row.features.count).squareRoot() }
            out.append(Pick(card: card, score: (score * 1e6).rounded() / 1e6))
        }
        return out.sorted { $0.score != $1.score ? $0.score > $1.score : $0.card.name.utf16.lexicographicallyPrecedes($1.card.name.utf16) }
    }

    /// Fill to 100: the rest of the deck (`input.deck` names every copy it holds). The cards are ranked once, from the
    /// commander and what the player chose: ranking again after each pick lets Fill learn from itself, and it runs away. They
    /// are taken best first inside the template: at least so many of each job, never too many, not too many costly ones, and
    /// within the bracket.
    func fill(_ input: Input, rules: BracketRules, bracket: CommanderBracket) -> [(name: String, quantity: Int)] {
        let basics = Set(template.basics.values).union(["Wastes"])
        var held = input.commanders + input.deck
        func landed(_ name: String) -> Bool { basics.contains(name) || isLand(catalogue.card(named: name)) }
        let own = identity(input.commanders), colours = ["W", "U", "B", "R", "G"].filter(own.contains)
        var have: [String: Int] = [:]
        func has(_ key: String) -> Int { have[key] ?? 0 }
        func count(_ name: String) {
            if landed(name) { have["lands", default: 0] += 1; if !basics.contains(name) { have["special", default: 0] += 1 }; return }
            guard let card = catalogue.card(named: name) else { return }
            for job in Self.jobs where card.roles.contains(job) { have[job, default: 0] += 1 }
            let mana = Double(card.manaValue ?? 0)
            if mana == 5 { have["five", default: 0] += 1 }
            if mana >= 6 { have["six", default: 0] += 1 }
        }
        input.deck.forEach(count)
        var wanted = Set(input.plan)
        for name in input.commanders {
            guard let lead = row(name)?.lead else { continue }
            for index in lead.themes + lead.asks.map(\.feature) { wanted.insert(features[index].id) }
        }
        let big = wanted.contains { id in id == "cheat" || ["stat:mv>=", "stat:cmv>=", "stat:pow>="].contains { id.hasPrefix($0) } }
        let walkers = wanted.contains("pw") || wanted.contains("is:PLANESWALKER")
        var asked = input
        (asked.popular, asked.held, asked.excluded) = (1, false, [])
        // Where the bracket has no two-card combos, a deck that chases longer ones isn't in its spirit either.
        asked.combos = rules.limits(bracket)?.combos ?? true
        let ranked = recommend(asked).map(\.card)
        var out: [(name: String, quantity: Int)] = []
        var stop = rules.blocked(at: bracket, given: rules.evaluate(cardNames: held), deck: held)
        func stopped(_ name: String) -> Bool { stop.contains(name) || stop.contains(frontFace(name)) }
        func take(_ name: String) {
            out.append((name, 1)); held.append(name); count(name)
            stop = rules.blocked(at: bracket, given: rules.evaluate(cardNames: held), deck: held)
        }
        var room = 100 - held.count, spells = room - max(0, template.lands - has("lands"))
        for card in ranked {
            if spells <= 0 { break }
            if landed(card.name) || stopped(card.name) || (card.types?.contains("PLANESWALKER") == true && !walkers) { continue }
            let jobs = Self.jobs.filter(card.roles.contains), mana = Double(card.manaValue ?? 0)
            let short = Self.jobs.filter { has($0) < template.least[$0] ?? 0 }
            let owed: Int = short.map { (job: String) -> Int in (template.least[job] ?? 0) - has(job) }.reduce(0, +)
            if spells <= owed, !jobs.contains(where: short.contains) { continue }
            if jobs.contains(where: { has($0) >= template.most[$0] ?? .max }) { continue }
            if !big, (mana >= 6 && has("six") >= template.six) || (mana == 5 && has("five") >= template.five) { continue }
            take(card.name); spells -= 1
        }
        room -= out.count
        for card in ranked {
            if room <= 0 || has("lands") >= template.lands || has("special") >= template.special[colours.count] { break }
            if landed(card.name), !basics.contains(card.name), !stopped(card.name) { take(card.name); room -= 1 }
        }
        guard room > 0 else { return out }
        guard !colours.isEmpty else { return out + [("Wastes", room)] }
        // The rest are basics, split by the coloured pips of every card in the deck; the largest remainders take what rounding left.
        let costs = held.map { catalogue.card(named: $0)?.manaCost ?? "" }
        let weight = colours.map { colour in max(1, costs.reduce(0) { $0 + $1.filter { String($0) == colour }.count }) }, total = weight.reduce(0, +)
        var counts = weight.map { room * $0 / total }
        let left: [Double] = weight.indices.map { (index: Int) -> Double in Double(room * weight[index]) / Double(total) - Double(counts[index]) }
        let order: [Int] = weight.indices.sorted { (a: Int, b: Int) -> Bool in left[a] != left[b] ? left[a] > left[b] : a < b }
        for index in 0..<(room - counts.reduce(0, +)) { counts[order[index % order.count]] += 1 }
        return out + zip(colours, counts).filter { $0.1 > 0 }.map { (template.basics[$0.0]!, $0.1) }
    }

    /// How much sharing a feature makes two cards alike.
    private func heft(_ feature: Int) -> Double {
        let known = features[feature]
        if known.rarity != 0 { return known.rarity }
        return known.id.hasPrefix("type:") || known.id.hasPrefix("is:") ? 0.8 : known.id.hasPrefix("kw:") ? 0.6 : 0
    }

    /// What a filter can ask for: every theme with a name, the commander's own first.
    func wants(_ commanders: [String]) -> [Theme] {
        let own = themes(commanders), known = Set(own.map(\.id))
        return own + features.filter { !$0.label.isEmpty && !$0.id.hasPrefix("stat:") && !known.contains($0.id) }.map { Theme(id: $0.id, label: $0.label) }
    }

    /// Where a card stands among all of them, the most played first.
    func standing(_ name: String) -> Int { place[frontFace(name)] ?? .max }

    /// Whether a card is what the player asked for. Typed words must all be in its name, type or text.
    func allows(_ card: Card, _ filter: Filter) -> Bool {
        let index = place[frontFace(card.name)]
        if !filter.costs.isEmpty, isLand(card) || !filter.costs.contains(min(7, Int(card.manaValue ?? 0))) { return false }
        let own = card.colorIdentity ?? []
        if !filter.colours.isEmpty, !filter.colours.contains(where: { $0 == "C" ? own.isEmpty : own.contains($0) }) { return false }
        if filter.fresh, !(index.map(fresh.contains) ?? false) { return false }
        if filter.gems, (index ?? 0) < Self.gemsAfter { return false }
        if !filter.wants.isEmpty {
            guard let index, planFeatures(filter.wants).allSatisfy(rows[index].features.contains) else { return false }
        }
        let words = filter.words
        guard !words.isEmpty else { return true }
        let all = "\(card.name) \(card.typeLine ?? "") \(card.oracleText ?? "")".lowercased()
        return words.allSatisfy(all.contains)
    }

    /// For each card in the deck, up to three that do the same job and suit this deck better, the clearest gain first: same
    /// first job, both creatures or neither, at most one mana dearer, and alike in what they do. Being played more is never
    /// enough by itself (Caleb, 2027-01-02: it swapped Master of Barbs out of an Ingris deck): the new card must suit the
    /// commander at least as well, do every job the old one does, and something it doesn't or for less mana.
    func upgrades(_ input: Input) -> [Upgrade] {
        var asked = input
        (asked.popular, asked.held, asked.excluded) = (1, true, [])
        let kept = Set((input.deck + input.commanders).map(frontFace)), (least, close) = (weights["swapGain"] ?? 0, weights["swapAlike"] ?? 1)
        func kind(_ card: Card) -> String { "\(Self.job(card))|\(card.types?.contains("CREATURE") == true)" }
        let bond = bond(input)
        func size(_ features: [Int]) -> Double { let size = features.reduce(0.0) { $0 + heft($1) * heft($1) }.squareRoot(); return size == 0 ? 1 : size }
        var score: [String: Pick] = [:], byKind: [String: [Pick]] = [:]
        for pick in recommend(asked) where !isLand(pick.card) {
            let name = frontFace(pick.card.name)
            score[name] = pick
            if !kept.contains(name), !input.excluded.contains(pick.card.name), !input.excluded.contains(name) { byKind[kind(pick.card), default: []].append(pick) }
        }
        var out: [(worth: Double, upgrade: Upgrade)] = []
        for name in Set(input.deck.map(frontFace)) {
            guard let old = score[name], let own = row(name)?.features else { continue }
            let mine = Set(own), length = size(own), cost = Double(old.card.manaValue ?? 0), jobs = Set(old.card.roles), coloured = Self.makesColours(old.card)
            var found: [(worth: Double, card: Card)] = []
            for pick in byKind[kind(old.card)] ?? [] {
                let gain = pick.score - old.score
                if gain < least { break } // best first, so nothing after this gains enough
                let price = Double(pick.card.manaValue ?? 0)
                guard price <= cost + 1, (bond[frontFace(pick.card.name)] ?? 0) >= (bond[name] ?? 0), jobs.isSubset(of: pick.card.roles),
                      !coloured || Self.makesColours(pick.card), let theirs = row(pick.card.name)?.features,
                      price < cost || theirs.contains(where: { features[$0].rarity != 0 && !mine.contains($0) }) else { continue }
                let alike = theirs.reduce(0.0) { $0 + (mine.contains($1) ? heft($1) * heft($1) : 0) } / length / size(theirs)
                if alike >= close { found.append(((gain * alike * 1e6).rounded() / 1e6, pick.card)) }
            }
            found.sort { $0.worth != $1.worth ? $0.worth > $1.worth : $0.card.name.utf16.lexicographicallyPrecedes($1.card.name.utf16) }
            if let best = found.first { out.append((best.worth, Upgrade(card: old.card, better: found.prefix(3).map(\.card)))) }
        }
        return out.sorted { $0.worth != $1.worth ? $0.worth > $1.worth : $0.upgrade.card.name.utf16.lexicographicallyPrecedes($1.upgrade.card.name.utf16) }.map(\.upgrade)
    }

    /// How well each card suits the commander and the plan alone, whatever the deck holds and however many people play it.
    private func bond(_ input: Input) -> [String: Double] {
        var alone = input
        (alone.deck, alone.popular, alone.held, alone.excluded) = ([], 0, false, [])
        return Dictionary(recommend(alone).map { (frontFace($0.card.name), $0.score) }, uniquingKeysWith: { first, _ in first })
    }

    /// A card's first job; a tutor finds cards.
    private static func job(_ card: Card) -> String {
        roleReasons.first { card.roles.contains($0.0) }?.0 ?? (card.roles.contains("tutor") ? "cardFlow" : "")
    }

    /// Mana in colours is never given up for mana without.
    private static func makesColours(_ card: Card) -> Bool {
        card.roles.contains("ramp") && (card.oracleText ?? "").range(of: #"\badds? [^.]*(?:\{[WUBRG]\}|any (?:one )?color|any type)"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Swaps that take the deck up to `bracket` (Caleb, 2026-12-30: "if you wanted to take the deck to a bracket 3"): the Game
    /// Changers this commander wants most, as many as the bracket still has room for, each for the deck's weakest card
    /// with the same job. Only a deck on its way up (`climbing`) also gives up its weakest helper, and never a card with no
    /// job but its own, which is what the deck is about: in a deck that is where
    /// it should be, a tutor never takes the place of a card that does something else. Weak is what suits the commander and the
    /// deck least, never what few people play. `input.excluded` already leaves out what the bracket forbids. Further
    /// Game Changers with a slot's job are its other choices.
    func stepUp(_ input: Input, rules: BracketRules, bracket: CommanderBracket, climbing: Bool = true) -> [Upgrade] {
        guard let limits = rules.limits(bracket), limits.maxGameChangers != 0 else { return [] }
        let held = rules.evaluate(cardNames: input.deck + input.commanders).gameChangers
        let room = min(6, (limits.maxGameChangers ?? held.count + 6) - held.count)
        guard room > 0 else { return [] }
        var asked = input
        (asked.popular, asked.held, asked.excluded) = (1, true, [])
        let kept = Set((input.deck + input.commanders).map(frontFace)), game = rules.gameChangers
        func job(_ card: Card) -> String { isLand(card) ? "land" : Self.job(card) }
        let ranked = recommend(asked)
        let wanted = ranked.prefix(400).map(\.card).filter {
            let name = frontFace($0.name)
            return game.contains(name) && !kept.contains(name) && !input.excluded.contains(name) && !input.excluded.contains($0.name)
        }
        // The deck's own cards, weakest first. A card everyone plays (a Craterhoof scores low where nothing asks for it) goes
        // last, and a Game Changer it already runs stays.
        let bond = bond(input)
        asked.popular = 0
        let own = recommend(asked).map { ($0.card, $0.score + (bond[frontFace($0.card.name)] ?? 0)) }.sorted { $0.1 < $1.1 }.map(\.0)
            .filter { kept.contains(frontFace($0.name)) && !game.contains(frontFace($0.name)) && !isLand($0) }
        func known(_ card: Card) -> Int { place[frontFace(card.name)] ?? .max }
        func staple(_ card: Card) -> Bool { known(card) < Self.gemsAfter }
        var weak = own.filter { !staple($0) } + own.filter { staple($0) && known($0) >= 400 } + own.filter { known($0) < 400 }
        var out: [Upgrade] = [], jobs: [String] = []
        for card in wanted {
            let work = job(card)
            if out.count < room {
                let basic = work == "land" ? input.deck.first(where: NativeDeckDraft.basicLandNames.contains).flatMap { place[$0] }.map { cards[$0] } : nil
                let same = weak.filter { job($0) == work && known($0) >= 400 }
                guard let old = basic ?? (work.isEmpty ? nil : same.first { Set($0.roles).isSubset(of: card.roles) } ?? same.first) ?? (climbing ? weak.first { !job($0).isEmpty } : nil) else { continue }
                weak.removeAll { $0.name == old.name }
                out.append(Upgrade(card: old, better: [card])); jobs.append(work)
            } else if let slot = jobs.indices.first(where: { jobs[$0] == work && out[$0].better.count < 3 }) {
                out[slot] = Upgrade(card: out[slot].card, better: out[slot].better + [card])
            }
        }
        return out
    }

    /// Swaps that bring the deck down to `bracket`: each card it doesn't allow, for the best one with the same job that it does.
    func stepDown(_ input: Input, rules: BracketRules, bracket: CommanderBracket) -> [Upgrade] {
        let held = input.deck + input.commanders
        let over = rules.cardsOver(bracket, in: rules.evaluate(cardNames: held), keeping: Set(input.commanders.map(frontFace)))
        guard !over.isEmpty else { return [] }
        var asked = input
        // What the bracket forbids stays out even once the deck has room again: a card swapped out must not come back.
        (asked.popular, asked.excluded) = (1, input.excluded.union(over).union(rules.gameChangers).union(rules.fastMana).union(rules.massLandDenial).union(rules.extraTurns))
        func job(_ card: Card) -> String { isLand(card) ? "land" : Self.job(card) }
        var picks = recommend(asked).map(\.card)
        return over.compactMap { name in
            guard let index = place[frontFace(name)], let old = cards[index] else { return nil }
            let work = job(old)
            let better = Array((picks.lazy.filter { job($0) == work }).prefix(3))
            guard let first = better.first ?? picks.first(where: { !isLand($0) }) else { return nil }
            picks.removeAll { $0.name == first.name }
            return Upgrade(card: old, better: better.isEmpty ? [first] : better)
        }
    }

    /// The best cards for one theme of the plan: its cover.
    func showing(theme: String, _ input: Input) -> [Pick] {
        guard let feature = features.firstIndex(where: { $0.id == theme }) else { return [] }
        var input = input
        input.plan = [theme]; input.popular = 0.3
        return recommend(input).filter { pick in !isLand(pick.card) && row(pick.card.name)?.features.contains(feature) == true }
    }

    /// The plans to choose from, each with three cards of its own as its cover. The cover is an array before `used` grows:
    /// a lazy one still reads `used` while the set is being changed, and Swift stops the app (TestFlight 86, Ideas).
    func covers(_ input: Input) -> [(theme: Theme, cover: [String])] {
        var used = Set<String>()
        return themes(input.commanders).prefix(6).compactMap { theme in
            let cover = Array(showing(theme: theme.id, input).map(\.card.name).filter { !used.contains($0) }.prefix(3))
            guard cover.count == 3 else { return nil }
            used.formUnion(cover)
            return (theme, cover)
        }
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
            features[feature].label.isEmpty ? String(localized: "On theme: \(String(features[feature].id.dropFirst(5)))") : features[feature].label
        }
        if let said, wants[said]! >= 3 { return say(said) }
        if let role = Self.roleReasons.first(where: { card.roles.contains($0.0) }) { return role.1 }
        if let said, wants[said]! >= 1 { return say(said) }
        return String(localized: "Fits your colors")
    }
}
