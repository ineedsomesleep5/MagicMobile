import SwiftUI
import UIKit

extension LookSkin {
    /// Modern's pages: near-black, warm white words in a large serif, one ember call to action. The accent is a pale gold that suits
    /// every deck; Home alone takes its colour from yours.
    static let modern = LookSkin(
        text: ModernStyle.ink, dimming: 0.72,
        gold: Color(hex: 0xF2DCAE), ember: Color(hex: 0xFF6A2B), seam: Color(hex: 0xFF6A2B),
        win: ModernStyle.gold, loss: Color(hex: 0xFF9A92),
        metal: LinearGradient(colors: [Color(hex: 0xFFFDF6), Color(hex: 0xF4C968), Color(hex: 0xB98332)], startPoint: .top, endPoint: .bottom),
        pewter: LinearGradient(colors: [Color(hex: 0xD8D2C6), Color(hex: 0x98948C)], startPoint: .top, endPoint: .bottom),
        goldFill: LinearGradient(colors: [Color(hex: 0xF8E8C6), Color(hex: 0xE4C78E)], startPoint: .top, endPoint: .bottom),
        onGold: Color(hex: 0x0D1015),
        orange: LinearGradient(stops: [.init(color: Color(hex: 0xC4300C), location: 0), .init(color: Color(hex: 0xF0501A), location: 0.6), .init(color: Color(hex: 0xFF7A30), location: 1)],
                               startPoint: .top, endPoint: .bottom),
        orangeRim: Color(hex: 0xFFDCB4, opacity: 0.6),
        ground: ModernStyle.ground, glassTop: Color(hex: 0x171C24), glassBottom: Color(hex: 0x0E1116),
        hairline: LinearGradient(colors: [ModernStyle.ink.opacity(0.24), ModernStyle.ink.opacity(0.16)], startPoint: .top, endPoint: .bottom),
        title: { ModernStyle.font(.serif(ModernStyle.weight($1)), size: $0) },
        label: { .system(size: $0, weight: $1) })
}

extension ModernStyle {
    static func weight(_ weight: Font.Weight) -> UIFont.Weight {
        switch weight {
        case .ultraLight, .thin, .light, .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .heavy, .black: .heavy
        default: .bold
        }
    }

    static func accentFill(_ accent: UInt32) -> LinearGradient {
        LinearGradient(stops: [.init(color: Color(hex: numberInk), location: 0.22), .init(color: Color(hex: accent), location: 0.85)], startPoint: .top, endPoint: .bottom)
    }

    /// The main button's fire as one small picture, stretched to each button: painted live, a gradient like this is worked out again
    /// every time a button dims (LESSONS, the board's button). Painted with Core Graphics: asked for while a view is drawn, an
    /// `ImageRenderer` could hand back a black picture, and the opening hand's Keep was black for the whole game.
    static let fire: UIImage? = {
        let size = CGSize(width: 240, height: 64), format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 2
        format.opaque = true
        format.preferredRange = .standard
        let colors = [0xFF8A3C, 0xF0501A, 0xC4300C, 0xA72508].map { UIColor(Color(hex: UInt32($0))).cgColor }
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, 0.38, 0.78, 1]) else { return nil }
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            context.cgContext.scaleBy(x: size.width, y: size.height)
            let under = CGPoint(x: 0.5, y: 1.18)
            context.cgContext.drawRadialGradient(gradient, startCenter: under, startRadius: 0, endCenter: under, endRadius: 1.25, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }()
}
