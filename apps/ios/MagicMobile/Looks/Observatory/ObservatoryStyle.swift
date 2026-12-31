import SwiftUI
import UIKit

/// Observatory (docs/THEMES.md): blue lacquer, engraved brass and one glass planet that travels. Gold is you, ice blue is the other
/// player. Its colours, type and numbers in one place.
enum ObservatoryStyle {
    // MARK: Colour

    static let night: UInt32 = 0x0A1230
    static let paper: UInt32 = 0xFFFFFF, gold: UInt32 = 0xFFE3A3, loss: UInt32 = 0xFF9A86, ice: UInt32 = 0xCFE0FF
    static let brass = Color(hex: 0xC9A86A), brassBright = Color(hex: gold)
    static let glow = Color(hex: 0xFFCE78), exile = Color(hex: 0xCFD6FF)
    static let title = Color(hex: 0xF6F1E4), mist = Color(hex: 0xD3DCF8)

    static let lamp = LinearGradient(stops: [.init(color: Color(hex: 0xFFF6DC), location: 0), .init(color: Color(hex: 0xFFDC92), location: 0.62),
                                             .init(color: Color(hex: 0xF6BF62), location: 1)], startPoint: .top, endPoint: .bottom)
    static let lampPressed = LinearGradient(colors: [Color(hex: 0xE2C078), Color(hex: 0xF0C877)], startPoint: .top, endPoint: .bottom)
    static let lampOff = LinearGradient(colors: [Color(hex: 0xA09779), Color(hex: 0x8F8668)], startPoint: .top, endPoint: .bottom)
    static let glass = LinearGradient(stops: [.init(color: Color(hex: 0x3A5AA8), location: 0), .init(color: Color(hex: 0x263F85), location: 0.55),
                                              .init(color: Color(hex: 0x1A2D69), location: 1)], startPoint: .top, endPoint: .bottom)

    /// The plain light of a card while it attacks.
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

    enum Face: Hashable { case title, name, number }

    /// The app's one way to Observatory's fonts. Until Marcellus and Alegreya Sans ship, the system's serif and condensed width stand
    /// in. Sizes are fixed: Larger Text must not break the board.
    static func uiFont(_ face: Face, size: CGFloat) -> UIFont {
        switch face {
        case .title:
            if let family = titleFamily { return bundled(family, weight: .regular, size: size) }
            let system = UIFont.systemFont(ofSize: size, weight: .regular)
            return system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? system
        case .name:
            if let family = nameFamily { return bundled(family, weight: .heavy, size: size) }
            return .systemFont(ofSize: size, weight: .bold, width: .condensed)
        case .number:
            if let family = nameFamily { return bundled(family, weight: .black, size: size) }
            return .systemFont(ofSize: size, weight: .heavy)
        }
    }
    static func font(_ face: Face, size: CGFloat) -> Font { Font(uiFont(face, size: size) as CTFont) }

    private static let titleFamily = installed("Marcellus"), nameFamily = installed("Alegreya Sans")
    private static func installed(_ name: String) -> String? { UIFont.fontNames(forFamilyName: name).isEmpty ? nil : name }
    private static func bundled(_ family: String, weight: UIFont.Weight, size: CGFloat) -> UIFont {
        UIFont(descriptor: UIFontDescriptor(fontAttributes: [.family: family, .traits: [UIFontDescriptor.TraitKey.weight: weight]]), size: size)
    }

    // MARK: Numbers

    /// A permanent's measures.
    struct Tile: Equatable {
        let width: CGFloat, land: Bool, commander: Bool

