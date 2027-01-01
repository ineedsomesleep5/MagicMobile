import SwiftUI
import UIKit

/// Words and numbers on card art, drawn once into a small picture with their dark edge and kept: a board holds up to 45 permanents.
struct GateInk: View {
    struct Run: Hashable {
        var text: String
        var color: UInt32 = 0xFFFFFF
    }

    let runs: [Run]
    let face: GateStyle.Face
    let size: CGFloat
    /// Numbers carry a full dark outline, names a shadow alone.
    let outline: CGFloat
    @Environment(\.displayScale) private var scale

    init(_ runs: [Run], face: GateStyle.Face = .number, size: CGFloat, outline: CGFloat = 1.2) {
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

    private static let edge: CGFloat = 8
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 400
        return cache
    }()

    static func width(_ text: String, face: GateStyle.Face = .number, size: CGFloat) -> CGFloat {
        ceil(string([Run(text: text)], face: face, size: size).size().width)
    }

    /// The largest size up to `size` at which the text is no wider than `room`.
    static func fitting(_ text: String, face: GateStyle.Face = .number, size: CGFloat, room: CGFloat) -> CGFloat {
        let width = width(text, face: face, size: size)
        return width <= room ? size : max(8, (size * room / width * 2).rounded(.down) / 2)
    }

    private static func string(_ runs: [Run], face: GateStyle.Face, size: CGFloat, color: UIColor? = nil) -> NSAttributedString {
        let result = NSMutableAttributedString(), font = GateStyle.uiFont(face, size: size)
        for run in runs {
            result.append(NSAttributedString(string: run.text, attributes: [
                .font: font, .kern: face == .number ? -0.015 * size : 0, .foregroundColor: color ?? UIColor(Color(hex: run.color)),
            ]))
        }
        return result
    }

    private static func image(_ runs: [Run], face: GateStyle.Face, size: CGFloat, outline: CGFloat, scale: CGFloat) -> UIImage {
        let key = "\(runs.map { "\($0.text)\u{1F}\($0.color)" }.joined(separator: "\u{1E}"))|\(face)|\(size)|\(outline)|\(scale)" as NSString
        if let kept = cache.object(forKey: key) { return kept }
        let font = GateStyle.uiFont(face, size: size), text = string(runs, face: face, size: size)
        let box = CGSize(width: ceil(text.size().width) + 2 * edge, height: ceil(font.capHeight) + 2 * edge)
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = scale
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: box, format: format).image { context in
            // String drawing starts at the top of the line; the capitals start lower.
            let origin = CGPoint(x: edge, y: edge - (font.ascender - font.capHeight)), night = UIColor(Color(hex: GateStyle.outline))
            if outline > 0 {
                let dark = string(runs, face: face, size: size, color: night), diagonal = outline * 0.75
                for (x, y) in [(-outline, 0), (outline, 0), (0, -outline), (0, outline), (-diagonal, -diagonal), (diagonal, -diagonal), (-diagonal, diagonal),
                               (diagonal, diagonal), (0, outline * 1.8)] {
                    dark.draw(at: CGPoint(x: origin.x + x, y: origin.y + y))
                }
            } else {
                context.cgContext.setShadow(offset: CGSize(width: 0, height: 1), blur: 2, color: night.cgColor)
            }
            text.draw(at: origin)
        }
        cache.setObject(image, forKey: key)
        return image
    }
}
