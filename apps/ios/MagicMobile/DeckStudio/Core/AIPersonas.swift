import Foundation

/// An AI player as a person (Caleb, 2026-12-03): a name and a face for every AI seat in the draft, at the table and on the
/// versus screen. Their face is their commander's art once they have one, framed in their colour; before that, their
/// initial. The web's core/aiPersonas.ts, same list and order.
struct AIPersona: Equatable, Identifiable {
    let id: String
    let name: String
    let title: String
    /// "#rrggbb".
    let color: String

    /// The name without "Old ", first letter.
    var initial: String {
        let name = name.hasPrefix("Old ") ? String(name.dropFirst(4)) : name
        return name.first.map(String.init) ?? "?"
    }

    /// The colour as 0–1 components.
    var rgb: (red: Double, green: Double, blue: Double) { AIPersonas.rgb(color) }
}

enum AIPersonas {
    static let all: [AIPersona] = [
        AIPersona(id: "tobin", name: "Old Tobin", title: "The Innkeeper", color: "#c98b4a"),
        AIPersona(id: "sable", name: "Sable", title: "The Card Sharp", color: "#7f6bd6"),
        AIPersona(id: "wick", name: "Wick", title: "The Candlemaker", color: "#e0a03a"),
        AIPersona(id: "hollis", name: "Hollis", title: "The Ferryman", color: "#4f9bb8"),
        AIPersona(id: "brannoc", name: "Brannoc", title: "The Smith", color: "#c4553a"),
        AIPersona(id: "ysolde", name: "Ysolde", title: "The Herbalist", color: "#5aa35e"),
        AIPersona(id: "pip", name: "Pip", title: "The Pickpocket", color: "#b8b8c8"),
        AIPersona(id: "corvin", name: "Corvin", title: "The Gravedigger", color: "#8a6f9e"),
        AIPersona(id: "thessaly", name: "Thessaly", title: "The Cartographer", color: "#d4c27a"),
        AIPersona(id: "garrow", name: "Garrow", title: "The Hunter", color: "#7a8c4a"),
        AIPersona(id: "lune", name: "Lune", title: "The Stargazer", color: "#6f8fe0"),
        AIPersona(id: "marta", name: "Marta", title: "The Brewer", color: "#c97a5a"),
    ]

    /// `count` different personas for a table or a draft, chosen from its seed (the same on every device): each persona's
    /// `mixSeed(seed, index, 0, 9)`, lowest first, ties in list order (JavaScript's stable sort).
    static func personasFor(seed: Int, count: Int) -> [AIPersona] {
        let order = all.enumerated().map { (persona: $1, key: PackDraft.mixSeed(seed, $0, 0, 9), index: $0) }
            .sorted { $0.key != $1.key ? $0.key < $1.key : $0.index < $1.index }
        return order.prefix(max(0, min(count, order.count))).map(\.persona)
    }

    static func rgb(_ hex: String) -> (red: Double, green: Double, blue: Double) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return (0.91, 0.75, 0.44) }
        return (Double((value >> 16) & 0xff) / 255, Double((value >> 8) & 0xff) / 255, Double(value & 0xff) / 255)
    }
}
