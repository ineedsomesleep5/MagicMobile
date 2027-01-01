import SwiftUI
import UIKit

/// Ink's colours, type and numbers. One idea: what matters is a brush stroke, everything else is a blade cut. Painted ink is for
/// the phase and for choices; what must be read fast is always type.
enum InkStyle {
    // MARK: Colours

    static let ink: UInt32 = 0x0B0A0C
    static let bone: UInt32 = 0xF6EEDD
    /// The other side of the table: their frames and life plate, and their words. Never yours.
    static let cold: UInt32 = 0x8390FF
    static let coldInk: UInt32 = 0xA9B2FF
    static let destroy: UInt32 = 0xFF5A45

    /// The one bright colour, from the deck. Several colours take green, no colour takes bone.
    static func accent(_ tint: LookTint) -> UInt32 {
        switch tint {
        case .white: 0xFFD84A
        case .blue: 0x19D3FF
        case .black: 0xD05CFF
        case .red: 0xFF3420
        case .green, .many: 0xB9F20D
        case .none: bone
        }
    }

    /// A land's border: the colour it makes.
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

    /// A main button that can't be pressed yet: its colour drained, its word still readable in ink.
    static func drained(_ hex: UInt32) -> UInt32 {
        let parts = [hex >> 16 & 0xFF, hex >> 8 & 0xFF, hex & 0xFF].map(Double.init)
        let grey = parts[0] * 0.3 + parts[1] * 0.59 + parts[2] * 0.11
        // Every colour ends equally light, so ink on it always has its contrast.
        let mixed = parts.map { (grey * 0.75 + $0 * 0.25) * 128 / max(grey, 1) }.map { UInt32(min(255, $0)) }
        return mixed[0] << 16 | mixed[1] << 8 | mixed[2]
    }

    // MARK: Numbers

    /// The seam and all writing on it fall this much for each point to the left.
    static let slope: CGFloat = 0.07
    /// Rows of cards lean with the seam, but less: their tap areas stay straight.
    static let rowSlope: CGFloat = 0.04
    static let tilt: Angle = .degrees(-4)
    static let leastName: CGFloat = 11.5
    /// Cards narrower than this carry their marks inside.
    static let smallCard: CGFloat = 70

    // MARK: Type

    enum Face: String, CaseIterable {
        case display = "Anton-Regular"
        case label = "BarlowCondensed-ExtraBoldItalic"
        case heavy = "BarlowCondensed-BlackItalic"
        case text = "BarlowCondensed-SemiBold"
    }

    private static let shipped: Set<Face> = Set(Face.allCases.filter { UIFont(name: $0.rawValue, size: 12) != nil })

    /// The look's type at a fixed size; the system's narrow cuts while its own fonts are not in the app.
    static func font(_ face: Face, _ size: CGFloat) -> Font {
        if shipped.contains(face) { return .custom(face.rawValue, fixedSize: size) }
        switch face {
        case .display: return .system(size: size, weight: .heavy).width(.compressed)
        case .label, .heavy: return .system(size: size, weight: .heavy).width(.compressed).italic()
        case .text: return .system(size: size, weight: .semibold).width(.condensed)
        }
    }

    static func uiFont(_ face: Face, _ size: CGFloat) -> UIFont {
        if shipped.contains(face), let font = UIFont(name: face.rawValue, size: size) { return font }
        switch face {
        case .display, .label, .heavy: return .systemFont(ofSize: size, weight: .heavy, width: .compressed)
        case .text: return .systemFont(ofSize: size, weight: .semibold, width: .condensed)
        }
    }

    private static let widths = NSCache<NSString, NSNumber>()

    /// A text's width at one point of size.
    static func unit(_ text: String, _ face: Face) -> CGFloat {
        let key = "\(face.rawValue)|\(text)" as NSString
        if let known = widths.object(forKey: key) { return CGFloat(known.doubleValue) }
        let width = (text as NSString).size(withAttributes: [.font: uiFont(face, 100)]).width / 100
        widths.setObject(NSNumber(value: Double(width)), forKey: key)
        return width
    }
}

