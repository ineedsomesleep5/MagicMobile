import Foundation

/// Commander Draft pack by pack, a port of the web's core/draft/packDraft.ts (Caleb, 2026-12-03): 13 packs each. Pack 1
/// holds six commanders and you keep one. Packs 2–13 are boosters: you choose one of three themed boosters (or roll for
/// one), it opens with 12 cards in your commander's colours, and you keep 5. That is 60 picks; the deck is the commander
/// and 59 or more cards in the engine's "draft" format (CommanderDraft has the deck rules and the builder). Nobody passes
/// packs, so a seat's packs come from the seed and its seat number alone.
///
/// Every random choice comes from mulberry32 seeded by `mixSeed(seed, seat, pack, salt)`, with the same wrapping
/// multiplies as the web, and every sort breaks ties by UTF-16 code units as JavaScript does, so a seed makes the same
/// packs on both platforms (PackDraftTests pins the web's vectors).
enum PackDraft {
    static let packs = 13
    static let commanderChoices = 6
    static let boosterSize = 12
    static let keep = 5
    static let offers = 3

    typealias Catalogue = NativeDeckMetadataCatalogue
    typealias Card = NativeDeckMetadataCatalogue.Card

    // MARK: House rules and themes

    /// Strategies a table can leave out of every pack (the lobby's house rules).
    enum HouseRule: String, CaseIterable, Codable, Identifiable {
        case landDestruction, stax, extraTurns, combos, theft, chaos

        var id: String { rawValue }
        var title: String {
            switch self {
            case .landDestruction: return String(localized: "Mass land destruction")
            case .stax: return String(localized: "Stax & prison")
            case .extraTurns: return String(localized: "Extra turns")
            case .combos: return String(localized: "Two-card combos")
            case .theft: return String(localized: "Theft")
            case .chaos: return String(localized: "Chaos")
            }
        }
    }

    /// A booster's theme, in the order offers are drawn from.
    enum Theme: String, CaseIterable, Codable, Identifiable {
        case creatures, interaction, ramp, cardDraw, voltron, graveyard, spells, artifacts, lands, everything

        var id: String { rawValue }
        var title: String {
            switch self {
            case .creatures: return String(localized: "Creatures")
            case .interaction: return String(localized: "Interaction")
            case .ramp: return String(localized: "Ramp")
            case .cardDraw: return String(localized: "Card Draw")
            case .voltron: return String(localized: "Voltron")
            case .graveyard: return String(localized: "Graveyard")
            case .spells: return String(localized: "Spells")
            case .artifacts: return String(localized: "Artifacts")
            case .lands: return String(localized: "Lands")
            case .everything: return String(localized: "A Bit of Everything")
            }
        }
        /// What is in the booster, for a player who doesn't know the name.
        var line: String {
            switch self {
            case .creatures: return String(localized: "Attackers and blockers")
            case .interaction: return String(localized: "Removal, wipes and counters")
            case .ramp: return String(localized: "More mana, sooner")
            case .cardDraw: return String(localized: "Keep your hand full")
            case .voltron: return String(localized: "Arm one big attacker")
            case .graveyard: return String(localized: "Bring back the dead")
            case .spells: return String(localized: "Instants and sorceries")
            case .artifacts: return String(localized: "Machines and equipment")
            case .lands: return String(localized: "Better lands")
            case .everything: return String(localized: "Any kind of card")
            }
        }
    }

    /// How the app's decks rate a card: gold for the most played 6%, blue for the next 19% (the reveal's glow).
    enum Tier: Equatable { case gold, blue, plain }

