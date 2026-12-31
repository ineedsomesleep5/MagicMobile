import Foundation

/// card-faces.json (scripts/decks/build_card_faces.py): each card's power and toughness (or loyalty) and the artist of the
/// picture the app shows by default, for the showcase card look.
struct CardFaces: Sendable {
    private let artists: [String], cards: [String: Face]
    private struct Face: Decodable, Sendable {
        let artist: Int, stats: String
        init(from decoder: Decoder) throws {
            var row = try decoder.unkeyedContainer()
            artist = try row.decode(Int.self); stats = try row.decode(String.self)
        }
    }
    private struct Wire: Decodable { let schemaVersion: Int, artists: [String], cards: [String: Face] }

    init(data: Data) throws {
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        guard wire.schemaVersion == 1 else { throw DeckDataError(message: "Invalid card-faces.json") }
        (artists, cards) = (wire.artists, wire.cards)
    }

    /// "3/3", "4" for a planeswalker's loyalty, or nil.
    func stats(_ name: String) -> String? { cards[name].flatMap { $0.stats.isEmpty ? nil : $0.stats } }
    func artist(_ name: String) -> String? {
        cards[name].flatMap { artists.indices.contains($0.artist) && !artists[$0.artist].isEmpty ? artists[$0.artist] : nil }
    }
}

/// A card's rules text as the showcase look writes it: reminder text gone, and abilities that are single keywords sharing
/// one line ("Flying, ward 2").
enum ShowcaseText {
    private static let keywords: Set<String> = ["flying", "trample", "vigilance", "deathtouch", "haste", "lifelink", "flash", "reach", "menace", "hexproof",
                                                "indestructible", "first strike", "double strike", "defender", "changeling", "shroud", "prowess", "cascade", "convoke"]

    static func isKeywords(_ line: String) -> Bool {
        let parts = line.lowercased().components(separatedBy: ", ").map { $0.trimmingCharacters(in: .whitespaces) }
        return parts.allSatisfy { keywords.contains($0) || $0.range(of: #"^(ward|toxic|annihilator|bushido|protection from) ?[\w—{}]+$"#, options: .regularExpression) != nil }
    }

    private final class Lines { let value: [String]; init(_ value: [String]) { self.value = value } }
    private static let known: NSCache<NSString, Lines> = { let cache = NSCache<NSString, Lines>(); cache.countLimit = 600; return cache }()

    /// A card's rules as short lines, worked out once per card: a game redraws its hand many times a second.
    static func lines(_ oracle: String, reminders: Bool = false) -> [String] {
        let key = (reminders ? "r" + oracle : oracle) as NSString
        if let lines = known.object(forKey: key) { return lines.value }
        let lines = split(oracle, reminders: reminders)
        known.setObject(Lines(lines), forKey: key)
        return lines
    }

    private static func split(_ oracle: String, reminders: Bool) -> [String] {
        var text = oracle.replacingOccurrences(of: "<br>", with: "\n").replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&mdash;?", with: "—", options: .regularExpression).replacingOccurrences(of: "&bull;?", with: "•", options: .regularExpression)
        if !reminders { text = text.replacingOccurrences(of: #" ?\([^)]*\)"#, with: "", options: .regularExpression) }
        var out: [String] = [], held: [String] = []
        for line in text.components(separatedBy: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where !line.isEmpty {
            if isKeywords(line) { held.append(held.isEmpty ? line : line.prefix(1).lowercased() + line.dropFirst()); continue }
            if !held.isEmpty { out.append(held.joined(separator: ", ")); held = [] }
            out.append(line)
        }
        if !held.isEmpty { out.append(held.joined(separator: ", ")) }
        return out
    }

    /// The card's own name where its text says "this": a legend by its short name, as printed; the rest "This" at the start of a
    /// sentence and "this" inside one.
    static func named(_ line: String, _ name: String, legendary: Bool) -> String {
        guard line.contains("{this}") else { return line }
        if legendary { return line.replacingOccurrences(of: "{this}", with: short(name)) }
        var out = "", rest = Substring(line)
        while let range = rest.range(of: "{this}") {
            out += rest[..<range.lowerBound]
            let before = out.trimmingCharacters(in: .whitespaces)
            out += before.isEmpty || [".", ":", "—", "•", "\""].contains(where: before.hasSuffix) ? String(localized: "This") : String(localized: "this")
            rest = rest[range.upperBound...]
        }
        return out + rest
    }

    /// The largest size up to `size` at which the name's longest word still fits `width` on one line: a word is never broken.
    static func size(_ name: String, _ size: Double, width: Double) -> Double {
        let longest = name.split(whereSeparator: { $0 == " " || $0 == "-" }).map(\.count).max() ?? 1
        return min(size, max(6, width / (Double(max(1, longest)) * 0.6)))
    }

    /// The name before its title: "Krenko" for "Krenko, Mob Boss".
    static func short(_ name: String) -> String { String(frontFace(name).split(separator: ",").first ?? Substring(name)) }

    /// What a cost adds up to: X is nothing, a coloured or hybrid symbol one.
    static func manaValue(_ cost: String?) -> Int {
        symbols(cost).reduce(0) { $0 + (Int($1) ?? (["X", "Y", "Z"].contains($1.uppercased()) ? 0 : $1.hasPrefix("2/") ? 2 : 1)) }
    }

    /// "{2}{G}" as its symbols; a split card's other half is left out.
    static func symbols(_ cost: String?) -> [String] {
        (cost ?? "").components(separatedBy: "{*}")[0].split(separator: "{").compactMap { token in
            token.firstIndex(of: "}").map { String(token[..<$0]) }
        }
    }
}

/// What a deck is made of, one kind to a card, for the bar and the chips at the top of the deck page.
enum DeckMakeup: String, CaseIterable, Identifiable, Sendable {
    case plan = "Plan", lands = "Lands", ramp = "Ramp", draw = "Draw", removal = "Removal", protection = "Protection"
    var id: String { rawValue }

    /// A card's main job: a land, else the first of its curated roles in this order, else part of the plan.
    static func of(types: [String]?, roles: [String]) -> DeckMakeup {
        if types?.contains("LAND") == true { return .lands }
        for (role, kind) in [("boardWipe", DeckMakeup.removal), ("interaction", .removal), ("ramp", .ramp), ("cardFlow", .draw), ("protection", .protection)]
        where roles.contains(role) { return kind }
        return .plan
    }

    /// How many cards of each kind, copies counted, leaving out the kinds the deck has none of.
    static func count(_ cards: [(kind: DeckMakeup, quantity: Int)]) -> [(kind: DeckMakeup, count: Int)] {
        allCases.compactMap { kind in
            let count = cards.reduce(0) { $0 + ($1.kind == kind ? $1.quantity : 0) }
            return count > 0 ? (kind, count) : nil
        }
    }
}