private struct InkRoleKey: EnvironmentKey { static let defaultValue = LookBoardButtonStyle.Role.main }

extension EnvironmentValues {
    /// Your deck's colour, for the parts whose model doesn't carry it.
    var inkTint: LookTint { lookTint == .none ? .many : lookTint }
    /// What kind of button a label stands in.
    var inkRole: LookBoardButtonStyle.Role {
        get { self[InkRoleKey.self] }
        set { self[InkRoleKey.self] = newValue }
    }
}

// MARK: Cuts

/// The blade cut every slab and card has: straight lines, leaning, no round corner. The cut never grows with the slab.
struct InkSlab: InsettableShape {
    var cut: CGFloat = 4
    var rise: CGFloat = 2
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let i = insetAmount
        return Path { path in
            path.move(to: CGPoint(x: rect.minX + cut + i, y: rect.minY + i))
            path.addLine(to: CGPoint(x: rect.maxX - i, y: rect.minY + rise + i))
            path.addLine(to: CGPoint(x: rect.maxX - cut - i, y: rect.maxY - i))
            path.addLine(to: CGPoint(x: rect.minX + i, y: rect.maxY - rise - i))
            path.closeSubpath()
        }
    }

    func inset(by amount: CGFloat) -> InkSlab {
        var slab = self
        slab.insetAmount += amount
        return slab
    }
}

/// Ink's own small signs, as outlines on a grid.
struct InkSign: Shape {
    enum Kind { case crown, attack, block, gear, chat }
    let kind: Kind

    private var grid: CGSize {
        switch kind {
        case .crown: CGSize(width: 24, height: 21)
        case .attack, .block: CGSize(width: 22, height: 19)
        case .gear, .chat: CGSize(width: 24, height: 24)
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        func line(_ points: [(CGFloat, CGFloat)], closed: Bool = true) {
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            if closed { path.closeSubpath() }
        }
        switch kind {
        case .crown: line([(2, 7), (7, 11), (12, 3), (17, 11), (22, 7), (19.5, 19), (4.5, 19)])
        case .attack: line([(11, 2), (20, 11), (20, 17), (11, 9), (2, 17), (2, 11)])
        case .block: line([(3, 2), (19, 2), (19, 10), (11, 18), (3, 10)])
        case .chat: line([(4, 4.5), (20, 4.5), (20, 16), (11, 16), (6.5, 20), (6.5, 16), (4, 16)])
        case .gear:
            path.addEllipse(in: CGRect(x: 8.8, y: 8.8, width: 6.4, height: 6.4))
            for ray in 0..<8 {
                let angle = CGFloat(ray) * .pi / 4
                line([(12 + 6.5 * cos(angle), 12 + 6.5 * sin(angle)), (12 + 9.5 * cos(angle), 12 + 9.5 * sin(angle))], closed: false)
            }
        }
        let scale = min(rect.width / grid.width, rect.height / grid.height)
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale))
    }
}

/// A sign cut from one colour with an ink edge around it.
struct InkMark: View {
    let kind: InkSign.Kind
    let color: UInt32
    let width: CGFloat

    var body: some View {
        InkSign(kind: kind).stroke(Color(hex: InkStyle.ink), style: StrokeStyle(lineWidth: max(3, width * 0.17), lineJoin: .miter))
            .overlay(InkSign(kind: kind).fill(Color(hex: color)))
            .frame(width: width, height: width * 0.86)
    }
}

// MARK: Pictures made once

