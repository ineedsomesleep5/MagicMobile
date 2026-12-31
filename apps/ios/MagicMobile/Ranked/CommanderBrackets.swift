import Foundation

/// Wizards' Commander Brackets, as updated on December 14, 2026. A decklist shows the lowest bracket a deck can be in; the
/// player's intent (1 vs 2, 4 vs 5) is their call. The card lists live in commander-brackets.json
/// (scripts/ranked/build_bracket_rules.py); Android reads the same file (CommanderBrackets.kt) and
/// parity/ranked-cases.json checks both.
enum CommanderBracket: Int, CaseIterable, Codable, Comparable, Identifiable, Sendable {
    case exhibition = 1, battlecruiser, clash, highPower, unlimited

    var id: Int { rawValue }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var name: String {
        switch self {
        case .exhibition: return String(localized: "Exhibition")
        case .battlecruiser: return String(localized: "Battlecruiser")
        case .clash: return String(localized: "Clash")
        case .highPower: return String(localized: "High-Power")
        case .unlimited: return String(localized: "Unlimited")
        }
    }

    /// "Bracket 3 · Clash"
    var title: String { String(localized: "Bracket \(rawValue) · \(name)") }

    /// Wizards' guide to how long a game lasts here.
    var blurb: String {
        switch self {
        case .exhibition: return String(localized: "About nine turns before anyone loses")
        case .battlecruiser: return String(localized: "About eight turns before anyone loses")
        case .clash: return String(localized: "About seven turns before anyone loses")
        case .highPower: return String(localized: "About five turns before anyone loses")
        case .unlimited: return String(localized: "Play to win, cEDH included")
        }
    }

    init(clamping value: Int) { self = CommanderBracket(rawValue: min(5, max(1, value))) ?? .battlecruiser }
}

/// What one bracket allows; nil is no limit.
struct BracketLimits: Equatable, Sendable, Decodable {
    let level: Int
    let maxGameChangers: Int?
    let maxFastMana: Int?
    let maxExtraTurns: Int?
    let combos: Bool
    let massLandDenial: Bool

    func allows(_ report: BracketReport) -> Bool {
        report.gameChangers.count <= maxGameChangers ?? .max && report.fastMana.count <= maxFastMana ?? .max
            && report.extraTurns.count <= maxExtraTurns ?? .max && (combos || report.combos.isEmpty)
            && (massLandDenial || report.massLandDenial.isEmpty)
    }
}

/// The card lists the bracket check reads.
struct BracketRules: Equatable, Sendable, Decodable {
    let brackets: [BracketLimits]
    let gameChangers: Set<String>
    /// The Game Changers that are Permanent Fast Mana.
    let fastMana: Set<String>
    let massLandDenial: Set<String>
    let extraTurns: Set<String>
    /// Two-card combos.
    let combos: [[String]]

    /// The bundled lists. A missing file (never in a shipped app) checks nothing rather than crashing.
    static let bundled: BracketRules = Bundle.main.url(forResource: "commander-brackets", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(BracketRules.self, from: $0) }
        ?? BracketRules(brackets: [], gameChangers: [], fastMana: [], massLandDenial: [], extraTurns: [], combos: [])

    func limits(_ bracket: CommanderBracket) -> BracketLimits? { brackets.first { $0.level == bracket.rawValue } }

    /// A card as the lists name it: double-faced and split cards are matched by their front face too.
    private func names(_ cards: [String]) -> Set<String> {
        var set = Set<String>()
        for card in cards {
            set.insert(card)
            if let front = card.components(separatedBy: " // ").first, front != card { set.insert(front) }
        }
        return set
    }

    func evaluate(cardNames: [String]) -> BracketReport {
        let cards = names(cardNames)
        var report = BracketReport(minimum: .battlecruiser, gameChangers: cards.intersection(gameChangers).sorted(),
                                   fastMana: cards.intersection(fastMana).sorted(), massLandDenial: cards.intersection(massLandDenial).sorted(),
                                   extraTurns: cards.intersection(extraTurns).sorted(), combos: combos.filter { cards.isSuperset(of: $0) })
        if let limits = brackets.first(where: { $0.level > 1 && $0.allows(report) }) { report.minimum = CommanderBracket(clamping: limits.level) }
        return report
    }

    /// The deck as played: commander plus main deck (sideboard and maybeboard stay out).
    func evaluate(_ deck: DeckList) -> BracketReport {
        let played = deck.entries.filter { $0.section == "deck" || $0.section == "commander" || $0.section == "main" }
        return evaluate(cardNames: (deck.commander.map { [$0.cardName] } ?? []) + played.map(\.cardName))
    }

