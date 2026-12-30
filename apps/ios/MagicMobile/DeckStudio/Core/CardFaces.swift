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

    static func lines(_ oracle: String, reminders: Bool = false) -> [String] {
        var text = oracle.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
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

    /// The name before its title: "Krenko" for "Krenko, Mob Boss".
    static func short(_ name: String) -> String { String(frontFace(name).split(separator: ",").first ?? Substring(name)) }

    /// "{2}{G}" as its symbols; a split card's other half is left out.
    static func symbols(_ cost: String?) -> [String] {
        (cost ?? "").components(separatedBy: "{*}")[0].split(separator: "{").compactMap { token in
            token.firstIndex(of: "}").map { String(token[..<$0]) }
        }
    }
}