        var small: Bool { width <= 70 }
        var corner: CGFloat { land ? 5 : small ? 4.5 : 6 }
        var name: CGFloat { min(18, max(11.5, width * 0.155)) }
        var nameFloor: CGFloat { max(11.5, name * 0.85) }
        var number: CGFloat { max(17, (width * 0.225).rounded()) }
        var count: CGFloat { max(16, number - 3) }
        var landNumber: CGFloat { width > 44 ? 20 : 16 }
        var landBorder: CGFloat { width > 44 ? 3 : 2.6 }
        /// The hairline round a permanent; a dark one follows outside it.
        var line: CGFloat { commander ? 1.6 : 1.1 }
        var edge: CGFloat { land ? 1 : line + 1 }
        /// How far each card of a pile stands out behind the one before.
        var step: CGFloat { width >= 80 ? 2.6 : 1.7 }
        var tilt: Double { land ? 6 : 7 }
        var counter: CGFloat { small ? 20 : 24 }
        var keyword: CGFloat { min(16, max(11, width * 0.15)) }
    }

    static let press = Animation.easeOut(duration: 0.09)
    static let release = Animation.spring(response: 0.22, dampingFraction: 0.7)
    /// The traveller's run to a new station.
    static let travel = Animation.timingCurve(0.3, 0, 0.2, 1, duration: 0.32)
}

/// Words and numbers on card art, drawn once into a small picture with their dark edge and kept: a full board has some hundred.
struct ObservatoryInk: View {
    let text: String
    var color: UInt32 = ObservatoryStyle.paper
    let face: ObservatoryStyle.Face
    let size: CGFloat
    /// Numbers carry a full dark outline; names lie on their own shade and need a hint of one.
    let outline: CGFloat
    @Environment(\.displayScale) private var scale

    init(_ text: String, color: UInt32 = ObservatoryStyle.paper, face: ObservatoryStyle.Face = .number, size: CGFloat, outline: CGFloat = 1.25) {
        self.text = text
        self.color = color
        self.face = face
        self.size = (size * 2).rounded() / 2
        self.outline = outline
    }

    /// Its layout box is the letters alone, from the top of a capital to the baseline; the edge hangs over.
    var body: some View {
        Image(uiImage: image).padding(-Self.edge).accessibilityHidden(true)
    }

    /// Room around the letters for the outline and for tails (y, g, the slash).
    private static let edge: CGFloat = 8
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 400
        return cache
    }()

    static func width(_ text: String, face: ObservatoryStyle.Face = .number, size: CGFloat) -> CGFloat {
        ceil(NSAttributedString(string: text, attributes: [.font: ObservatoryStyle.uiFont(face, size: size)]).size().width)
    }

    /// The largest size up to `size` at which the text is no wider than `room`.
    static func fitting(_ text: String, face: ObservatoryStyle.Face = .number, size: CGFloat, room: CGFloat) -> CGFloat {
        let width = width(text, face: face, size: size)
        return width <= room ? size : max(8, (size * room / width * 2).rounded(.down) / 2)
    }

    private var image: UIImage {
        let key = "\(text)\u{1F}\(color)|\(face)|\(size)|\(outline)|\(scale)" as NSString
        if let kept = Self.cache.object(forKey: key) { return kept }
        let edge = Self.edge, font = ObservatoryStyle.uiFont(face, size: size)
        func string(_ color: UInt32) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor(Color(hex: color))])
        }
        let words = string(color)
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = scale
        format.opaque = false
        let box = CGSize(width: ceil(words.size().width) + 2 * edge, height: ceil(font.capHeight) + 2 * edge)
        let image = UIGraphicsImageRenderer(size: box, format: format).image { _ in
            // String drawing starts at the top of the line; the capitals start lower.
            let origin = CGPoint(x: edge, y: edge - (font.ascender - font.capHeight))
            if outline > 0 {
                let dark = string(0x050A26), corner = outline * 0.75
                for (x, y) in [(-outline, 0), (outline, 0), (0, -outline), (0, outline), (0, outline * 2), (-corner, -corner), (corner, -corner),
                               (-corner, corner), (corner, corner)] {
                    dark.draw(at: CGPoint(x: origin.x + x, y: origin.y + y))
                }
            }
            words.draw(at: origin)
        }
        Self.cache.setObject(image, forKey: key)
        return image
    }
}
