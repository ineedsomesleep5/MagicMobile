import Foundation

/// Fill to 100 (the deck wizard; Caleb, 2026-12-01, after Manafold's): completes a deck from its commander with rules and
/// the app's own lists, no network and no outside ratings. A port of the web's `deckStudio/fill.ts`. Cards come from the
/// curated decks the app ships (the precons and the bracket AI decks, `AIDeckPool.all`), ranked by how many of them play
/// the card and by whether it shares the commander's plan; the catalogue's roles fill the template the Deck Helper uses
/// (docs/DECK_HELPER.md, a one-opponent table): 37 lands, 10 ramp, 10 card flow, 10 removal, 2 sweepers, the rest on plan.
/// Game Changers, mass land denial and extra turns are left out, so a filled deck stays Battlecruiser or below.
/// Checked by DeckFillTests.
enum DeckFill {
    enum Reason: String, Equatable { case ramp, cardFlow, interaction, boardWipe, plan, land, basic }
    struct Add: Equatable { let name: String; let quantity: Int; let reason: Reason }
    typealias Card = NativeDeckMetadataCatalogue.Card

    static let targets = (lands: 37, ramp: 10, cardFlow: 10, interaction: 10, boardWipe: 2)
    private static let roleOrder: [Reason] = [.ramp, .cardFlow, .interaction, .boardWipe]
    private static func target(_ role: Reason) -> Int {
        switch role {
        case .ramp: return targets.ramp
        case .cardFlow: return targets.cardFlow
        case .interaction: return targets.interaction
        case .boardWipe: return targets.boardWipe
        default: return 0
        }
    }
    private static let basicFor: [String: String] = ["W": "Plains", "U": "Island", "B": "Swamp", "R": "Mountain", "G": "Forest"]
    private static func regex(_ pattern: String, caseless: Bool = true) -> NSRegularExpression {
        // Compile-time constants, or an escaped creature type.
        try! NSRegularExpression(pattern: pattern, options: caseless ? [.caseInsensitive] : [])
    }
    private static func matches(_ expression: NSRegularExpression, _ text: String) -> Bool {
        expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
    /// Words a commander's text can share with a card's to say they want the same game.
    private static let themes: [(String, NSRegularExpression)] = [
        ("tokens", regex(#"\btokens?\b"#)), ("counters", regex(#"\+1/\+1 counters?|\bproliferate\b|counters? on"#)),
        ("life", regex(#"\bgain(s)? .*life|\blifelink\b"#)), ("sacrifice", regex(#"\bsacrifice\b"#)),
        ("graveyard", regex(#"\bgraveyard\b"#)), ("artifacts", regex(#"\bartifacts?\b"#)),
        ("enchantments", regex(#"\benchantments?\b"#)), ("spells", regex(#"\binstant or sorcery\b|\bnoncreature spell\b"#)),
        ("attack", regex(#"\battacks?\b"#)), ("draw", regex(#"\bdraws? (a|two|three|that many) cards?\b"#)),
        ("flying", regex(#"\bflying\b"#)), ("landfall", regex(#"\blandfall\b|\ba land enters\b"#)),
    ]
    private static let keywords = #"flying|vigilance|deathtouch|lifelink|haste|trample|reach|first strike|double strike|menace|hexproof|indestructible|defender|flash|partner|ward \S+"#
    private static let keywordLine = regex("^(\(keywords))(, (\(keywords)))*\\.?$")
    private static let namedTribe = regex(#"\b([A-Z][a-z]+)s you control\b"#, caseless: false)

    private static func section(_ raw: String) -> String { raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private static func isCommanderRow(_ row: NativeDeckRow) -> Bool {
        row.isPrimaryCommander || ["commander", "commanders"].contains(section(row.section))
    }
    private static func isMain(_ raw: String) -> Bool { ["main", "deck", ""].contains(section(raw)) }
    private static func isLand(_ card: Card?) -> Bool { card?.types?.contains("LAND") == true }
    private static func subtypes(_ card: Card) -> [String] {
        let parts = (card.typeLine ?? "").components(separatedBy: " — ")
        return parts.count > 1 ? parts[1].split(whereSeparator: \.isWhitespace).map(String.init) : []
    }

    /// How many cards the deck lacks to reach 100 (its commanders and main deck).
    static func room(_ draft: NativeDeckDraft) -> Int {
        100 - draft.rows.filter { isMain($0.section) || isCommanderRow($0) }.reduce(0) { $0 + $1.quantity }
    }

    /// What a filled deck leaves out: the cards that would lift it past Battlecruiser (CommanderBrackets).
    static func excluded(_ rules: BracketRules) -> Set<String> { rules.gameChangers.union(rules.massLandDenial).union(rules.extraTurns) }

    /// A new deck's first legendary creature leads it (web DeckStudio's catalogue shelf).
    static func leadsNewDeck(_ card: Card?, draft: NativeDeckDraft, section destination: String) -> Bool {
        guard let card, draft.rows.isEmpty, isMain(destination) else { return false }
        return DeckStudioCatalogueSearch.isCommanderCandidate(card)
    }

    struct Plan {
        var tribes: Set<String> = []
        var themes: Set<String> = []
        /// Each tribe as a word in rules text ("Goblin" or "Goblins").
        fileprivate var tribeWords: [NSRegularExpression] = []
    }

    /// The commander's creature types and the themes of its text: what "on plan" means for this deck.
    static func commanderPlan(_ commanders: [Card]) -> Plan {
        var plan = Plan()
        for card in commanders {
            if card.types?.contains("CREATURE") == true { plan.tribes.formUnion(subtypes(card)) }
            // Its own keywords ("Flying, vigilance, lifelink") describe the card, not the deck it wants.
            let text = (card.oracleText ?? "").components(separatedBy: "\n")
                .filter { !matches(keywordLine, $0.trimmingCharacters(in: .whitespaces)) }.joined(separator: "\n")
            for (theme, pattern) in themes where matches(pattern, text) { plan.themes.insert(theme) }
            // A commander that names a creature type ("Goblins you control") cares about it even when it isn't one.
            for match in namedTribe.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                if let range = Range(match.range(at: 1), in: text) { plan.tribes.insert(String(text[range])) }
            }
        }
        plan.tribeWords = plan.tribes.sorted().map { regex("\\b\(NSRegularExpression.escapedPattern(for: $0))s?\\b", caseless: false) }
        return plan
    }

    static func onPlan(_ card: Card, _ plan: Plan) -> Bool {
        if subtypes(card).contains(where: plan.tribes.contains) { return true }
        let text = card.oracleText ?? ""
        if plan.tribeWords.contains(where: { matches($0, text) }) { return true }
        return themes.contains { plan.themes.contains($0.0) && matches($0.1, text) }
    }

    /// A need the builder's Suggested row counts against the template (`targets`).
    enum Need: String, CaseIterable, Identifiable, Sendable {
        case lands, ramp, cardFlow, interaction, boardWipe
        var id: String { rawValue }
        var target: Int {
            switch self {
            case .lands: return targets.lands
            case .ramp: return targets.ramp
            case .cardFlow: return targets.cardFlow
            case .interaction: return targets.interaction
            case .boardWipe: return targets.boardWipe
            }
        }
    }

    /// The deck's lands and roles against the template: what the Suggested row's need chips show (web `deckNeeds`).
    static func needs(_ draft: NativeDeckDraft, catalogue: NativeDeckMetadataCatalogue) -> [(need: Need, have: Int, target: Int)] {
        var have: [Need: Int] = [:]
        for row in draft.rows where isMain(row.section) && !isCommanderRow(row) {
            let card = catalogue.card(named: row.cardName)
            if isLand(card) { have[.lands, default: 0] += row.quantity }
            for need in Need.allCases where need != .lands && card?.roles.contains(need.rawValue) == true { have[need, default: 0] += row.quantity }
        }
        return Need.allCases.map { ($0, have[$0] ?? 0, $0.target) }
    }

    /// Cards to suggest for a deck with a commander, best first: the same ranking Fill to 100 uses (played by the app's
    /// decks, on the commander's plan, not too costly), narrowed to one need when asked. Empty without a commander
    /// (web `suggestCards`).
    static func suggest(_ draft: NativeDeckDraft, catalogue: NativeDeckMetadataCatalogue, curated: [DeckList], excluded: Set<String>,
                        need: Need? = nil, limit: Int = 60) -> [Card] {
        let commanders = draft.rows.filter(isCommanderRow).compactMap { catalogue.card(named: $0.cardName) }
        guard !commanders.isEmpty else { return [] }
        let identity = Set(commanders.flatMap { $0.colorIdentity ?? [] })
        let inDeck = Set(draft.rows.map { catalogue.card(named: $0.cardName)?.name ?? $0.cardName })
        var played: [String: Int] = [:]
        var cards: [String: Card] = [:]
        for list in curated {
            for name in Set(list.entries.filter { isMain($0.section) }.map(\.cardName)) {
                guard let card = catalogue.card(named: name) else { continue }
                played[card.name, default: 0] += 1
                cards[card.name] = card
            }
        }
        let plan = commanderPlan(commanders)
        func wanted(_ card: Card) -> Bool {
            guard let need else { return !isLand(card) }
            return need == .lands ? isLand(card) : !isLand(card) && card.roles.contains(need.rawValue)
        }
        func isExcluded(_ name: String) -> Bool {
            excluded.contains(name) || name.components(separatedBy: " // ").first.map(excluded.contains) == true
        }
        let fitting = cards.values.filter { card in
            guard let colors = card.colorIdentity, card.types != nil else { return false }
            return colors.allSatisfy(identity.contains) && !inDeck.contains(card.name) && !isExcluded(card.name)
                && !NativeDeckDraft.basicLandNames.contains(card.name) && wanted(card)
        }
        let scored = fitting.map { card in
            (card, Double(played[card.name] ?? 0) + (onPlan(card, plan) ? 4 : 0) - max(0, (card.manaValue ?? 0) - 4) * 0.5)
        }
        return scored.sorted { a, b in
            if a.1 != b.1 { return a.1 > b.1 }
            return a.0.name.compare(b.0.name, locale: Locale(identifier: "en_US_POSIX")) == .orderedAscending
        }.prefix(limit).map(\.0)
    }

    /// The commanders the app's own decks lead with, most used first (a new deck's commander picker).
    static func leaders(_ curated: [DeckList], catalogue: NativeDeckMetadataCatalogue?) -> [String] {
        var seen: [String: Int] = [:]
        for list in curated {
            let names = (list.commander.map { [$0] } ?? []) + list.entries.filter { ["commander", "commanders"].contains(section($0.section)) }
            for name in Set(names.map { catalogue?.card(named: $0.cardName)?.name ?? $0.cardName }) { seen[name, default: 0] += 1 }
        }
        return seen.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }

    /// What to add so the deck reaches 100: nothing when it has no commander the catalogue knows or is already full.
    /// Cards already in the deck count toward every target, so a half-built deck keeps its own choices.
    static func fill(_ draft: NativeDeckDraft, catalogue: NativeDeckMetadataCatalogue, curated: [DeckList], excluded: Set<String>) -> [Add] {
        let commanderRows = draft.rows.filter(isCommanderRow)
        let commanders = commanderRows.compactMap { catalogue.card(named: $0.cardName) }
        guard !commanders.isEmpty else { return [] }
        let identity = Set(commanders.flatMap { $0.colorIdentity ?? [] })
        let mainRows = draft.rows.filter { isMain($0.section) && !isCommanderRow($0) }
        var room = 100 - (commanderRows + mainRows).reduce(0) { $0 + $1.quantity }
        guard room > 0 else { return [] }

        var inDeck = Set((commanderRows + mainRows).map { catalogue.card(named: $0.cardName)?.name ?? $0.cardName })
        var have: [Reason: Int] = [.land: 0, .ramp: 0, .cardFlow: 0, .interaction: 0, .boardWipe: 0]
        for row in mainRows {
            let card = catalogue.card(named: row.cardName)
            if isLand(card) { have[.land, default: 0] += row.quantity }
            for role in roleOrder where card?.roles.contains(role.rawValue) == true { have[role, default: 0] += row.quantity }
        }

        // How many curated decks play each card: the app's own measure of a proven card.
        var played: [String: Int] = [:]
        var cards: [String: Card] = [:]
        for list in curated {
            for name in Set(list.entries.filter { isMain($0.section) }.map(\.cardName)) {
                guard let card = catalogue.card(named: name) else { continue }
                played[card.name, default: 0] += 1
                cards[card.name] = card
            }
        }
        let plan = commanderPlan(commanders)
        func isExcluded(_ name: String) -> Bool {
            excluded.contains(name) || name.components(separatedBy: " // ").first.map(excluded.contains) == true
        }
        func fits(_ card: Card) -> Bool {
            guard let colors = card.colorIdentity, card.types != nil else { return false }
            return colors.allSatisfy(identity.contains) && !inDeck.contains(card.name) && !isExcluded(card.name)
                && !NativeDeckDraft.basicLandNames.contains(card.name) && !(card.typeLine ?? "").hasPrefix("Legendary Planeswalker")
        }
        var planned: [String: Bool] = [:]
        func isOnPlan(_ card: Card) -> Bool {
            if let known = planned[card.name] { return known }
            let value = onPlan(card, plan); planned[card.name] = value; return value
        }
        func score(_ card: Card) -> Double {
            Double(played[card.name] ?? 0) + (isOnPlan(card) ? 4 : 0) - max(0, (card.manaValue ?? 0) - 4) * 0.5
        }
        let scores = Dictionary(uniqueKeysWithValues: cards.values.map { ($0.name, score($0)) })
        let candidates = cards.values.filter(fits).sorted { a, b in
            let (sa, sb) = (scores[a.name]!, scores[b.name]!)
            if sa != sb { return sa > sb }
            return a.name.compare(b.name, locale: Locale(identifier: "en_US_POSIX")) == .orderedAscending
        }

        var adds: [Add] = []
        func take(_ card: Card, _ reason: Reason) {
            adds.append(Add(name: card.name, quantity: 1, reason: reason))
            inDeck.insert(card.name)
            room -= 1
            if isLand(card) { have[.land, default: 0] += 1 }
            for role in roleOrder where card.roles.contains(role.rawValue) { have[role, default: 0] += 1 }
        }
        func nonlandRoom() -> Int { room - max(0, targets.lands - have[.land]!) }

        // The template's short roles first, cheapest proven cards that fill them (on-plan ones win ties by score).
        for role in roleOrder {
            for card in candidates {
                if have[role]! >= target(role) || nonlandRoom() <= 0 { break }
                if !isLand(card), card.roles.contains(role.rawValue), !inDeck.contains(card.name) { take(card, role) }
            }
        }
        // Then the plan: what the commander wants, then the best proven cards left.
        for card in candidates {
            if nonlandRoom() <= 0 { break }
            if !isLand(card), !inDeck.contains(card.name), isOnPlan(card) { take(card, .plan) }
        }
        for card in candidates {
            if nonlandRoom() <= 0 { break }
            if !isLand(card), !inDeck.contains(card.name) { take(card, .plan) }
        }
        // Lands: up to a quarter of the slots as proven nonbasic lands in the colours (a mono-coloured deck takes fewer).
        let nonbasicCap = identity.count <= 1 ? 4 : 10
        for card in candidates {
            if room <= 0 || have[.land]! >= targets.lands || adds.filter({ $0.reason == .land }).count >= nonbasicCap { break }
            if isLand(card), !inDeck.contains(card.name) { take(card, .land) }
        }
        // The rest are basics, split by the coloured pips of every card in the deck.
        if room > 0 {
            var pips: [String: Int] = [:]
            let names = mainRows.map(\.cardName) + adds.map(\.name) + commanders.map(\.name)
            for name in names {
                for symbol in (catalogue.card(named: name)?.manaCost ?? "") where "WUBRG".contains(symbol) && identity.contains(String(symbol)) {
                    pips[String(symbol), default: 0] += 1
                }
            }
            let colours = ["W", "U", "B", "R", "G"].filter(identity.contains)
            if colours.isEmpty {
                adds.append(Add(name: "Wastes", quantity: room, reason: .basic))
            } else {
                let weight = colours.map { max(1, pips[$0] ?? 0) }
                let sum = weight.reduce(0, +)
                var counts = weight.map { room * $0 / sum }
                // Largest remainders take what rounding left.
                let order = weight.indices.map { (Double(room * weight[$0]) / Double(sum) - Double(counts[$0]), $0) }
                    .sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
                var left = room - counts.reduce(0, +), k = 0
                while left > 0 { counts[order[k % order.count].1] += 1; left -= 1; k += 1 }
                for (index, colour) in colours.enumerated() where counts[index] > 0 {
                    adds.append(Add(name: basicFor[colour]!, quantity: counts[index], reason: .basic))
                }
            }
        }
        return adds
    }

    /// The adds on the main deck, as one draft change (the editor's history makes it one Undo).
    static func apply(_ adds: [Add], to draft: inout NativeDeckDraft) throws {
        for add in adds { try DeckStudioEditorOperations.add(in: &draft, name: add.name, quantity: add.quantity, section: "deck") }
    }
}
