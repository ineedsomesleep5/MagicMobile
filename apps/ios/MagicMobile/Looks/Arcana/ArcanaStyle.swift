import SwiftUI
import UIKit

/// Arcana (docs/THEMES.md): a tarot deck on a gold-embroidered cloth. You are the sun, the opponent is the moon. Its colours, type
/// and numbers in one place.
enum ArcanaStyle {
    // MARK: Colour

    static let ink: UInt32 = 0x14204F, night: UInt32 = 0x0A1240, tab: UInt32 = 0x0C1745, edge: UInt32 = 0x0A1136
    static let ivory: UInt32 = 0xFFFAF0, paper: UInt32 = 0xFDF6E9, cloth: UInt32 = 0xFFF3D6
    static let foil: UInt32 = 0xD9AC4C, foilLine: UInt32 = 0xE3B95C, foilLight: UInt32 = 0xFFD36E, foilGlow: UInt32 = 0xFFE2A0
    static let sunlight: UInt32 = 0xFFE7AE, moonlight: UInt32 = 0xE6EEFF, softMoon: UInt32 = 0xD5E0FF
    /// What you picked, and nothing else on the table.
    static let chosen: UInt32 = 0xFF6A48
    static let hurt: UInt32 = 0xFF9A82
    static let shade: UInt32 = 0x030618

    /// The plain light of a card, while it attacks or blocks.
    static func light(_ tint: LookTint) -> UInt32 {
        switch tint {
        case .white: 0xFFF0B8
        case .blue: 0x5AB4FF
        case .black: 0xB79AE6
        case .red: 0xFF6B4A
        case .green: 0x5FD07C
        case .many: foilLight
        case .none: 0xD5DDE8
        }
    }
    /// A land's border says what it makes.
    static func land(_ tint: LookTint) -> UInt32 {
        switch tint {
        case .white: 0xF0D98A
        case .blue: 0x3E9BE6
        case .black: 0x7D6A8C
        case .red: 0xE4573D
        case .green: 0x43A862
        case .many: 0xFFFFFF
        case .none: 0x98A1AB
        }
    }
    /// The light a deck throws on its half of the cloth. Several colours take the table's own: sun for you, moon for them.
    static func tableLight(_ tint: LookTint, viewer: Bool) -> UInt32 {
        switch tint {
        case .white: 0xFFE29A
        case .blue: 0x6FB6FF
        case .black: 0xB08CF0
        case .red: 0xFF7A52
        case .green: 0x86D98C
        case .many, .none: viewer ? 0xFFBE6E : 0x96BEFF
        }
    }

    // MARK: Type

    /// `title` is Arcana Swash (Elsie Swash Caps), `word` Arcana Text (Elsie), `number` Gloock, `name` Alegreya Sans, `text` Hanken Grotesk.
    enum Face: String, CaseIterable { case title, word, number, name, text }

    /// The app's one way to Arcana's fonts, the system's cuts while one is missing. Sizes are fixed: Larger Text must not break the
    /// board. Arcana Swash and Arcana Text are Elsie with Gloock's digits and apostrophe in one file: Elsie has only old-style digits, and
    /// SwiftUI forgets, now and then, a font put together from two. `ligatures` is for the large word at the end of a game: "ft" joined into
    /// one letter is hard to read.
    static func uiFont(_ face: Face, _ size: CGFloat, ligatures: Bool = false) -> UIFont {
        guard let family = families[face] else { return plain(face, size) }
        var own = UIFontDescriptor(fontAttributes: [.family: family, .traits: [UIFontDescriptor.TraitKey.weight: weight(face)]])
        if ligatures { own = own.addingAttributes([.featureSettings: [[UIFontDescriptor.FeatureKey.type: kLigaturesType, UIFontDescriptor.FeatureKey.selector: kRareLigaturesOnSelector]]]) }
        return UIFont(descriptor: own, size: size)
    }

