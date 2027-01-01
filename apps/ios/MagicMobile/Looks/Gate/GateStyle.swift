import SwiftUI
import UIKit

/// The Gate (docs/THEMES.md): pale stone above the clouds, and light behind it is the answer. Its colours, type and numbers in one
/// place. The table is the palest of all looks: no light stands on it without a dark line beside it.
enum GateStyle {
    // MARK: Colour

    static let ink = Color(hex: 0x12203C), outline: UInt32 = 0x0A1428, shadow = Color(hex: 0x14213F)
    static let navy = Color(hex: 0x14264A), theirs = Color(hex: 0x3C5790)
    static let gold = Color(hex: 0xFFC14A), goldLine = Color(hex: 0x7A4708), countInk: UInt32 = 0xFFE08A
    static let stoneSide = Color(hex: 0x8C7A61), stoneLine = Color(hex: 0x4C4232), stoneFace = Color(hex: 0xF7ECD8)
    static let off = Color(hex: 0xD3C7B5), offInk = Color(hex: 0x5A4F3E)
    static let damage = Color(hex: 0x8F1F17), damageLine = Color(hex: 0xFFD9A0)
    static let light = Color(hex: 0xFFF6CF)
    /// Shade on sunlit stone. Navy on yellow light turns green.
    static let dusk = Color(hex: 0x3A1D1A)

    static let goldFace = LinearGradient(stops: [.init(color: Color(hex: 0xFFE08A), location: 0), .init(color: Color(hex: 0xFFB63A), location: 0.55),
                                                 .init(color: Color(hex: 0xFF9420), location: 1)], startPoint: .top, endPoint: .bottom)
    static let stoneSheen = LinearGradient(stops: [.init(color: .white.opacity(0.8), location: 0), .init(color: .white.opacity(0.25), location: 0.5),
                                                   .init(color: Color(hex: 0x8A7558, opacity: 0.3), location: 1)], startPoint: .top, endPoint: .bottom)
    static let openLight = LinearGradient(colors: [.white, Color(hex: 0xFFE08A)], startPoint: .top, endPoint: .bottom)

