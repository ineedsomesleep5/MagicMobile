import SwiftUI
import UIKit

/// Ember (docs/THEMES.md): a neon night. Everything that is drawn by hand here is decided in this file: the colours, the letters, the
/// slanted plate with its thin edge, and the one yellow slab of a page. The board keeps its night table and its tiles of metal.
enum EmberStyle {
    // MARK: Colour

    static let ink: UInt32 = 0x0A0616, night: UInt32 = 0x120B24
    /// A plate's edge at rest, and a chosen plate's whole face.
    static let magenta: UInt32 = 0xFF2A86, cyan: UInt32 = 0x33E6F4
    /// The one main action of a page, and nothing else large.
    static let yellow: UInt32 = 0xFFEA12
    static let gold: UInt32 = 0xFFC53A, lilac: UInt32 = 0xB9A7D6, pale: UInt32 = 0xE9DDF7, frost: UInt32 = 0xCFF6FF, rose: UInt32 = 0xFF7DB3
    static let name: UInt32 = 0xFFFFFF, paper: UInt32 = 0xFFFFFF
    static let text = Color(hex: paper)
    static func edge(_ on: Bool) -> Color { Color(hex: on ? cyan : magenta) }
    /// The metal of the board: shields, swords, your portrait.
    static let brass: [UInt32] = [0xFFF0BE, 0xE0A244, 0x7A4517], steel: [UInt32] = [0xE6F4F4, 0x8FB2B8, 0x2F4E58]
    static let bar: [UInt32] = [0x8CF5FF, 0x1683E0]

    static func blend(_ colors: [UInt32], _ places: [CGFloat]? = nil, from: UnitPoint = .top, to: UnitPoint = .bottom) -> LinearGradient {
        LinearGradient(stops: colors.indices.map { .init(color: Color(hex: colors[$0]), location: places?[$0] ?? CGFloat($0) / CGFloat(max(colors.count - 1, 1))) }, startPoint: from, endPoint: to)
    }

    /// The colour of a card's ribbon and, mixed into the steel, of its rim: light, then dark.
    static func enamel(_ tint: LookTint) -> [UInt32] {
        switch tint {
        case .white: [0xFFE9B0, 0xC99A3C]
        case .blue: [0x6FC3FF, 0x1B5FAE]
        case .black: [0xB79AD6, 0x523A73]
        case .red: [0xFF8A5C, 0xB52A18]
        case .green: [0x6FE08F, 0x1E7A43]
        case .many: [0xFFDB7A, 0xB9791F]
        case .none: [0xC9D5DE, 0x5E6E7B]
        }
    }
    /// The glass behind the picture.
    static func glass(_ tint: LookTint) -> UInt32 {
        switch tint {
        case .white: 0x6B5526
        case .blue: 0x123F6E
        case .black: 0x35204F
        case .red: 0x6B1C14
        case .green: 0x12492F
        case .many: 0x5A3A14
        case .none: 0x33424D
        }
    }

    static func hex(_ color: UIColor) -> UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: nil)
        func part(_ c: CGFloat) -> UInt32 { UInt32(min(1, max(0, c)) * 255 + 0.5) }
        return part(r) << 16 | part(g) << 8 | part(b)
    }
    /// So much of the second in the first.
    static func blend(_ a: UInt32, _ b: UInt32, _ share: CGFloat) -> UInt32 {
        [16, 8, 0].reduce(0) { sum, at in
            let x = CGFloat(a >> at & 255), y = CGFloat(b >> at & 255)
            return sum | UInt32(x + (y - x) * share + 0.5) << at
        }
    }
    static func cg(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
    static func mix(_ a: UInt32, _ b: UInt32, _ share: CGFloat) -> UInt32 {
        [16, 8, 0].reduce(0) { sum, shift in
            let x = CGFloat((a >> UInt32(shift)) & 255), y = CGFloat((b >> UInt32(shift)) & 255)
            return sum | UInt32((x + (y - x) * share).rounded()) << UInt32(shift)
        }
    }

    // MARK: Type

    /// title: names, numbers, buttons and headlines, in capitals. label: everything else one reads.
    enum Face: Hashable { case title, label }

    static func uiFont(_ face: Face, _ size: CGFloat, _ weight: UIFont.Weight = .bold) -> UIFont {
        let name = switch face {
        case .title: "BarlowCondensed-BlackItalic"
        case .label: weight.rawValue >= UIFont.Weight.semibold.rawValue ? "BarlowCondensed-ExtraBoldItalic" : "BarlowCondensed-SemiBold"
        }
        return UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: weight)
    }
    /// How the loud face is written.
    static func loud(_ text: String, _ face: Face = .title) -> String { face == .title ? text.localizedUppercase : text }
    static func font(_ face: Face, _ size: CGFloat, _ weight: UIFont.Weight = .bold) -> Font { Font(uiFont(face, size, weight) as CTFont) }

    static func weight(_ weight: Font.Weight) -> UIFont.Weight {
        switch weight {
        case .ultraLight, .thin, .light, .regular, .medium: .medium
        case .semibold: .semibold
        case .heavy, .black: .heavy
        default: .bold
        }
    }

    static let press = Animation.easeOut(duration: 0.08)
    static let release = Animation.spring(response: 0.2, dampingFraction: 0.7)
}