    private static func plain(_ face: Face, _ size: CGFloat) -> UIFont {
        switch face {
        case .title, .word, .number:
            let system = UIFont.systemFont(ofSize: size, weight: weight(face))
            return system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? system
        case .name: return .systemFont(ofSize: size * 0.97, weight: .bold, width: .condensed)
        case .text: return .systemFont(ofSize: size, weight: .semibold)
        }
    }

    /// The curly apostrophe, as a printed card has it.
    static func curly(_ text: String) -> String { text.replacingOccurrences(of: "'", with: "\u{2019}") }

    /// Whether Elsie can write all of it. One foreign letter in the system's face spoils a word: then the whole goes to the system's.
    static func writes(_ text: String) -> Bool {
        guard let family = families[.word] else { return false }
        let letters = Array(text.filter { !$0.isWhitespace }.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: letters.count)
        return letters.isEmpty || CTFontCreateWithFontDescriptor(UIFontDescriptor(fontAttributes: [.family: family]) as CTFontDescriptor, 16, nil).hasGlyphs(letters, &glyphs)
    }
    static func font(_ face: Face, _ size: CGFloat) -> Font { Font(uiFont(face, size) as CTFont) }

    private static func weight(_ face: Face) -> UIFont.Weight {
        switch face {
        case .title, .word: .black
        case .number: families[.number] == nil ? .bold : .regular
        case .name: .bold
        case .text: .semibold
        }
    }
    private static let families: [Face: String] = {
        // This look's own two files; the others come with the app's list of fonts.
        for file in ["ArcanaSwash-Black", "ArcanaText-Black"] {
            if let url = Bundle.main.url(forResource: file, withExtension: "ttf") { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        }
        let names: [Face: String] = [.title: "Arcana Swash", .word: "Arcana Text", .number: "Gloock", .name: "Alegreya Sans", .text: "Hanken Grotesk"]
        return names.filter { !UIFont.fontNames(forFamilyName: $0.value).isEmpty }
    }()

    static func words(_ text: String, _ face: Face, _ size: CGFloat) -> Text {
        Text(verbatim: curly(text)).font(writes(text) ? font(face, size) : Font(plain(face, size) as CTFont))
    }

    // MARK: Numbers

    /// A permanent's measures, drawn at 56, 88 and 104 points wide (KIT.md).
    struct Tile: Equatable {
        let width: CGFloat, land: Bool

        var small: Bool { width < 78 }
        var corner: CGFloat { land ? 5.5 : 6 }
        /// The mount's width around the art.
        var border: CGFloat { land ? 3 : 2.5 }
        /// The window's lower corners.
        var foot: CGFloat { land ? 2.5 : small ? 4 : 5 }
        var name: CGFloat { min(16, max(11.5, 12 + (width - 58) * 0.065)) }
        var nameFloor: CGFloat { max(11.5, name * 0.86) }
        var number: CGFloat { width >= 112 ? 26 : width >= 100 ? 24 : small ? 17 : 20 }
        var tabHeight: CGFloat { width >= 112 ? 31 : width >= 100 ? 29 : small ? 20 : 25 }
        var tabWidth: CGFloat { width >= 100 ? 44 : small ? 28 : 37 }
        /// How far each card of a pile stands out behind the one before.
        var step: CGFloat { small ? 1.75 : 4 }
        var coin: CGFloat { small ? 19 : min(30, width * 0.28) }
        var emblem: CGFloat { small ? 16 : 22 }
        var keyword: CGFloat { small ? 12 : min(17, width * 0.16) }
        var count: CGFloat { small ? 17 : 20 }
    }
    static let tilt: Double = 8

    static let press = Animation.easeOut(duration: 0.08)
    static let release = Animation.spring(response: 0.28, dampingFraction: 0.7)
}

extension UIColor {
    static func arcana(_ hex: UInt32, _ alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

private extension CTFont {
    func hasGlyphs(_ letters: [UniChar], _ glyphs: inout [CGGlyph]) -> Bool { CTFontGetGlyphsForCharacters(self, letters, &glyphs, letters.count) }
}
