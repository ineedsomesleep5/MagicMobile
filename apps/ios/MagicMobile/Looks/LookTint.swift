import Foundation

/// What a card's colours come to in a look: one colour, several, or none. It lights an attacking card, tints a land's border and
/// the two halves of the table (Caleb, 2026-12-31: several is white on a land's border, none is grey).
enum LookTint: String, Hashable, CaseIterable {
    case white, blue, black, red, green, many, none

    init(colors: Set<String>) {
        guard colors.count < 2, let one = colors.first else { self = colors.isEmpty ? .none : .many; return }
        self = ["W": .white, "U": .blue, "B": .black, "R": .red, "G": .green][one] ?? .none
    }

    /// Its cost's colours or a token's own; a land counts what it makes.
    init(card: CardIdentity) {
        let own = Set(BoardFXTint.colors(of: card))
        self.init(colors: own.isEmpty && card.typeLine.localizedCaseInsensitiveContains("land") ? Self.made(by: card) : own)
    }

    /// The colours a land makes: its basic types, the symbols after "Add", or any colour. A fetch land shows what it finds.
    static func made(by card: CardIdentity) -> Set<String> {
        var colors = Set<String>()
        let types = [("plains", "W"), ("island", "U"), ("swamp", "B"), ("mountain", "R"), ("forest", "G")]
        let line = card.typeLine.lowercased(), text = (card.oracleText ?? "").lowercased()
        for (type, symbol) in types where line.contains(type) { colors.insert(symbol) }
        let words = text.replacingOccurrences(of: "\n", with: ". ")
        for part in words.components(separatedBy: "add ").dropFirst() {
            let sentence = part.prefix { $0 != "." }
            if sentence.contains("any color") || sentence.contains("any one color") || sentence.contains("any type") || sentence.contains("chosen color")
                || sentence.contains("in any combination of colors") { return ["W", "U", "B", "R", "G"] }
            for symbol in ["w", "u", "b", "r", "g"] where sentence.contains("{\(symbol)") || sentence.contains("/\(symbol)}") { colors.insert(symbol.uppercased()) }
        }
        if colors.isEmpty, words.contains("search your library") {
            for (type, symbol) in types where words.contains(type) { colors.insert(symbol) }
            if colors.isEmpty, words.contains("basic land") { return ["W", "U", "B", "R", "G"] }
        }
        return colors
    }
}