    /// The light a deck's colours throw on the stone at the middle of the table, and the dark line that holds it there.
    static func seam(_ tint: LookTint) -> (light: UInt32, line: UInt32) {
        switch tint {
        case .white: (0xFFE9A8, 0xC9A040)
        case .blue, .many, .none: (0xA9DCFF, 0x6FB4E6)
        case .black: (0xD3BEF5, 0x9A7AD0)
        case .red: (0xFFB884, 0xE07B3C)
        case .green: (0xB4EFC0, 0x5DB878)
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
    static func frame(theirs: Bool, commander: Bool) -> LinearGradient {
        let colors: [UInt32] = commander ? [0xFFF0B0, 0xF5B93C, 0xB9761A] : theirs ? [0x5B5570, 0x332F47, 0x1F1C2E] : [0x3D5687, 0x1D2D52, 0x111C38]
        return LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    // MARK: Type

    enum Face: Hashable { case title, number, label, text, name }

    /// The app's one way to The Gate's fonts. Until Marcellus, Figtree and Sofia Sans Semi Condensed ship, Optima (on every
    /// iPhone), the system's sans and its condensed width stand in. Sizes are fixed: Larger Text must not break the board.
    static func uiFont(_ face: Face, size: CGFloat) -> UIFont {
        switch face {
        case .title: UIFont(name: "Marcellus-Regular", size: size) ?? UIFont(name: "Optima-Bold", size: size) ?? .systemFont(ofSize: size, weight: .semibold)
        case .number: bundled("Figtree", weight: .heavy, size: size) ?? .systemFont(ofSize: size, weight: .heavy)
        case .label: bundled("Figtree", weight: .bold, size: size) ?? .systemFont(ofSize: size, weight: .bold)
        case .text: bundled("Figtree", weight: .semibold, size: size) ?? .systemFont(ofSize: size, weight: .semibold)
        case .name: bundled("Sofia Sans Semi Condensed", weight: .bold, size: size) ?? .systemFont(ofSize: size, weight: .bold, width: .condensed)
        }
    }
    static func font(_ face: Face, size: CGFloat) -> Font { Font(uiFont(face, size: size) as CTFont) }

    private static let families = Set(UIFont.familyNames)
    private static func bundled(_ family: String, weight: UIFont.Weight, size: CGFloat) -> UIFont? {
        guard families.contains(family) else { return nil }
        return UIFont(descriptor: UIFontDescriptor(fontAttributes: [.family: family, .traits: [UIFontDescriptor.TraitKey.weight: weight]]), size: size)
    }

    // MARK: Numbers

    /// A permanent's measures, drawn at 58, 89 and 112 points wide (KIT.md) and along the line between.
    struct Tile: Equatable {
        let width: CGFloat, land: Bool

        var small: Bool { width < 70 }
        /// 0 at the smallest drawn size, 1 at the largest.
        private var step: CGFloat { min(1, max(0, (width - 58) / 54)) }
        var border: CGFloat { land ? (width < 55 ? 2.5 : 3) : 2.5 }
        var name: CGFloat { 11.5 + 3.5 * step }
        var number: CGFloat { 17.5 + 8 * step }
        var landNumber: CGFloat { width < 55 ? 17 : 22 }
        /// How far each card of a pile stands out behind the one before.
        var pile: CGFloat { small ? 2 : 3 }
        var keyword: CGFloat { min(16, max(11, width * 0.15)) }
        var plate: CGSize { CGSize(width: max(27, width * 0.44), height: max(20, width * 0.32)) }
        var shadow: CGFloat { small ? 5 : 8 }

        /// Arched a little at the top, like everything here.
        var shape: UnevenRoundedRectangle { Self.outline(top: land ? 7 : 9, foot: land ? 4 : 5) }
        static func outline(top: CGFloat, foot: CGFloat) -> UnevenRoundedRectangle {
            UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: foot, bottomTrailingRadius: foot, topTrailingRadius: top)
        }
    }
}

// MARK: Shapes

/// The keystone every button is: wider at the top, its sides leaning in.
struct GateKeystone: Shape {
    var lean: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, c = min(lean, h * 0.18)
        return Path { path in
            path.move(to: CGPoint(x: 4.5, y: 0))
            path.addLine(to: CGPoint(x: w - 4.5, y: 0))
            path.addQuadCurve(to: CGPoint(x: w - 0.6, y: 4.5), control: CGPoint(x: w, y: 0))
            path.addLine(to: CGPoint(x: w - c - 0.5, y: h - 4))
            path.addQuadCurve(to: CGPoint(x: w - c - 6, y: h), control: CGPoint(x: w - c - 1.5, y: h))
            path.addLine(to: CGPoint(x: c + 6, y: h))
            path.addQuadCurve(to: CGPoint(x: c + 0.5, y: h - 4), control: CGPoint(x: c + 1.5, y: h))
            path.addLine(to: CGPoint(x: 0.6, y: 4.5))
            path.addQuadCurve(to: CGPoint(x: 4.5, y: 0), control: .zero)
            path.closeSubpath()
        }
        .offsetBy(dx: rect.minX, dy: rect.minY)
    }
}

/// The largest button: a keystone whose head and foot are bowed like an arch.
struct GateBowedKeystone: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, c = h * 0.15
        return Path { path in
            path.move(to: CGPoint(x: c * 0.4, y: h * 0.12))
            path.addQuadCurve(to: CGPoint(x: w - c * 0.4, y: h * 0.12), control: CGPoint(x: w / 2, y: -h * 0.06))
            path.addQuadCurve(to: CGPoint(x: w - 1, y: h * 0.2), control: CGPoint(x: w, y: h * 0.13))
            path.addLine(to: CGPoint(x: w - c, y: h * 0.94))
            path.addQuadCurve(to: CGPoint(x: w - c - 6, y: h), control: CGPoint(x: w - c - 1, y: h))
            path.addQuadCurve(to: CGPoint(x: c + 6, y: h), control: CGPoint(x: w / 2, y: h * 0.91))
            path.addQuadCurve(to: CGPoint(x: c, y: h * 0.94), control: CGPoint(x: c + 1, y: h))
            path.addLine(to: CGPoint(x: 1, y: h * 0.2))
            path.addQuadCurve(to: CGPoint(x: c * 0.4, y: h * 0.12), control: CGPoint(x: 0, y: h * 0.13))
            path.closeSubpath()
        }
        .offsetBy(dx: rect.minX, dy: rect.minY)
    }
}