    /// Two-card combo pieces the house rule leaves out (the well-known ones; the oracle text can't tell).
    static let comboPieces: Set<String> = [
        "Thassa's Oracle", "Demonic Consultation", "Tainted Pact", "Laboratory Maniac", "Jace, Wielder of Mysteries", "Dramatic Reversal",
        "Isochron Scepter", "Kiki-Jiki, Mirror Breaker", "Splinter Twin", "Pestermite", "Deceiver Exarch", "Zealous Conscripts",
        "Exquisite Blood", "Sanguine Bond", "Vito, Thorn of the Dusk Rose", "Basalt Monolith", "Rings of Brighthearth", "Power Artifact",
        "Heliod, Sun-Crowned", "Walking Ballista", "Mikaeus, the Unhallowed", "Triskelion", "Food Chain", "Dualcaster Mage", "Twinflame",
        "Ghostly Flicker", "Dockside Extortionist", "Temur Sabertooth", "Niv-Mizzet, Parun", "Curiosity", "Ophidian Eye", "Tandem Lookout",
        "Worldgorger Dragon", "Animate Dead", "Necrotic Ooze", "Devoted Druid", "Vizier of Remedies", "Underworld Breach", "Brain Freeze",
        "Grim Monolith", "Auriok Salvagers", "Lion's Eye Diamond", "Mindcrank", "Bloodchief Ascension", "Nim Deathmantle", "Ashnod's Altar",
        "Altar of Dementia", "Gravecrawler", "Phyrexian Altar", "Painter's Servant", "Grindstone", "Knowledge Pool", "Teferi, Mage of Zhalfir",
    ]
    static let staxPieces: Set<String> = [
        "Winter Orb", "Static Orb", "Rule of Law", "Deafening Silence", "Archon of Emeria", "Drannith Magistrate", "Grand Abolisher",
        "Smokestack", "Tangle Wire", "Sphere of Resistance", "Thalia, Guardian of Thraben", "Trinisphere", "Blood Moon", "Back to Basics",
        "Stasis", "Hokori, Dust Drinker", "Root Maze", "Kismet", "Thorn of Amethyst", "Lodestone Golem", "Aven Mindcensor", "Linvala, Keeper of Silence",
        "Collector Ouphe", "Stony Silence", "Null Rod", "Cursed Totem", "Torpor Orb", "Hushwing Gryff", "Narset, Parter of Veils", "Notion Thief",
        "Opposition", "Armageddon", "Contamination", "Magus of the Moon", "Ruination", "Overburden", "Mana Breach", "Archon of Valor's Reach",
    ]
    static let landDestruction: Set<String> = [
        "Armageddon", "Ravages of War", "Jokulhaups", "Obliterate", "Decree of Annihilation", "Ruination", "Catastrophe", "Impending Disaster",
        "Wildfire", "Sunder", "Destructive Force", "Worldfire", "Apocalypse", "Devastation", "Upheaval", "Boom // Bust", "Keldon Firebombers",
        "Burning of Xinye", "Flashfires", "Tsunami", "Acid Rain", "Boil", "Thoughts of Ruin", "Global Ruin", "Wake of Destruction", "Epicenter",
    ]

    /// The web's `/pattern/i.test(text ?? "")`.
    private static func has(_ text: String?, _ pattern: String, caseInsensitive: Bool = true) -> Bool {
        (text ?? "").range(of: pattern, options: caseInsensitive ? [.regularExpression, .caseInsensitive] : .regularExpression) != nil
    }

