import SwiftUI

// Every word in the look's own letters. The older sheets set their words in the system's text styles (`.caption`, `.headline`); these
// stand in front of SwiftUI's own in this app, so with a new look on no page can show Apple's typeface, and with today's nothing changes
// (Caleb, 2026-12-31: "for each style there is no system or old ui").
extension Font {
    static var caption2: Font { styled(.caption2, 13, .regular) }
    static var caption: Font { styled(.caption, 14, .regular) }
    static var footnote: Font { styled(.footnote, 14, .regular) }
    static var subheadline: Font { styled(.subheadline, 16, .regular) }
    static var callout: Font { styled(.callout, 16, .regular) }
    static var body: Font { styled(.body, 17, .regular) }
    static var headline: Font { styled(.headline, 18, .bold) }
    static var title3: Font { styled(.title3, 20, .bold) }
    static var title2: Font { styled(.title2, 23, .bold) }
    static var title: Font { styled(.title, 28, .bold) }
    static var largeTitle: Font { styled(.largeTitle, 34, .bold) }

    private static func styled(_ style: TextStyle, _ size: CGFloat, _ weight: Weight) -> Font {
        guard LookSkin.look != .today else { return .system(style) }
        return weight == .regular ? ArenaMenuStyle.label(size, .medium) : ArenaMenuStyle.font(size, weight)
    }

    /// Words at a fixed size: the system's letters today, the look's own in a new look. `.system(size:)` is for icons.
    static func board(_ size: CGFloat, _ weight: Weight = .regular, design: Design = .default) -> Font {
        LookSkin.look == .today ? .system(size: size, weight: weight, design: design) : ArenaMenuStyle.font(size, weight)
    }

    /// Sentences to read on a card or beside it: today's serif as it was, and a new look's reading letters, never its heavy titles.
    static func rules(_ size: CGFloat, _ weight: Weight = .regular, plaque: Bool = false) -> Font {
        LookSkin.look != .today ? ArenaMenuStyle.label(size, weight) : plaque ? .plaque(size, weight) : ArenaMenuStyle.title(size, weight)
    }

    /// The old board's serif capitals at a fixed size: the system's serif today, the look's letters in a new look.
    static func plaque(_ size: CGFloat, _ weight: Weight = .regular) -> Font {
        LookSkin.look == .today ? .system(size: size, weight: weight, design: .serif) : ArenaMenuStyle.font(size, weight)
    }
}

// Small spaced capitals belong to today's plates. A new look writes words as words, large enough to read.
extension String {
    var plated: String { LookSkin.look == .today ? uppercased() : self }
}

extension Text {
    func plated(_ tracking: CGFloat) -> Text { LookSkin.look == .today ? self.tracking(tracking) : self }
}

extension CGFloat {
    /// A size on today's plates, and the least a new look sets words in.
    static func plate(_ today: CGFloat, _ look: CGFloat = 13) -> CGFloat { LookSkin.look == .today ? today : Swift.max(today, look) }
}
