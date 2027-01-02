import SwiftUI
import UIKit

/// Tavern (docs/THEMES.md): a warm old inn. A felt table by firelight, painted frames of gold, silver, walnut and rose gold,
/// leather buttons and brass. Its types are called `Inn…` because today's app already has many called `Tavern…`.
/// Nothing in it follows the deck's colours: only the art changes.
enum InnStyle {
    // MARK: Colour

    static let outline = Color(hex: 0x1A0A04), outlineInk: UInt32 = 0x1A0A04
    static let ink = Color(hex: 0xF6E7CB), numberInk: UInt32 = 0xFFFDF4
    static let name: UInt32 = 0xFFF6E2, commanderName: UInt32 = 0xFFDC85
    static let title = Color(hex: 0xFFE7B4), second = Color(hex: 0xF1DDB8), theirs = Color(hex: 0xBFE6E2)
    static let notice = Color(hex: 0xFFB84E), track = Color(hex: 0xE0B064)
    static let target = Color(hex: 0xFFF0B8), exile = Color(hex: 0xB7A6FF), hearth = Color(hex: 0xFFB046)
    static let shade: UInt32 = 0x0E0603

    static let brass = LinearGradient(stops: [.init(color: Color(hex: 0xFFE9AE), location: 0), .init(color: Color(hex: 0xD59A42), location: 0.5),
                                              .init(color: Color(hex: 0x8A541E), location: 1)], startPoint: .top, endPoint: .bottom)
    /// Gold leaf in carved letters: lighter than brass, so it reads on lit oak.
    static let gilt = LinearGradient(stops: [.init(color: Color(hex: 0xFFF6D6), location: 0.1), .init(color: Color(hex: 0xFFDC92), location: 0.55), .init(color: Color(hex: 0xF0B95C), location: 1)],
                                     startPoint: .top, endPoint: .bottom)
    static let leather = LinearGradient(stops: [.init(color: Color(hex: 0x6A4128), location: 0), .init(color: Color(hex: 0x47281A), location: 0.55),
                                                .init(color: Color(hex: 0x2E170E), location: 1)], startPoint: .top, endPoint: .bottom)
    static let leatherOff = LinearGradient(colors: [Color(hex: 0x352419), Color(hex: 0x1C110B)], startPoint: .top, endPoint: .bottom)

    /// A land's border says what it makes.
    static func landBorder(_ tint: LookTint) -> Color {
        switch tint {
        case .white: Color(hex: 0xF0D98A)
        case .blue: Color(hex: 0x3E9BE6)
        case .black: Color(hex: 0x7D6A8C)
        case .red: Color(hex: 0xE4573D)
        case .green: Color(hex: 0x43A862)
        case .many: Color(hex: 0xF3EBDC)
        case .none: Color(hex: 0x98A1AB)
        }
    }

    /// The same border as a thin bar of metal: lit from above, dark at its foot.
    static func landMetal(_ tint: LookTint) -> LinearGradient {
        let color = landBorder(tint)
        return LinearGradient(stops: [.init(color: color.mixed(with: .white, by: 0.38), location: 0), .init(color: color, location: 0.3), .init(color: color.mixed(with: Color(hex: 0x120A14), by: 0.38), location: 1)], startPoint: .top, endPoint: .bottom)
    }

    /// The light around an attacker: its card's own colour. Green would drown in the felt, so it burns gold like the many-coloured.
    static func attackLight(_ tint: LookTint) -> Color {
        switch tint {
        case .white: Color(hex: 0xFFF0B8)
        case .blue: Color(hex: 0x5AB4FF)
        case .black: Color(hex: 0xB79AE6)
        case .red: Color(hex: 0xFF6B4A)
        case .green, .many: Color(hex: 0xFFC23A)
        case .none: Color(hex: 0xE6ECF2)
        }
    }
    /// Every attacker also has this warm bright rim, whatever its light.
    static let attackRim = Color(hex: 0xFFF3B8)

    // MARK: Type

    enum Face: Hashable { case title, label }

    /// The look's type at a fixed size: Larger Text must not break the board. Until Caprasimo and Alegreya Sans ship, the system's
    /// black serif and its condensed cut stand in.
    static func uiFont(_ face: Face, _ size: CGFloat) -> UIFont {
        switch face {
        case .title:
            if let shipped = UIFont(name: "Caprasimo-Regular", size: size) { return shipped }
            let system = UIFont.systemFont(ofSize: size, weight: .black)
            return system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? system
        case .label:
            if let shipped = UIFont(name: "AlegreyaSans-ExtraBold", size: size) {
                // Its figures hang below the line unless asked not to.
                let lining = shipped.fontDescriptor.addingAttributes([.featureSettings: [[
                    UIFontDescriptor.FeatureKey.type: kNumberCaseType, UIFontDescriptor.FeatureKey.selector: kUpperCaseNumbersSelector]]])
                return UIFont(descriptor: lining, size: size)
            }
            return .systemFont(ofSize: size, weight: .bold, width: .condensed)
        }
    }
    static func font(_ face: Face, _ size: CGFloat) -> Font { Font(uiFont(face, size) as CTFont) }

