import Foundation

/// Wizards' Commander precons this XMage build can play (official-precons.json, scripts/decks/build_official_precons.py),
/// newest first. Players' decks only: the AI keeps the precons and bracket decks it was tuned with. Web: aiDeckPool.ts
/// `officialPrecons`; Android: OfficialPrecons.kt.
enum OfficialPrecons {
    private struct File: Decodable {
        struct Deck: Decodable {
            struct Entry: Decodable { let name: String; let quantity: Int; let section: String }
            let id: String, name: String, subtitle: String, colors: String, commander: String, bracket: Int
            let entries: [Entry]
        }
        let decks: [Deck]
    }

    static func decode(_ data: Data) -> [AIDeck] {
        guard let file = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return file.decks.map { deck in
            AIDeck(id: deck.id, name: deck.name, subtitle: deck.subtitle, colors: deck.colors, commander: deck.commander,
                   bracket: CommanderBracket(clamping: deck.bracket),
                   deckList: DeckList(name: deck.name, commander: DeckEntry(cardName: deck.commander, quantity: 1, section: "commander"),
                                      entries: deck.entries.filter { !$0.section.hasPrefix("commander") }
                                          .map { DeckEntry(cardName: $0.name, quantity: $0.quantity, section: "deck") }))
        }
    }

    /// Every official precon in the app, newest first; empty when the file is missing.
    static let all: [AIDeck] = Bundle.main.url(forResource: "official-precons", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }.map(decode) ?? []

    /// The deck picker's ID for an official precon.
    static func selectionID(_ deck: AIDeck) -> String { "official:\(deck.id)" }
    static func deck(selection: String) -> AIDeck? {
        guard selection.hasPrefix("official:") else { return nil }
        return all.first { selectionID($0) == selection }
    }
    /// The years the decks came out, newest first (the subtitle ends with the year).
    static var years: [String] { all.map { String($0.subtitle.suffix(4)) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
    static func decks(of year: String) -> [AIDeck] { all.filter { $0.subtitle.hasSuffix(year) } }
}