/// A picture's place in the wall: straight sides under a flat arch.
struct GateNiche: InsettableShape {
    var bow: CGFloat
    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> GateNiche { GateNiche(bow: bow, inset: inset + amount) }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset), foot = max(1, min(5, r.width / 2) - inset * 0.5)
        return Path { path in
            path.move(to: CGPoint(x: r.minX, y: r.minY + bow))
            // Two quarters of an ellipse.
            path.addCurve(to: CGPoint(x: r.midX, y: r.minY), control1: CGPoint(x: r.minX, y: r.minY + bow * 0.45), control2: CGPoint(x: r.minX + r.width * 0.22, y: r.minY))
            path.addCurve(to: CGPoint(x: r.maxX, y: r.minY + bow), control1: CGPoint(x: r.maxX - r.width * 0.22, y: r.minY), control2: CGPoint(x: r.maxX, y: r.minY + bow * 0.45))
            path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - foot))
            path.addQuadCurve(to: CGPoint(x: r.maxX - foot, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
            path.addLine(to: CGPoint(x: r.minX + foot, y: r.maxY))
            path.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - foot), control: CGPoint(x: r.minX, y: r.maxY))
            path.closeSubpath()
        }
    }
}

/// The plate a number stands on: a keystone with a bowed head and foot, drawn 58 by 28.
struct GatePlate: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x / 58 * rect.width, y: rect.minY + (y - 0.5) / 27 * rect.height) }
        return Path { path in
            path.move(to: at(2, 3.5))
            path.addQuadCurve(to: at(56, 3.5), control: at(29, -1.5))
            path.addQuadCurve(to: at(57.5, 6), control: at(58, 4))
            path.addLine(to: at(53, 25))
            path.addQuadCurve(to: at(50, 26.8), control: at(52.5, 27))
            path.addQuadCurve(to: at(8, 26.8), control: at(29, 24.3))
            path.addQuadCurve(to: at(5, 25), control: at(5.5, 27))
            path.addLine(to: at(0.5, 6))
            path.addQuadCurve(to: at(2, 3.5), control: at(0, 4))
            path.closeSubpath()
        }
    }
}

struct GateArch: Shape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let left = rect.minX + inset, right = rect.maxX - inset, radius = max(0, (right - left) / 2), top = rect.minY + inset
        return Path { path in
            path.move(to: CGPoint(x: left, y: rect.maxY))
            path.addLine(to: CGPoint(x: left, y: top + radius))
            path.addArc(center: CGPoint(x: rect.midX, y: top + radius), radius: radius, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: right, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// One small gate: shut (still to come), past (light left in it) or open (now). It is the phase, and on a creature it says "not yet".
struct GateDoorway: View {
    enum Condition: Equatable { case shut, past, open }
    let condition: Condition
    var yours = true

    var body: some View {
        GeometryReader { proxy in
            let rim = proxy.size.width * 0.16
            ZStack {
                GateArch().fill(GateStyle.stoneFace)
                GateArch(inset: rim).fill(inside)
                if condition == .shut {
                    Rectangle().fill(Color(hex: 0xD9CBB2)).frame(width: 1).padding(.top, rim)
                }
                GateArch(inset: rim).stroke(GateStyle.stoneLine, lineWidth: 0.7)
                GateArch().stroke(GateStyle.stoneLine, lineWidth: 1)
            }
        }
        .accessibilityHidden(true)
    }

    private var inside: AnyShapeStyle {
        switch condition {
        case .shut: AnyShapeStyle(Color(hex: 0x6F6350))
        case .past: AnyShapeStyle(Color(hex: yours ? 0xFFC95C : 0x8FB4EE))
        case .open: AnyShapeStyle(yours ? GateStyle.openLight : LinearGradient(colors: [.white, Color(hex: 0xBFD9FF)], startPoint: .top, endPoint: .bottom))
        }
    }
}

/// The one mark of a commander, 24 by 14.
struct GateCrown: View {
    let width: CGFloat

    private struct Outline: Shape {
        func path(in rect: CGRect) -> Path {
            let points: [(CGFloat, CGFloat)] = [(2, 13), (0.8, 3.5), (7, 7.5), (12, 0.8), (17, 7.5), (23.2, 3.5), (22, 13)]
            return Path { path in
                path.addLines(points.map { CGPoint(x: rect.minX + $0.0 / 24 * rect.width, y: rect.minY + $0.1 / 14 * rect.height) })
                path.closeSubpath()
            }
        }
    }

    var body: some View {
        Outline().fill(Color(hex: 0xFFC94D))
            .background(Outline().stroke(Color(hex: GateStyle.outline), style: StrokeStyle(lineWidth: 3, lineJoin: .round)))
            .frame(width: width, height: width * 14 / 24)
            .accessibilityHidden(true)
    }
}
