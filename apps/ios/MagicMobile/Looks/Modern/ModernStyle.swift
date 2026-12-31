import SwiftUI
import UIKit

/// Modern (docs/THEMES.md): near-black calm, a large serif, the cards as the only pictures. Its colours, type and numbers in one place.
enum ModernStyle {
    // MARK: Colour

    static let ground = Color(hex: 0x07090D), tableGround: UInt32 = 0x050609
    static let ink = Color(hex: 0xFFF6E8), numberInk: UInt32 = 0xFFFDF6
    static let gold = Color(hex: 0xF4C968), goldInk: UInt32 = 0xF4C968
    static let danger: UInt32 = 0xFF8078
    static let target = Color(hex: 0xFFF6E8), blocker = Color(hex: 0xB9C8F4), exile = Color(hex: 0xCEC4FF)
    /// The words and the line of the phase while it is their turn.
    static let theirs = Color(hex: 0xD5DDF2), theirsLine = Color(hex: 0x9DB4F5)

    /// The main button's fire, lit from under its lower edge.
    static let ember = EllipticalGradient(stops: [.init(color: Color(hex: 0xFF8A3C), location: 0), .init(color: Color(hex: 0xF0501A), location: 0.38),
                                                  .init(color: Color(hex: 0xC4300C), location: 0.78), .init(color: Color(hex: 0xA72508), location: 1)],
                                          center: UnitPoint(x: 0.5, y: 1.18), startRadiusFraction: 0, endRadiusFraction: 1.25)
    static let emberOff = LinearGradient(colors: [Color(hex: 0x43241A), Color(hex: 0x5A2A18)], startPoint: .top, endPoint: .bottom)
    static let glass = LinearGradient(colors: [Color(hex: 0x262C36, opacity: 0.96), Color(hex: 0x101319, opacity: 0.96)], startPoint: .top, endPoint: .bottom)

    /// What a deck's colours light. `accent` is type and lines, `glow` the light around things, `light` your half of the table.
    static func accent(_ tint: LookTint) -> UInt32 {
        switch tint {
        case .white: 0xF3E3B0
        case .blue: 0xB9D4F5
        case .black: 0xD6C6EA
        case .red: 0xFFC9A8
        case .green: 0xBFE3B4
        case .many: 0xC6DAB4
        case .none: 0xD5D9DF
        }
    }
    static func glow(_ tint: LookTint) -> Color {
        switch tint {
        case .white: Color(hex: 0xE8C860)
        case .blue: Color(hex: 0x5A9BE8)
        case .black: Color(hex: 0x9A78CC)
        case .red: Color(hex: 0xEB503C)
        case .green: Color(hex: 0x5FBE78)
        case .many: Color(hex: 0x78BE96)
        case .none: Color(hex: 0x97A3B2)
        }
    }
    static func tableLight(_ tint: LookTint) -> UInt32 {
        switch tint {
        case .white: 0xF0D27A
        case .blue: 0x6FB0FF
        case .black: 0xB594E6
        case .red: 0xFF7A58
        case .green: 0x9BE08A
        case .many: 0xB4E39C
        case .none: 0xC3CBD4
        }
    }
    /// Their half is always the cool one, and never the colour of yours, so the two sides read at a glance.
    static func theirTableLight(against yours: LookTint) -> UInt32 {
        switch yours {
        case .red, .black: 0x6FB2CC
        case .blue: 0x9C86E8
        default: 0x7C97F0
        }
    }

    /// The plain light of a card: how it glows while it attacks or could.
    static func cardLight(_ tint: LookTint) -> Color {
        switch tint {
        case .white: Color(hex: 0xFFF0B8)
        case .blue: Color(hex: 0x5AB4FF)
        case .black: Color(hex: 0xA98BD0)
        case .red: Color(hex: 0xFF6B4A)
        case .green: Color(hex: 0x5FD07C)
        case .many: Color(hex: 0xF4C968)
        case .none: Color(hex: 0xC3CBD4)
        }
    }
    /// A land's border says what it makes.
    static func landBorder(_ tint: LookTint) -> Color {
        switch tint {
        case .white: Color(hex: 0xF0D98A)
        case .blue: Color(hex: 0x3E9BE6)
        case .black: Color(hex: 0x7D6A8C)
        case .red: Color(hex: 0xE4573D)
        case .green: Color(hex: 0x43A862)
        case .many: .white
        case .none: Color(hex: 0x98A1AB)
        }
    }

