import SwiftUI
import UIKit

/// Ember (docs/THEMES.md): a table at night, moonlight on their half and a candle on yours. Dark plates with a metal rim, figures that
/// stand out over them, one glowing seam between the halves, and orange for the one thing to do next.
enum EmberStyle {
    // MARK: Colour

    static let ink: UInt32 = 0x120710
    static let number: UInt32 = 0xFFF4DC, name: UInt32 = 0xFFF6E2, paper: UInt32 = 0xFFF1D6
    static let warmNumber: UInt32 = 0xFFE2A8
    static let warm = Color(hex: 0xFFD79A), cool = Color(hex: 0xDDF6FF), text = Color(hex: 0xFFF1D6)
    static let orange: [UInt32] = [0xFF8A4A, 0xE2480F, 0x9E1F06]
    static let brass: [UInt32] = [0xFFF0BE, 0xE0A244, 0x7A4517]
    static let plate: [UInt32] = [0x2C1B33, 0x1D1124, 0x130A18]
    static let brassFill = blend(brass, [0, 0.45, 1]), plateFill = blend(plate), orangeFill = blend(orange)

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

    /// title: names, numbers and the few loud words. label: everything you read.
    enum Face: Hashable { case title, label }

    static func uiFont(_ face: Face, _ size: CGFloat, _ weight: UIFont.Weight = .bold) -> UIFont {
        switch face {
        case .title:
            guard let font = UIFont(name: "Caprasimo-Regular", size: size) else { return .systemFont(ofSize: size, weight: .black) }
            // Its figures hang below the line unless asked not to.
            return UIFont(descriptor: font.fontDescriptor.addingAttributes([.featureSettings: [[
                UIFontDescriptor.FeatureKey.type: kNumberCaseType, UIFontDescriptor.FeatureKey.selector: kUpperCaseNumbersSelector]]]), size: size)
        case .label:
            let name = switch weight { case .regular, .medium: "AlegreyaSans-Medium"; case .heavy, .black: "AlegreyaSans-ExtraBold"; default: "AlegreyaSans-Bold" }
            guard let font = UIFont(name: name, size: size) else { return .systemFont(ofSize: size, weight: weight) }
            return UIFont(descriptor: font.fontDescriptor.addingAttributes([.featureSettings: [[
                UIFontDescriptor.FeatureKey.type: kNumberCaseType, UIFontDescriptor.FeatureKey.selector: kUpperCaseNumbersSelector]]]), size: size)
        }
    }
    static func font(_ face: Face, _ size: CGFloat, _ weight: UIFont.Weight = .bold) -> Font { Font(uiFont(face, size, weight) as CTFont) }

    static func weight(_ weight: Font.Weight) -> UIFont.Weight {
        switch weight {
        case .ultraLight, .thin, .light, .regular, .medium: .medium
        case .semibold: .semibold
        case .heavy, .black: .heavy
        default: .bold
        }
    }

    static let quiet: [UInt32] = [0x7A4B2E, 0x4A2918, 0x26120B]
    static let quietFill = blend(quiet)

    static let press = Animation.easeOut(duration: 0.08)
    static let release = Animation.spring(response: 0.2, dampingFraction: 0.7)
}

// MARK: Shapes

/// A bar with its four corners cut, like every plate here.
struct EmberPlateShape: InsettableShape {
    var cut: CGFloat = 10
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: inset, dy: inset), c = max(0, min(cut - inset * 0.42, box.width / 2, box.height / 2))
        return Path { path in
            path.addLines([CGPoint(x: box.minX + c, y: box.minY), CGPoint(x: box.maxX - c, y: box.minY), CGPoint(x: box.maxX, y: box.minY + c), CGPoint(x: box.maxX, y: box.maxY - c),
                           CGPoint(x: box.maxX - c, y: box.maxY), CGPoint(x: box.minX + c, y: box.maxY), CGPoint(x: box.minX, y: box.maxY - c), CGPoint(x: box.minX, y: box.minY + c)])
            path.closeSubpath()
        }
    }
    func inset(by amount: CGFloat) -> EmberPlateShape { EmberPlateShape(cut: cut, inset: inset + amount) }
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
