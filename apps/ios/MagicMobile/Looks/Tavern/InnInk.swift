import SwiftUI
import UIKit

/// Words and numbers on a card, drawn once into a small picture with their dark edge and kept: 45 permanents with live outlined
/// text would cost the phone several passes each, pictures cost none.
struct InnInk: View {
    let lines: [String]
    var color: UInt32 = InnStyle.numberInk
    var face: InnStyle.Face = .title
    let size: CGFloat
    /// Numbers carry a full dark outline; names lie on their own shade and need a hint of one.
    var outline: CGFloat = 1.4
    @Environment(\.displayScale) private var scale

    init(_ text: String, color: UInt32 = InnStyle.numberInk, face: InnStyle.Face = .title, size: CGFloat, outline: CGFloat = 1.4) {
        self.init(lines: [text], color: color, face: face, size: size, outline: outline)
    }
    init(lines: [String], color: UInt32 = InnStyle.numberInk, face: InnStyle.Face = .title, size: CGFloat, outline: CGFloat = 1.4) {
        self.lines = lines
        self.color = color
        self.face = face
        self.size = (size * 2).rounded() / 2
        self.outline = outline
    }

    /// Its layout box is the letters alone, from the top of a capital to the last baseline; edge and tails hang over.
    var body: some View {
        Image(uiImage: InnPictures.kept("ink|\(lines.joined(separator: "\n"))|\(color)|\(face)|\(size)|\(outline)|\(scale)") { draw() })
            .padding(-Self.edge)
            .accessibilityHidden(true)
    }

    private static let edge: CGFloat = 8
    static func lineHeight(_ size: CGFloat) -> CGFloat { size + 1 }

    private func draw() -> UIImage {
        let font = InnStyle.uiFont(face, size), edge = Self.edge
        func text(_ line: String, _ color: UIColor) -> NSAttributedString { NSAttributedString(string: line, attributes: [.font: font, .foregroundColor: color]) }
        let widths = lines.map { ceil(text($0, .white).size().width) }, widest = widths.max() ?? 0
        let box = CGSize(width: widest + 2 * edge, height: ceil(font.capHeight + CGFloat(lines.count - 1) * Self.lineHeight(size)) + 2 * edge)
        return InnPictures.draw(box, scale: scale) { _ in
            let dark = UIColor(Color(hex: InnStyle.outlineInk)), light = UIColor(Color(hex: color)), diagonal = outline * 0.75
            let places = lines.indices.map { index in
                // Drawing starts at the top of the line; the capitals start lower.
                CGPoint(x: edge + (widest - widths[index]) / 2, y: edge - (font.ascender - font.capHeight) + CGFloat(index) * Self.lineHeight(size))
            }
            for (line, place) in zip(lines, places) {
                for (x, y) in [(-outline, 0), (outline, 0), (0, -outline), (0, outline * 1.6), (-diagonal, -diagonal), (diagonal, -diagonal),
                               (-diagonal, diagonal), (diagonal, diagonal)] {
                    text(line, dark).draw(at: CGPoint(x: place.x + x, y: place.y + y))
                }
            }
            for (line, place) in zip(lines, places) { text(line, light).draw(at: place) }
        }
    }

    // MARK: Measuring

    private static let units: NSCache<NSString, NSNumber> = {
        let cache = NSCache<NSString, NSNumber>()
        cache.countLimit = 600
        return cache
    }()

    /// A text's width at one point of size.
    static func unit(_ text: String, _ face: InnStyle.Face) -> CGFloat {
        let key = "\(face)|\(text)" as NSString
        if let known = units.object(forKey: key) { return CGFloat(known.doubleValue) }
        let width = (text as NSString).size(withAttributes: [.font: InnStyle.uiFont(face, 100)]).width / 100
        units.setObject(NSNumber(value: Double(width)), forKey: key)
        return width
    }

    /// The largest size up to `size` at which the text is no wider than `room`.
    static func fitting(_ text: String, face: InnStyle.Face = .title, size: CGFloat, room: CGFloat) -> CGFloat {
        min(size, max(7, room / max(unit(text, face), 0.01)))
    }

    /// A card's name for `room`: whole on one line, whole on two where the frame has the height, else shortened by whole words.
    static func name(_ name: String, legendary: Bool, room: CGFloat, size: CGFloat, twoLines: Bool) -> (lines: [String], size: CGFloat) {
        let least = min(size, 11.5), forms = ModernName.forms(name, legendary: legendary)
        for form in forms {
            for size in [size, least] {
                if unit(form, .label) * size <= room { return ([form], size) }
                if twoLines, let pair = halves(form), pair.allSatisfy({ unit($0, .label) * size <= room }) { return (pair, size) }
            }
        }
        // One long word: smaller, never cut.
        let shortest = forms.min { unit($0, .label) < unit($1, .label) } ?? name
        return ([shortest], fitting(shortest, face: .label, size: least, room: room))
    }