    // MARK: Type

    enum Face: Hashable { case serif(UIFont.Weight), name }

    /// The app's one way to Modern's fonts. Until Source Serif 4 and Sofia Sans Condensed ship, the system's serif and condensed
    /// width stand in. Sizes are fixed: Larger Text must not break the board.
    static func uiFont(_ face: Face, size: CGFloat) -> UIFont {
        switch face {
        case .serif(let weight):
            if let family = serifFamily { return bundled(family, weight: weight, size: size) }
            let system = UIFont.systemFont(ofSize: size, weight: weight)
            return system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? system
        case .name:
            if let family = nameFamily { return bundled(family, weight: .bold, size: size) }
            return .systemFont(ofSize: size, weight: .bold, width: .condensed)
        }
    }
    static func font(_ face: Face, size: CGFloat) -> Font { Font(uiFont(face, size: size) as CTFont) }

    private static let serifFamily = installed(["Source Serif 4", "Source Serif 4 Variable"])
    private static let nameFamily = installed(["Sofia Sans Condensed"])
    private static func installed(_ names: [String]) -> String? { names.first { !UIFont.fontNames(forFamilyName: $0).isEmpty } }
    private static func bundled(_ family: String, weight: UIFont.Weight, size: CGFloat) -> UIFont {
        UIFont(descriptor: UIFontDescriptor(fontAttributes: [.family: family, .traits: [UIFontDescriptor.TraitKey.weight: weight]]), size: size)
    }

    // MARK: Numbers

    /// A permanent's measures. The drawn sizes (KIT.md) at 59, 80, 88 and 100 points wide, and the line through them between.
    struct Tile: Equatable {
        let width: CGFloat, land: Bool

        var small: Bool { width < 70 }
        var corner: CGFloat { land ? (width < 50 ? 4.5 : 6) : 5 }
        var name: CGFloat { min(16.8, max(11.5, 12.5 + (width - 59) * 0.098)) }
        var nameFloor: CGFloat { max(11.5, name * 0.88) }
        var number: CGFloat { width < 59 ? max(15, width * 0.34) : min(34, 20 + (width - 59) * 0.345) }
        var numberFoot: CGFloat { 4 + max(0, number - 20) * 0.1 }
        var landNumber: CGFloat { width < 50 ? 16 : 24 }
        var landBorder: CGFloat { width < 50 ? 3 : 3.5 }
        /// How far each card of a pile stands out behind the one before.
        var step: CGFloat { small ? 1.7 : 3.5 }
        var tilt: Double { land ? 6 : 9 }
        /// The art slides down a little, so faces stay clear of the name.
        var artDrop: CGFloat { land ? 0 : 4 }
        var counter: CGFloat { min(26, max(19, width * 0.24)) }
        var keyword: CGFloat { min(16, max(11, width * 0.15)) }
        var shadowBlur: CGFloat { small ? 4 : 9 }
        var glowBlur: CGFloat { min(15, max(5, (width * 0.15).rounded())) }
    }

    static let press = Animation.easeOut(duration: 0.09)
    static let release = Animation.spring(response: 0.22, dampingFraction: 0.7)
}

private struct ModernDeckKey: EnvironmentKey { static let defaultValue = LookTint.many }

extension EnvironmentValues {
    /// The viewer's deck, whose accent the counts, the phase line and the portrait's ring wear. The board sets it once.
    var modernDeck: LookTint {
        get { self[ModernDeckKey.self] }
        set { self[ModernDeckKey.self] = newValue }
    }
}