    // MARK: Numbers

    /// A permanent's measures (KIT.md): small signs up to 80 points wide, larger ones above.
    struct Tile: Equatable {
        let size: CGSize, land: Bool

        var width: CGFloat { size.width }
        var height: CGFloat { size.height }
        var slim: Bool { width <= 80 }
        /// How far the art lies in under the frame, as the frame's opening needs it.
        var art: EdgeInsets {
            EdgeInsets(top: height * 0.07, leading: width * 0.03, bottom: height * 0.025, trailing: width * 0.03)
        }
        var name: CGFloat { slim ? min(13, 12 + (width - 57) * 0.045) : min(16, max(12.5, 13 + (width - 88) * 0.107)) }
        /// The width of a power or toughness gem.
        var gem: CGFloat { slim ? width * 0.385 : max(width * 0.3, min(width * 0.36, 32)) }
        static let gemRatio: CGFloat = 1.155
        /// A gem hangs over the lower corner by this much.
        var gemDrop: CGFloat { gem * 0.12 }
        var gemOut: CGFloat { 1.2 }
        var landBorder: CGFloat { width < 50 ? 1.7 : 2.1 }
        var landCorner: CGFloat { width < 50 ? 5 : 7 }
        var tilt: Double { land ? 6 : 5 }
        /// How far each card of a pile stands out behind the one before.
        var step: CGSize { slim ? CGSize(width: 2.2, height: 1.1) : CGSize(width: 4, height: 2) }
        var sign: CGFloat { slim ? 16 : min(24, width * 0.2) }
    }

    static let press = Animation.easeOut(duration: 0.08)
    static let release = Animation.spring(response: 0.2, dampingFraction: 0.7)
}

/// The Tavern's crown, for a commander that waits to be cast.
struct InnCrown: Shape {
    func path(in rect: CGRect) -> Path {
        let x = { (value: CGFloat) in rect.minX + value * rect.width }, y = { (value: CGFloat) in rect.minY + value * rect.height }
        return Path { path in
            path.addLines([CGPoint(x: x(0), y: y(0.15)), CGPoint(x: x(0.25), y: y(0.5)), CGPoint(x: x(0.5), y: y(0)), CGPoint(x: x(0.75), y: y(0.5)),
                           CGPoint(x: x(1), y: y(0.15)), CGPoint(x: x(0.9), y: y(1)), CGPoint(x: x(0.1), y: y(1))])
            path.closeSubpath()
        }
    }
}

/// A blocker's leather shield.
struct InnShield: View {
    let width: CGFloat

    private struct Outline: Shape {
        func path(in rect: CGRect) -> Path {
            let w = rect.width, h = rect.height, x = rect.minX, y = rect.minY
            return Path { path in
                path.move(to: CGPoint(x: x + w / 2, y: y))
                path.addCurve(to: CGPoint(x: x + w, y: y + h * 0.13), control1: CGPoint(x: x + w * 0.67, y: y + h * 0.1), control2: CGPoint(x: x + w * 0.83, y: y + h * 0.13))
                path.addLine(to: CGPoint(x: x + w, y: y + h * 0.47))
                path.addCurve(to: CGPoint(x: x + w / 2, y: y + h), control1: CGPoint(x: x + w, y: y + h * 0.74), control2: CGPoint(x: x + w * 0.77, y: y + h * 0.89))
                path.addCurve(to: CGPoint(x: x, y: y + h * 0.47), control1: CGPoint(x: x + w * 0.23, y: y + h * 0.89), control2: CGPoint(x: x, y: y + h * 0.74))
                path.addLine(to: CGPoint(x: x, y: y + h * 0.13))
                path.addCurve(to: CGPoint(x: x + w / 2, y: y), control1: CGPoint(x: x + w * 0.17, y: y + h * 0.13), control2: CGPoint(x: x + w * 0.33, y: y + h * 0.1))
            }
        }
    }

    var body: some View {
        Outline().fill(InnStyle.leather)
            .background(Outline().stroke(InnStyle.outline, lineWidth: width * 0.17))
            .overlay(Outline().stroke(InnStyle.brass, lineWidth: width * 0.08))
            .frame(width: width, height: width * 1.24)
            .accessibilityHidden(true)
    }
}
