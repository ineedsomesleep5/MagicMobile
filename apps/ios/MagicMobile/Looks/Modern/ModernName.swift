import Foundation

/// A card's name in the room its tile has. Names are shortened by whole words, never squeezed or cut inside one: "Edgar Markov"
/// becomes "Edgar", "Eternal Witness" "Witness", "Birds of Paradise" "Birds".
enum ModernName {
    /// The fullest form of `name` that `fits`, else the shortest there is.
    static func short(_ name: String, legendary: Bool, fits: (String) -> Bool) -> String {
        let forms = forms(name, legendary: legendary)
        return forms.first(where: fits) ?? forms.min { $0.count < $1.count } ?? name
    }

    /// From the full name to its shortest, best first.
    static func forms(_ name: String, legendary: Bool) -> [String] {
        var forms: [String] = []
        func add(_ words: [Substring]) {
            let form = words.joined(separator: " ")
            if !form.isEmpty, !forms.contains(form) { forms.append(form) }
        }
        // One face, then without its title.
        let face = name.components(separatedBy: " // ")[0]
        add(face.split(separator: " "))
        let title = face.split(separator: ",", maxSplits: 1).first.map(String.init) ?? face
        var words = title.split(separator: " ")
        add(words)
        if words.count > 1, small.contains(words[0].lowercased()) { words.removeFirst(); add(words) }
        // "Birds of Paradise": what stands before the small word names it.
        if let index = words.firstIndex(where: { small.contains($0.lowercased()) }), index > 0 { words = Array(words[..<index]); add(words) }
        guard words.count > 1 else { return forms }
        let ends = (1..<words.count).map { Array(words[$0...]) }
        let starts = (1..<words.count).reversed().map { Array(words[..<$0]) }
        // A legend goes by its first name, anything else by its last word ("Evolution Sage").
        for part in legendary ? starts + ends : ends + starts { add(part) }
        return forms
    }

    private static let small: Set<String> = ["the", "a", "an", "of", "to", "in", "from", "for", "and", "with", "at", "on"]

    /// "lore counter" as a word on a card: "Lore".
    static func counter(_ name: String) -> String {
        let word = name.replacingOccurrences(of: "counter", with: "", options: .caseInsensitive).trimmingCharacters(in: .whitespaces).lowercased()
        return word.prefix(1).uppercased() + word.dropFirst()
    }
}