/// Glows, shadows and outlined numbers, each drawn once and then only stretched or shown. A live blur or shadow for each of
/// 45 tiles would cost an extra pass every frame.
enum InkSprite {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 300
        return cache
    }()

    /// How far the light reaches past the card.
    static let reach: CGFloat = 12

    /// A card's outline in one colour with soft light around it, to stand behind the card.
    static func halo(_ hex: UInt32, blur: CGFloat) -> UIImage {
        made("halo|\(hex)|\(blur)") {
            let scale: CGFloat = 2, side: CGFloat = 72
            let format = UIGraphicsImageRendererFormat()
            format.scale = scale
            return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
                let color = UIColor(Color(hex: hex))
                let slab = InkSlab().path(in: CGRect(x: reach, y: reach, width: side - 2 * reach, height: side - 2 * reach)).cgPath
                // A context's shadow counts in pixels.
                context.cgContext.setShadow(offset: .zero, blur: blur * scale, color: color.cgColor)
                context.cgContext.setFillColor(color.cgColor)
                context.cgContext.addPath(slab)
                context.cgContext.fillPath()
            }
        }
    }

    /// Letters with an ink edge, for numbers that stand on art or on the table.
    static func outlined(_ text: String, face: InkStyle.Face, size: CGFloat, color: UInt32, edge: CGFloat) -> UIImage {
        let size = (size * 2).rounded() / 2
        return made("text|\(text)|\(face.rawValue)|\(size)|\(color)|\(edge)") {
            let font = InkStyle.uiFont(face, size)
            let measured = (text as NSString).size(withAttributes: [.font: font])
            // Italic letters lean out of their own width.
            let lean = face == .display ? 0 : size * 0.12
            let canvas = CGSize(width: ceil(measured.width + 2 * edge + lean), height: ceil(measured.height + 2 * edge))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 3
            return UIGraphicsImageRenderer(size: canvas, format: format).image { context in
                context.cgContext.setLineJoin(.round)
                let origin = CGPoint(x: edge, y: edge)
                (text as NSString).draw(at: origin, withAttributes: [
                    .font: font, .strokeColor: UIColor(Color(hex: InkStyle.ink)), .strokeWidth: 2 * edge / size * 100
                ])
                (text as NSString).draw(at: origin, withAttributes: [.font: font, .foregroundColor: UIColor(Color(hex: color))])
            }
        }
    }

    private static func made(_ key: String, _ draw: () -> UIImage) -> UIImage {
        if let known = cache.object(forKey: key as NSString) { return known }
        let image = draw()
        cache.setObject(image, forKey: key as NSString)
        return image
    }
}

/// Light or shadow in the shape of a card, behind it.
struct InkHalo: View {
    let color: UInt32
    var blur: CGFloat = 5

    var body: some View {
        let cap = InkSprite.reach * 2
        Image(uiImage: InkSprite.halo(color, blur: blur))
            .resizable(capInsets: EdgeInsets(top: cap, leading: cap, bottom: cap, trailing: cap))
            .padding(-InkSprite.reach)
    }
}

struct InkOutlined: View {
    let text: String
    let size: CGFloat
    var face: InkStyle.Face = .display
    var color: UInt32 = InkStyle.bone
    var edge: CGFloat = 2.5
    /// The room its line takes, so numbers can stand close to an edge.
    var line: CGFloat? = nil

    var body: some View {
        Image(uiImage: InkSprite.outlined(text, face: face, size: size, color: color, edge: edge))
            .frame(height: line ?? size * 1.2)
            .accessibilityHidden(true)
    }
}

// MARK: Standing askew

/// Leans letters like the brush does, round their own middle.
struct InkSkew: GeometryEffect {
    var degrees: Double = -7

    func effectValue(size: CGSize) -> ProjectionTransform {
        let lean = CGFloat(tan(degrees * .pi / 180))
        return ProjectionTransform(CGAffineTransform(a: 1, b: 0, c: lean, d: 1, tx: -lean * size.height / 2, ty: 0))
    }
}

/// Moves a part up or down by where it stands across the screen, so a row runs with the seam. Only the drawing moves.
struct InkSlant: ViewModifier {
    var slope = InkStyle.slope
    private static var window: CGFloat? {
        UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.windows.first?.bounds.width }.first
    }

    func body(content: Content) -> some View {
        // The window's middle, not the screen's: on an iPad the app may have only part of it.
        let slope = self.slope, middle = (Self.window ?? UIScreen.main.bounds.width) / 2
        content.visualEffect { view, proxy in
            view.offset(y: -slope * (proxy.frame(in: .global).midX - middle))
        }
    }
}