    /// Cards that would push a deck holding `report` past `bracket`: what suggestions leave out.
    func blocked(at bracket: CommanderBracket, given report: BracketReport, deck: some Sequence<String>) -> Set<String> {
        guard let limits = limits(bracket) else { return [] }
        var out = Set<String>()
        if !limits.massLandDenial { out.formUnion(massLandDenial) }
        if let most = limits.maxGameChangers, report.gameChangers.count >= most { out.formUnion(gameChangers) }
        if let most = limits.maxFastMana, report.fastMana.count >= most { out.formUnion(fastMana) }
        if let most = limits.maxExtraTurns, report.extraTurns.count >= most { out.formUnion(extraTurns) }
        if !limits.combos {
            let have = names(Array(deck))
            for combo in combos {
                let missing = combo.filter { !have.contains($0) }
                if missing.count == 1 { out.insert(missing[0]) }
            }
        }
        return out
    }

    /// The fewest cards to take out so the deck fits `bracket`, never one of `keeping` (its commanders) unless a combo is
    /// made only of them.
    func cardsOver(_ bracket: CommanderBracket, in report: BracketReport, keeping: Set<String> = []) -> [String] {
        guard let limits = limits(bracket) else { return [] }
        var out: [String] = []
        func trim(_ cards: [String], to most: Int?) {
            guard let most else { return }
            let left = cards.filter { !out.contains($0) }
            out += left.filter { !keeping.contains($0) }.suffix(max(0, left.count - most))
        }
        if !limits.massLandDenial { trim(report.massLandDenial, to: 0) }
        trim(report.fastMana, to: limits.maxFastMana)
        if !limits.combos {
            for combo in report.combos where !combo.contains(where: out.contains) {
                if let card = combo.last(where: { !keeping.contains($0) }) { out.append(card) }
            }
        }
        trim(report.gameChangers, to: limits.maxGameChangers)
        trim(report.extraTurns, to: limits.maxExtraTurns)
        return out
    }
}

/// What a decklist shows about its bracket, with the cards behind it.
struct BracketReport: Equatable, Sendable {
    var minimum: CommanderBracket
    let gameChangers: [String]
    let fastMana: [String]
    let massLandDenial: [String]
    let extraTurns: [String]
    let combos: [[String]]

    /// One line per reason the deck sits above Battlecruiser, for the bracket sheet.
    var reasons: [String] {
        var lines: [String] = []
        if !gameChangers.isEmpty {
            lines.append(String(localized: "\(gameChangers.count) Game Changers: \(gameChangers.joined(separator: ", "))"))
        }
        if !fastMana.isEmpty { lines.append(String(localized: "Fast mana: \(fastMana.joined(separator: ", "))")) }
        if !massLandDenial.isEmpty {
            lines.append(String(localized: "Mass land denial: \(massLandDenial.joined(separator: ", "))"))
        }
        if extraTurns.count > 1 { lines.append(String(localized: "Extra turns: \(extraTurns.joined(separator: ", "))")) }
        for combo in combos { lines.append(String(localized: "Two-card combo: \(combo.joined(separator: " + "))")) }
        return lines
    }
}

/// The player's own label for a deck, kept per deck ID. It may raise the bracket (intent), or lower a
/// Battlecruiser list to Exhibition; never below what the list shows.
enum DeckBracketPreference {
    static let key = "magicmobile.ranked.deckBrackets"

    static func declared(_ deckID: String, in defaults: UserDefaults) -> CommanderBracket? {
        (defaults.dictionary(forKey: key)?[deckID] as? Int).flatMap(CommanderBracket.init(rawValue:))
    }

    static func setDeclared(_ bracket: CommanderBracket?, for deckID: String, in defaults: UserDefaults) {
        var all = defaults.dictionary(forKey: key) ?? [:]
        all[deckID] = bracket?.rawValue
        defaults.set(all, forKey: key)
    }

    static func effective(minimum: CommanderBracket, declared: CommanderBracket?) -> CommanderBracket {
        guard let declared else { return minimum }
        if declared == .exhibition, minimum == .battlecruiser { return .exhibition }
        return max(declared, minimum)
    }

    /// The labels a player may choose for a deck whose list shows `minimum`.
    static func choices(minimum: CommanderBracket) -> [CommanderBracket] {
        CommanderBracket.allCases.filter { $0 >= minimum || ($0 == .exhibition && minimum == .battlecruiser) }
    }
}
