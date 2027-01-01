import SwiftUI
import UIKit

/// Words and numbers on card art, drawn once into a small picture with their dark edge and kept. A board holds up to 45 permanents:
/// live text with an outline and a shadow would cost each of them several passes, a picture costs none.
struct ModernInk: View {
    struct Run: Hashable {
        var text: String
        var color: UInt32 = ModernStyle.numberInk
    }

    let runs: [Run]
    let face: ModernStyle.Face
    let size: CGFloat
    /// Numbers carry a full dark outline; names lie on their own shade and need a hint of one.
    var outline: CGFloat = 1
    @Environment(\.displayScale) private var scale

    init(_ runs: [Run], face: ModernStyle.Face = .serif(.heavy), size: CGFloat, outline: CGFloat = 1) {
        self.runs = runs
        self.face = face
        self.size = (size * 2).rounded() / 2
        self.outline = outline
    }

    /// Its layout box is the letters alone, from the top of a capital to the baseline; the edge hangs over.
    var body: some View {
        Image(uiImage: Self.image(runs, face: face, size: size, outline: outline, scale: scale))
            .padding(-Self.edge)
            .accessibilityHidden(true)
    }

    /// Room around the letters for the outline and for tails (y, g, the slash).
    private static let edge: CGFloat = 8
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 400
        return cache
    }()

    static func width(_ text: String, face: ModernStyle.Face, size: CGFloat) -> CGFloat {
        ceil(string([Run(text: text)], face: face, size: size).size().width)
    }

    /// The largest size up to `size` at which the text is no wider than `room`.
    static func fitting(_ text: String, face: ModernStyle.Face = .serif(.heavy), size: CGFloat, room: CGFloat) -> CGFloat {
        let width = width(text, face: face, size: size)
        return width <= room ? size : max(8, (size * room / width * 2).rounded(.down) / 2)
    }

    private static func string(_ runs: [Run], face: ModernStyle.Face, size: CGFloat, color: UIColor? = nil) -> NSAttributedString {
        let result = NSMutableAttributedString(), font = ModernStyle.uiFont(face, size: size)
        for run in runs {
            result.append(NSAttributedString(string: run.text, attributes: [
                .font: font, .kern: face == .name ? 0 : -0.03 * size, .foregroundColor: color ?? UIColor(Color(hex: run.color)),
            ]))
        }
        return result
    }

    private static func image(_ runs: [Run], face: ModernStyle.Face, size: CGFloat, outline: CGFloat, scale: CGFloat) -> UIImage {
        let key = "\(runs.map { "\($0.text)\u{1F}\($0.color)" }.joined(separator: "\u{1E}"))|\(face)|\(size)|\(outline)|\(scale)" as NSString
        if let kept = cache.object(forKey: key) { return kept }
        let font = ModernStyle.uiFont(face, size: size), text = string(runs, face: face, size: size)
        let box = CGSize(width: ceil(text.size().width) + 2 * edge, height: ceil(font.capHeight) + 2 * edge)
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = scale
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: box, format: format).image { _ in
            // String drawing starts at the top of the line; the capitals start lower.
            let origin = CGPoint(x: edge, y: edge - (font.ascender - font.capHeight))
            let dark = string(runs, face: face, size: size, color: UIColor(red: 0.027, green: 0.031, blue: 0.043, alpha: 1))
            let diagonal = outline * 0.75
            if outline > 0 { for (x, y) in [(-outline, 0), (outline, 0), (0, -outline), (0, outline * 2), (-diagonal, -diagonal), (diagonal, -diagonal),
                           (-diagonal, diagonal), (diagonal, diagonal), (0, outline)] {
                dark.draw(at: CGPoint(x: origin.x + x, y: origin.y + y))
            } }
            text.draw(at: origin)
        }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// Soft light or shade around a rounded rectangle, as a small stretched picture instead of a live blur. Empty in the middle, where
/// the card stands.
struct ModernHalo: View {
    let corner: CGFloat
    let blur: CGFloat
    var spread: CGFloat = 0
    let color: Color

    var body: some View {
        let reach = Self.reach(blur: blur, spread: spread), cap = reach + corner + blur
        Image(uiImage: Self.image(corner: corner, blur: blur, spread: spread))
            .resizable(capInsets: EdgeInsets(top: cap, leading: cap, bottom: cap, trailing: cap), resizingMode: .stretch)
            .renderingMode(.template)
            .foregroundStyle(color)
            .padding(-reach)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private static func reach(blur: CGFloat, spread: CGFloat) -> CGFloat { ceil(blur * 1.2) + spread }
    private static let cache = NSCache<NSString, UIImage>()

    private static func image(corner: CGFloat, blur: CGFloat, spread: CGFloat) -> UIImage {
        let key = "\(corner)|\(blur)|\(spread)" as NSString
        if let kept = cache.object(forKey: key) { return kept }
        let reach = reach(blur: blur, spread: spread), side = 2 * (reach + corner + blur) + 2
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let card = CGRect(x: reach, y: reach, width: side - 2 * reach, height: side - 2 * reach), away: CGFloat = 1000
            let cg = context.cgContext
            // Only the shadow lands in the picture; the shape that throws it stands outside.
            cg.setShadow(offset: CGSize(width: away, height: 0), blur: blur, color: UIColor.black.cgColor)
            UIColor.black.setFill()
            UIBezierPath(roundedRect: card.insetBy(dx: -spread, dy: -spread).offsetBy(dx: -away, dy: 0), cornerRadius: corner + spread).fill()
            cg.setShadow(offset: .zero, blur: 0, color: nil)
            cg.setBlendMode(.clear)
            // Well inside the edge: a shadow that falls a little lower must not leave a gap under it.
            UIBezierPath(roundedRect: card.insetBy(dx: 7, dy: 7), cornerRadius: 2).fill()
        }
        cache.setObject(image, forKey: key)
        return image
    }
}