// MARK: Shapes

/// The plate everything stands on: a bar leaning by `slant`, its upper edge to the right.
struct EmberPlateShape: InsettableShape {
    var slant: CGFloat = 8
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let h = max(rect.height, 1), lean = min(slant, rect.width / 2), d = min(inset, h / 2), side = d * (h * h + lean * lean).squareRoot() / h
        let top = lean * (1 - d / h), foot = lean * d / h
        return Path { path in
            path.addLines([CGPoint(x: rect.minX + top + side, y: rect.minY + d), CGPoint(x: rect.maxX - foot - side, y: rect.minY + d),
                           CGPoint(x: rect.maxX - top - side, y: rect.maxY - d), CGPoint(x: rect.minX + foot + side, y: rect.maxY - d)])
            path.closeSubpath()
        }
    }
    func inset(by amount: CGFloat) -> EmberPlateShape { EmberPlateShape(slant: slant, inset: inset + amount) }
}

/// Draws the design's own outlines: "M x y", "L", "H", "V", "Q x y x y" and "Z", absolute, in the design's points.
enum EmberPath {
    static func make(_ text: String) -> CGPath {
        let path = CGMutablePath(), scanner = Scanner(string: text)
        scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,")
        var command: Character = "M", at = CGPoint.zero
        func number() -> CGFloat? { scanner.scanDouble().map { CGFloat($0) } }
        while !scanner.isAtEnd {
            if let letter = scanner.scanCharacters(from: CharacterSet(charactersIn: "MLHVQZ"))?.last { command = letter }
            switch command {
            case "Z": path.closeSubpath(); continue
            case "H": guard let x = number() else { return path }; at.x = x; path.addLine(to: at)
            case "V": guard let y = number() else { return path }; at.y = y; path.addLine(to: at)
            case "Q":
                guard let a = number(), let b = number(), let x = number(), let y = number() else { return path }
                at = CGPoint(x: x, y: y); path.addQuadCurve(to: at, control: CGPoint(x: a, y: b))
            default:
                guard let x = number(), let y = number() else { return path }
                at = CGPoint(x: x, y: y)
                if command == "M" { path.move(to: at); command = "L" } else { path.addLine(to: at) }
            }
        }
        return path
    }
}

// MARK: Pictures made once

/// Everything Ember draws and keeps. Tiles are large and many, small signs are cheap: both are counted by their size in memory.
enum EmberPictures {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 48 << 20
        return cache
    }()

    static func find(_ key: String) -> UIImage? { cache.object(forKey: key as NSString) }
    static func keep(_ image: UIImage, _ key: String) {
        cache.setObject(image, forKey: key as NSString, cost: Int(image.size.width * image.scale * image.size.height * image.scale * 4))
    }
    static func kept(_ key: String, make: () -> UIImage) -> UIImage {
        if let image = find(key) { return image }
        let image = make()
        keep(image, key)
        return image
    }

    static func draw(_ size: CGSize, scale: CGFloat, _ paint: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { paint($0.cgContext) }
    }
}

extension CGContext {
    func ember(fill path: CGPath, _ colors: [UInt32], _ places: [CGFloat]? = nil, alpha: [CGFloat]? = nil, from: CGPoint, to: CGPoint) {
        let colors = colors.enumerated().map { EmberStyle.cg($1, alpha?[$0] ?? 1) }
        guard let blend = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: places) else { return }
        saveGState()
        addPath(path); clip()
        drawLinearGradient(blend, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        restoreGState()
    }
    func ember(fill path: CGPath, _ color: UInt32, _ alpha: CGFloat = 1) {
        setFillColor(EmberStyle.cg(color, alpha)); addPath(path); fillPath()
    }
    func ember(stroke path: CGPath, _ color: UInt32, _ width: CGFloat, _ alpha: CGFloat = 1) {
        setStrokeColor(EmberStyle.cg(color, alpha)); setLineWidth(width); setLineJoin(.round); setLineCap(.round); addPath(path); strokePath()
    }
}