    /// Two lines as equally long as the words allow.
    private static func halves(_ text: String) -> [String]? {
        let words = text.split(separator: " ")
        guard words.count > 1 else { return nil }
        return (1..<words.count).map { [words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")] }
            .min { abs($0[0].count - $0[1].count) < abs($1[0].count - $1[1].count) }
    }
}

/// Small pictures the look draws once and keeps.
enum InnPictures {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 500
        return cache
    }()

    static func kept(_ key: String, make: () -> UIImage) -> UIImage {
        if let image = cache.object(forKey: key as NSString) { return image }
        let image = make()
        cache.setObject(image, forKey: key as NSString)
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

/// Light, shade or a bright rim that follows a permanent's own outline, the ornament on top included. Baked once for each size.
struct InnLight: View {
    enum Outline: Hashable { case slim, slimCrown, full, fullCrown, land(corner: CGFloat) }
    enum Kind: Hashable { case glow(blur: CGFloat), rim(CGFloat) }

    let outline: Outline
    let size: CGSize
    let kind: Kind
    let color: Color
    /// For a rectangle of any size: one picture for all, its middle stretched to the frame it is given.
    var stretch = false

    /// A glow starts a little outside the outline, or half of it would hide under the card.
    private static let spread: CGFloat = 1.5
    private var reach: CGFloat { switch kind { case .glow(let blur): ceil(blur * 1.2) + Self.spread; case .rim(let line): ceil(line) + 1 } }

    @ViewBuilder var body: some View {
        if stretch { stretched } else { exact }
    }

    private var stretched: some View {
        let edge: CGFloat = if case .land(let corner) = outline { reach + corner + 2 } else { reach + 4 }, side = 2 * edge + 2 - 2 * reach
        return Image(uiImage: InnPictures.kept("light|\(outline)|any|\(kind)") {
            bake(CGSize(width: side, height: side))
        })
        .renderingMode(.template).resizable(capInsets: EdgeInsets(top: edge, leading: edge, bottom: edge, trailing: edge), resizingMode: .stretch)
        .foregroundStyle(color)
        .padding(-reach)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var exact: some View {
        let w = (size.width * 2).rounded() / 2, h = (size.height * 2).rounded() / 2
        return Image(uiImage: InnPictures.kept("light|\(outline)|\(w)x\(h)|\(kind)") { bake(CGSize(width: w, height: h)) })
            .renderingMode(.template).resizable()
            .foregroundStyle(color)
            .frame(width: size.width + 2 * reach, height: size.height + 2 * reach)
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func bake(_ card: CGSize) -> UIImage {
        let reach = reach, box = CGSize(width: card.width + 2 * reach, height: card.height + 2 * reach)
        // A shadow's offset and blur count in pixels, so a glow is drawn one to one: it is soft enough for that. A rim must be sharp.
        let scale: CGFloat = if case .rim = kind { 3 } else { 1 }
        return InnPictures.draw(box, scale: scale) { cg in
            let path = Self.path(outline, CGRect(x: reach, y: reach, width: card.width, height: card.height))
            path.lineJoinStyle = .round
            switch kind {
            case .glow(let blur):
                // Only the shadow lands in the picture; the shape that throws it stands outside.
                let away: CGFloat = 1000
                cg.setShadow(offset: CGSize(width: away, height: 0), blur: blur, color: UIColor.black.cgColor)
                UIColor.black.set()
                path.apply(CGAffineTransform(translationX: -away, y: 0))
                path.lineWidth = 2 * Self.spread
                path.fill()
                path.stroke()
            case .rim(let line):
                // Filled: the card covers its middle, and no felt shows between rim and frame.
                UIColor.black.set()
                path.lineWidth = 2 * line
                path.stroke()
                path.fill()
            }
        }
    }

    /// The frame's body and, on top of it, its ornament (KIT.md section 5).
    private static func path(_ outline: Outline, _ rect: CGRect) -> UIBezierPath {
        let w = rect.width, h = rect.height
        let top: CGFloat, foot: CGFloat, head: CGFloat
        switch outline {
        case .land(let corner): return UIBezierPath(roundedRect: rect, cornerRadius: corner)
        case .slim: (top, foot, head) = (0.05, 0.09, 0.02)
        case .full: (top, foot, head) = (0.068, 0.1, 0.02)
        case .slimCrown, .fullCrown: (top, foot, head) = (0.066, 0.12, 0.1)
        }
        let body = CGRect(x: rect.minX + w * 0.01, y: rect.minY + h * top, width: w * 0.98, height: h * (0.995 - top))
        let outline = UIBezierPath(roundedRect: body, cornerRadius: w * 0.027), ornament = UIBezierPath(), low = body.minY + 2
        ornament.move(to: CGPoint(x: rect.midX - w * foot, y: low))
        ornament.addLine(to: CGPoint(x: rect.midX - w * head, y: rect.minY + 1))
        ornament.addLine(to: CGPoint(x: rect.midX + w * head, y: rect.minY + 1))
        ornament.addLine(to: CGPoint(x: rect.midX + w * foot, y: low))
        ornament.close()
        // Both run the same way round, so they fill as one shape.
        outline.append(ornament)
        return outline
    }
}