    /// Whether a house rule leaves the card out of every pack.
    static func leftOut(_ card: Card, _ rule: HouseRule) -> Bool {
        let text = card.oracleText
        switch rule {
        case .landDestruction:
            return landDestruction.contains(card.name)
                || has(text, #"destroy all (nonbasic )?lands|destroy all permanents|sacrifices? (all|each) lands|each player sacrifices [^.]*lands|exile all lands"#)
        case .stax:
            return staxPieces.contains(card.name)
                || has(text, #"can't cast more than one spell|don't untap during|doesn't untap during (its|their) controller|spells cost \{\d\} more|nonbasic lands are mountains|players can't search"#)
        case .extraTurns: return has(text, "extra turn")
        case .combos: return comboPieces.contains(card.name)
        case .theft: return has(text, "gain control of|exchange control")
        case .chaos: return has(text, #"at random|flip a coin|flips? a coin|roll a (six-sided die|d\d+|die)|planar die"#)
        }
    }

    static func themeFits(_ card: Card, _ theme: Theme) -> Bool {
        let types = card.types ?? []
        switch theme {
        case .creatures: return types.contains("CREATURE")
        case .interaction: return card.roles.contains("interaction") || card.roles.contains("boardWipe")
        case .ramp: return card.roles.contains("ramp") && !types.contains("LAND")
        case .cardDraw: return card.roles.contains("cardFlow")
        case .voltron: return has(card.typeLine, #"\b(Equipment|Aura)\b"#, caseInsensitive: false) || card.roles.contains("protection")
        case .graveyard: return card.roles.contains("recursion") || card.roles.contains("graveyardHate") || has(card.oracleText, "graveyard")
        case .spells: return types.contains("INSTANT") || types.contains("SORCERY")
        case .artifacts: return types.contains("ARTIFACT")
        case .lands: return types.contains("LAND")
        case .everything: return true
        }
    }

    // MARK: Pool

    /// The cards packs are made from, after the house rules, and how highly the app's decks rate each.
    struct Pool {
        let commanders: [String]
        let cards: [String]
        let played: [String: Int]
        let gold: Set<String>
        let blue: Set<String>
        let rules: [HouseRule]
        /// Every pool card's catalogue entry, looked up once (the packs read them on every step).
        let entries: [String: Card]
        /// The cards in order with their colours and themes, read once: every pack of every drafter goes through all of them.
        let sheet: [Row]

        func tier(_ name: String) -> Tier { gold.contains(name) ? .gold : blue.contains(name) ? .blue : .plain }
        func score(_ name: String) -> Int { played[name] ?? 0 }
    }

    struct Row {
        let name: String
        let colors: UInt8
        /// One bit for each of `Theme.allCases`.
        let themes: UInt16

        init(_ card: Card, name: String) {
            self.name = name
            colors = PackDraft.colors(card.colorIdentity ?? ["?"])
            themes = Theme.allCases.enumerated().reduce(0) { PackDraft.themeFits(card, $1.element) ? $0 | 1 << UInt16($1.offset) : $0 }
        }

        func fits(_ theme: Theme) -> Bool { themes & Self.bits[theme]! != 0 }
        private static let bits = Dictionary(uniqueKeysWithValues: Theme.allCases.enumerated().map { ($1, UInt16(1) << UInt16($0)) })
    }

    /// A bit for each colour; one no commander has for anything else.
    private static func colors(_ identity: [String]) -> UInt8 {
        identity.reduce(0) { $0 | (["W": 1, "U": 2, "B": 4, "R": 8, "G": 16][$1] ?? 128) }
    }

    /// JavaScript's `a < b` on strings: UTF-16 code units.
    static func codeUnitsBefore(_ a: String, _ b: String) -> Bool { a.utf16.lexicographicallyPrecedes(b.utf16) }

    /// Most played first, then name in code-unit order (JavaScript's `played(b) - played(a) || (a < b ? -1 : 1)`).
    private static func byScore(_ played: [String: Int]) -> (String, String) -> Bool {
        { a, b in
            let (sa, sb) = (played[a] ?? 0, played[b] ?? 0)
            return sa != sb ? sa > sb : codeUnitsBefore(a, b)
        }
    }

    /// Gold and blue by rank: the most played 6%, then up to 25%.
    private static func tiers(_ names: [String], _ played: [String: Int]) -> (gold: ArraySlice<String>, blue: ArraySlice<String>) {
        let ranked = names.sorted(by: byScore(played))
        let gold = Int(floor(Double(ranked.count) * 0.06)), blue = Int(floor(Double(ranked.count) * 0.25))
        return (ranked[0..<gold], ranked[gold..<blue])
    }

    static func pool(_ base: CommanderDraft.Pool, catalogue: Catalogue, rules: [HouseRule]) -> Pool {
        var entries: [String: Card] = [:]
        func kept(_ name: String) -> Bool {
            guard let card = catalogue.card(named: name), !rules.contains(where: { leftOut(card, $0) }) else { return false }
            entries[name] = card
            return true
        }
        let commanders = base.commanders.filter(kept)
        let cards = base.cards.filter(kept)
        let a = tiers(cards, base.played), b = tiers(commanders, base.played)
        return Pool(commanders: commanders, cards: cards, played: base.played, gold: Set(a.gold).union(b.gold),
                    blue: Set(a.blue).union(b.blue), rules: rules, entries: entries, sheet: cards.compactMap { name in entries[name].map { Row($0, name: name) } })
    }

    // MARK: Seeds

    /// One seed per seat, pack and use: the web's `Math.imul` mixes as wrapping 32-bit multiplies.
    static func mixSeed(_ seed: Int, _ seat: Int, _ pack: Int, _ salt: Int) -> Int {
        var h = UInt32(truncatingIfNeeded: seed) ^ (UInt32(truncatingIfNeeded: seat + 1) &* 0x9e37_79b1)
        h ^= UInt32(truncatingIfNeeded: pack + 1) &* 0x85eb_ca6b
        h ^= UInt32(truncatingIfNeeded: salt + 1) &* 0xc2b2_ae35
        h ^= h >> 16
        return Int(h &* 0x7feb_352d)
    }

    static func random(_ seed: Int) -> () -> Double { CommanderDraft.seededRandom(seed) }

    /// Fisher–Yates with mulberry32: the same order on every platform.
    static func shuffled<T>(_ items: [T], _ random: () -> Double) -> [T] {
        var out = items
        var i = out.count - 1
        while i > 0 {
            let j = Int(floor(random() * Double(i + 1)))
            out.swapAt(i, j)
            i -= 1
        }
        return out
    }

    // MARK: Drafting

    /// A booster's choice: one of the offered themes, or a roll for a random one with a gold card in it.
    enum Choice: Hashable, Codable {
        case theme(Theme)
        case roll

        var raw: String { if case .theme(let theme) = self { return theme.rawValue } else { return "roll" } }
        init?(raw: String) {
            if raw == "roll" { self = .roll } else if let theme = Theme(rawValue: raw) { self = .theme(theme) } else { return nil }
        }
        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            guard let choice = Choice(raw: raw) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown booster \(raw)"))
            }
            self = choice
        }
        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(raw)
        }
    }

    /// One thing the player did, as the web keeps it: `{kind: "commander", name}`, `{kind: "booster", choice}` or
    /// `{kind: "keep", names}`. A draft is its seed, its seat and these.
    enum Step: Equatable, Codable {
        case commander(String)
        case booster(Choice)
        case keep([String])

        private enum Keys: String, CodingKey { case kind, name, choice, names }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: Keys.self)
            switch try container.decode(String.self, forKey: .kind) {
            case "commander": self = .commander(try container.decode(String.self, forKey: .name))
            case "booster": self = .booster(try container.decode(Choice.self, forKey: .choice))
            case "keep": self = .keep(try container.decode([String].self, forKey: .names))
            case let kind: throw DecodingError.dataCorruptedError(forKey: .kind, in: container, debugDescription: "Unknown step \(kind)")
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: Keys.self)
            switch self {
            case .commander(let name): try container.encode("commander", forKey: .kind); try container.encode(name, forKey: .name)
            case .booster(let choice): try container.encode("booster", forKey: .kind); try container.encode(choice, forKey: .choice)
            case .keep(let names): try container.encode("keep", forKey: .kind); try container.encode(names, forKey: .names)
            }
        }
    }

    /// The booster a pack opened: its theme and 12 cards, best last.
    struct Opened: Equatable {
        let theme: Theme
        let rolled: Bool
        let cards: [String]
    }

    struct State: Equatable {
        let seed: Int
        let seat: Int
        /// Pack 1's six commanders.
        let commanderPack: [String]
        var commander: String?
        /// 1 is the commander pack; `packs + 1` once the draft is over.
        var pack: Int
        /// The booster themes on offer for this pack, before one is chosen.
        var offers: [Theme]?
        var opened: Opened?
        /// Kept cards (the commander apart), in pick order.
        var picks: [String]
        var steps: [Step]
        /// How many cards each booster your games earned keeps, opened after the thirteen (DraftShelf).
        var earned: [Int] = []

        var isOver: Bool { pack > PackDraft.packs + earned.count }
        /// A booster a game earned, after the draft itself.
        var isEarned: Bool { pack > PackDraft.packs && !isOver }
        /// What this pack asks for.
        var stage: Stage { isOver ? .done : pack == 1 ? .commander : opened != nil ? .keep : .booster }
        /// How many to keep from the open booster (fewer only when a booster came up short).
        var keepCount: Int { min(isEarned ? earned[pack - PackDraft.packs - 1] : PackDraft.keep, opened?.cards.count ?? 0) }
        /// Your commander first, then everything kept: what buildDeck takes.
        var drafted: [String] { (commander.map { [$0] } ?? []) + picks }
    }

    enum Stage: Equatable { case commander, booster, keep, done }

    struct StepError: LocalizedError {
        let errorDescription: String?
    }

    /// Pack 1: six commanders, as many colour identities as the pool allows.
    static func commanderPack(_ pool: Pool, catalogue: Catalogue, seed: Int, seat: Int) -> [String] {
        let order = shuffled(pool.commanders, random(mixSeed(seed, seat, 1, 0)))
        var out: [String] = []
        var identities = Set<String>()
        for name in order {
            if out.count >= commanderChoices { break }
            let key = (card(name, pool, catalogue)?.colorIdentity ?? []).joined()
            if identities.contains(key) { continue }
            identities.insert(key)
            out.append(name)
        }
        for name in order where out.count < commanderChoices && !out.contains(name) { out.append(name) }
        return out
    }

    static func start(_ pool: Pool, catalogue: Catalogue, seed: Int, seat: Int, earned: [Int] = []) -> State {
        State(seed: seed, seat: seat, commanderPack: commanderPack(pool, catalogue: catalogue, seed: seed, seat: seat), commander: nil,
              pack: 1, offers: nil, opened: nil, picks: [], steps: [], earned: earned)
    }

    private static func card(_ name: String, _ pool: Pool, _ catalogue: Catalogue) -> Card? {
        pool.entries[name] ?? catalogue.card(named: name)
    }

    /// Cards a booster can hold for this commander: in its colours and not kept yet (copies come only by choice).
    private static func eligible(_ state: State, _ pool: Pool, _ catalogue: Catalogue) -> [Row] {
        let identity = colors(state.commander.flatMap { card($0, pool, catalogue) }?.colorIdentity ?? []) & 31
        let kept = Set(state.picks)
        return pool.sheet.filter { $0.colors & ~identity == 0 && !kept.contains($0.name) }
    }

    /// The themes this pack offers: three with a full booster's worth of cards, drawn from the seed.
    static func boosterOffers(_ state: State, _ pool: Pool, _ catalogue: Catalogue) -> [Theme] {
        let cards = eligible(state, pool, catalogue)
        let open = Theme.allCases.filter { theme in theme != .everything && cards.filter { $0.fits(theme) }.count >= boosterSize }
        let offered = Array(shuffled(open, random(mixSeed(state.seed, state.seat, state.pack, 1))).prefix(offers))
        return offered.count < offers ? offered + [.everything] : offered
    }

    /// A booster: 12 cards in the commander's colours, eight of them on its theme. One slot leans gold, two blue; a rolled
    /// booster's best slot is always gold. Shown plain first and the best card last.
    static func openBoosterCards(_ state: State, _ pool: Pool, _ catalogue: Catalogue, choice: Choice) -> (theme: Theme, cards: [String]) {
        let next = random(mixSeed(state.seed, state.seat, state.pack, choice == .roll ? 3 : 2))
        let cards = eligible(state, pool, catalogue)
        let theme: Theme
        switch choice {
        case .roll:
            let open = Theme.allCases.filter { theme in cards.filter { $0.fits(theme) }.count >= boosterSize }
            // The web reads `open[floor(random() * open.length)] ?? "everything"`: the number is drawn either way.
            let roll = next()
            theme = open.isEmpty ? .everything : open[Int(floor(roll * Double(open.count)))]
        case .theme(let chosen):
            theme = chosen
        }
        let themed = cards.filter { $0.fits(theme) }.map(\.name)
        let any = cards.map(\.name)
        var chosen: [String] = []
        // Shuffles even when nothing is needed, as the web does, so the draws after it stay the same.
        @discardableResult
        func draw(_ from: [String], _ n: Int) -> Int {
            var n = n
            for name in shuffled(from.filter { !chosen.contains($0) }, next) {
                if n <= 0 { break }
                chosen.append(name)
                n -= 1
            }
            return n
        }
        func golds(_ from: [String]) -> [String] { from.filter(pool.gold.contains) }
        func blues(_ from: [String]) -> [String] { from.filter(pool.blue.contains) }
        if choice == .roll {
            if draw(golds(themed), 1) > 0 { draw(golds(any), 1) }
        } else if draw(golds(themed), 1) > 0 {
            draw(blues(themed), 1)
        }
        draw(blues(themed), 2)
        draw(themed, 8 - chosen.count)
        draw(any, boosterSize - chosen.count)
        func rank(_ name: String) -> Int { pool.gold.contains(name) ? 2 : pool.blue.contains(name) ? 1 : 0 }
        // Stable: equal ranks keep their drawn order.
        let ordered = chosen.enumerated().sorted { a, b in
            let (ra, rb) = (rank(a.element), rank(b.element))
            return ra != rb ? ra < rb : a.offset < b.offset
        }.map(\.element)
        return (theme, ordered)
    }

    static func chooseCommander(_ state: State, _ name: String, _ pool: Pool, _ catalogue: Catalogue) throws -> State {
        guard state.stage == .commander, state.commanderPack.contains(name) else {
            throw StepError(errorDescription: String(localized: "Choose one of the six commanders"))
        }
        var next = state
        next.commander = name
        next.pack = 2
        next.steps.append(.commander(name))
        next.offers = boosterOffers(next, pool, catalogue)
        return next
    }

    static func openBooster(_ state: State, _ choice: Choice, _ pool: Pool, _ catalogue: Catalogue) throws -> State {
        guard state.stage == .booster else { throw StepError(errorDescription: String(localized: "Choose one of the boosters")) }
        if case .theme(let theme) = choice, !(state.offers ?? []).contains(theme) {
            throw StepError(errorDescription: String(localized: "Choose one of the boosters"))
        }
        let (theme, cards) = openBoosterCards(state, pool, catalogue, choice: choice)
        var next = state
        next.opened = Opened(theme: theme, rolled: choice == .roll, cards: cards)
        next.steps.append(.booster(choice))
        return next
    }

    static func keepCards(_ state: State, _ names: [String], _ pool: Pool, _ catalogue: Catalogue) throws -> State {
        let need = state.keepCount
        guard state.stage == .keep, names.count == need, Set(names).count == need, let opened = state.opened,
              names.allSatisfy(opened.cards.contains) else {
            throw StepError(errorDescription: String(localized: "Keep \(need) cards"))
        }
        var next = state
        next.opened = nil
        next.offers = nil
        next.picks += names
        next.pack += 1
        next.steps.append(.keep(names))
        if !next.isOver { next.offers = boosterOffers(next, pool, catalogue) }
        return next
    }

    static func apply(_ step: Step, to state: State, _ pool: Pool, _ catalogue: Catalogue) throws -> State {
        switch step {
        case .commander(let name): return try chooseCommander(state, name, pool, catalogue)
        case .booster(let choice): return try openBooster(state, choice, pool, catalogue)
        case .keep(let names): return try keepCards(state, names, pool, catalogue)
        }
    }

    /// Plays saved steps back; nil when one no longer fits (the cards changed since).
    static func replay(_ pool: Pool, catalogue: Catalogue, seed: Int, seat: Int, steps: [Step], earned: [Int] = []) -> State? {
        var state = start(pool, catalogue: catalogue, seed: seed, seat: seat, earned: earned)
        for step in steps {
            guard let next = try? apply(step, to: state, pool, catalogue) else { return nil }
            state = next
        }
        return state
    }

    /// The best cards to keep from the open booster: what a timer that runs out keeps for you.
    static func bestKeep(_ state: State, _ pool: Pool) -> [String] {
        Array((state.opened?.cards ?? []).sorted(by: byScore(pool.played)).prefix(state.keepCount))
    }

    static func bestCommander(_ state: State, _ pool: Pool) -> String? { state.commanderPack.sorted(by: byScore(pool.played)).first }

    /// One more step the way an AI drafter takes it: the most played commander, a booster from the seed, the five best.
    static func autoStep(_ state: State, _ pool: Pool, _ catalogue: Catalogue) throws -> State {
        switch state.stage {
        case .commander:
            return try chooseCommander(state, bestCommander(state, pool) ?? "", pool, catalogue)
        case .booster:
            let offered = state.offers ?? [.everything]
            let pick = Int(floor(random(mixSeed(state.seed, state.seat, state.pack, 4))() * Double(offered.count)))
            return try openBooster(state, .theme(offered[pick]), pool, catalogue)
        case .keep:
            return try keepCards(state, bestKeep(state, pool), pool, catalogue)
        case .done:
            return state
        }
    }

    /// An AI drafter's whole draft for its seat.
    static func aiDraft(_ pool: Pool, catalogue: Catalogue, seed: Int, seat: Int, earned: [Int] = []) throws -> State {
        var state = start(pool, catalogue: catalogue, seed: seed, seat: seat, earned: earned)
        while !state.isOver { state = try autoStep(state, pool, catalogue) }
        return state
    }

    // MARK: Saving

    /// The lobby's choices, kept between drafts.
    struct Options: Codable, Equatable {
        enum Format: String, Codable { case packs, classic }
        enum Lobby: String, Codable { case solo, `private`, `public` }
        var format = Format.packs
        var lobby = Lobby.solo
        var players = 2
        var aiFill = true
        var timer = true
        var rules: [HouseRule] = []
    }

    /// A drafted deck as it's kept (CommanderDraft.Deck itself isn't Codable).
    struct SavedDeck: Codable, Equatable {
        struct Basic: Codable, Equatable {
            var name: String
            var count: Int
        }
        var commander: String
        var cards: [String]
        var basics: [Basic]

        init(_ deck: CommanderDraft.Deck) {
            commander = deck.commander
            cards = deck.cards
            basics = deck.basics.map { Basic(name: $0.name, count: $0.count) }
        }

        var deck: CommanderDraft.Deck {
            CommanderDraft.Deck(commander: commander, cards: cards, basics: basics.map { .init(name: $0.name, count: $0.count) })
        }
    }

    /// A solo pack draft, kept as its settings and steps so a relaunch replays it (the web's `mm.web.draft.v2`).
    struct Saved: Codable, Equatable {
        var v = 2
        var seed: Int
        var seat = 0
        var players: Int
        var rules: [HouseRule]
        var timer: Bool
        var steps: [Step] = []
        var deck: SavedDeck?
        /// The deck's games and the boosters they earned (DraftShelf); absent in drafts from before 2026-12-31.
        var earned: [Int]? = nil
        var wins: Int? = nil
        var losses: Int? = nil
    }

    static let storageKey = "magicmobile.draft.packs.v2"
    static let optionsKey = "magicmobile.draft.options"

    static func loadSaved(_ defaults: UserDefaults = .standard) -> Saved? {
        guard let data = defaults.data(forKey: storageKey), let saved = try? JSONDecoder().decode(Saved.self, from: data),
              saved.v == 2, (2...4).contains(saved.players) else { return nil }
        return saved
    }

    static func save(_ saved: Saved?, _ defaults: UserDefaults = .standard) {
        if let saved, let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: storageKey) }
        else { defaults.removeObject(forKey: storageKey) }
    }

    static func loadOptions(_ defaults: UserDefaults = .standard) -> Options {
        defaults.data(forKey: optionsKey).flatMap { try? JSONDecoder().decode(Options.self, from: $0) } ?? Options()
    }

    static func saveOptions(_ options: Options, _ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(options) { defaults.set(data, forKey: optionsKey) }
    }

    /// A draft of either kind is under way: the Play panel's plaque reads Continue.
    static func anyDraftSaved(_ defaults: UserDefaults = .standard) -> Bool {
        loadSaved(defaults) != nil || defaults.data(forKey: shelfKey) != nil || CommanderDraft.loadSaved(defaults) != nil
    }

    /// The AI drafters at a solo table: a persona each, drafting seats 1, 2, 3 from the same seed.
    struct Rival: Equatable {
        let persona: AIPersona
        let state: State
    }

    static func rivals(_ pool: Pool, catalogue: Catalogue, seed: Int, players: Int, earned: [Int] = []) -> [Rival] {
        AIPersonas.personasFor(seed: seed, count: players - 1).enumerated().compactMap { index, persona in
            (try? aiDraft(pool, catalogue: catalogue, seed: seed, seat: index + 1, earned: earned)).map { Rival(persona: persona, state: $0) }
        }
    }
}
