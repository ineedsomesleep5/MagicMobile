import CoreGraphics
import Foundation

/// A card's name on its tile, shortened by whole words until it can be read (docs/THEMES.md: never under 11.5 points).
enum InkName {
    /// The longest form of `name` that fits `room` at `least` or more, and the size it fits at. `unit` is a text's width at one point.
    static func fitted(_ name: String, legend: Bool = false, room: CGFloat, largest: CGFloat, least: CGFloat,
                       unit: (String) -> CGFloat) -> (text: String, size: CGFloat) {
        let forms = shorter(name, legend: legend)
        for form in forms {
            let size = room / max(unit(form), 0.01)
            if size >= least { return (form, min(size, largest)) }
        }
        // One long word: the view squeezes it a little and then cuts it.
        return (forms.min { unit($0) < unit($1) } ?? name, least)
    }

    /// The forms to try, longest first: "Atraxa, Praetors' Voice", "Atraxa". "Birds of Paradise", "Birds". "Smothering Tithe",
    /// "Tithe". A legend goes by its first word ("Edgar Markov", "Edgar"), anything else by its last, the noun.
    static func shorter(_ name: String, legend: Bool = false) -> [String] {
        let whole = name.components(separatedBy: " // ")[0].trimmingCharacters(in: .whitespaces)
        var forms = [whole]
        func add(_ words: [Substring]) {
            let form = words.joined(separator: " ")
            if !form.isEmpty, !forms.contains(form) { forms.append(form) }
        }
        var words = (whole.components(separatedBy: ",").first ?? whole).split(separator: " ")
        add(words)
        if words.count > 1, ["the", "a", "an"].contains(words[0].lowercased()) {
            words.removeFirst()
            add(words)
        }
        let links: Set<String> = ["of", "the", "to", "from", "for", "in", "into", "on", "and", "with", "at", "by"]
        if let link = words.firstIndex(where: { links.contains($0.lowercased()) }), link > 0 {
            words = Array(words[..<link])
            add(words)
        }
        if legend {
            add(Array(words.prefix(1)))
        } else {
            if words.count > 2 { add(Array(words.suffix(2))) }
            add(Array(words.suffix(1)))
        }
        return forms
    }
}
