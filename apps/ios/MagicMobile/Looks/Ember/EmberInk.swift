import CoreText
import SwiftUI
import UIKit

/// Letters as outlines: a name along its ribbon, a number with its dark edge.
enum EmberLetters {
    /// The outlines of a line of text with their places, from its start on the base line; a letter the face hasn't comes from another.
    private static func glyphs(_ text: String, _ font: UIFont) -> (shapes: [(path: CGPath, x: CGFloat, width: CGFloat)], width: CGFloat) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        var shapes: [(CGPath, CGFloat, CGFloat)] = []
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run), all = CFRange(location: 0, length: 0)
            var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count), steps = [CGSize](repeating: .zero, count: count)
            CTRunGetGlyphs(run, all, &glyphs); CTRunGetPositions(run, all, &places); CTRunGetAdvances(run, all, &steps)
            let face = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName]
            let own = face.map { $0 as! CTFont } ?? font as CTFont
            for index in 0..<count { if let path = CTFontCreatePathForGlyph(own, glyphs[index], nil) { shapes.append((path, places[index].x, steps[index].width)) } }
        }
        return (shapes, CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)))
    }

    static func width(_ text: String, _ face: EmberStyle.Face = .title) -> CGFloat {
        let key = "\(face)|\(text)" as NSString
        if let known = widths.object(forKey: key) { return CGFloat(known.doubleValue) }
        let width = glyphs(text, EmberStyle.uiFont(face, 100)).width / 100
        widths.setObject(NSNumber(value: Double(width)), forKey: key)
        return width
    }
    /// Whether every letter has an outline to draw.
    static func draws(_ text: String) -> Bool { !text.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F || $0.value > 0x1F000 } }
    private static let widths: NSCache<NSString, NSNumber> = { let cache = NSCache<NSString, NSNumber>(); cache.countLimit = 800; return cache }()

    /// `middle` is the middle of the base line, `narrow` how much the letters are drawn in.
    static func line(_ text: String, size: CGFloat, face: EmberStyle.Face = .title, middle: CGPoint, narrow: CGFloat = 1) -> CGPath {
        let set = glyphs(text, EmberStyle.uiFont(face, size)), path = CGMutablePath()
        for shape in set.shapes { path.addPath(shape.path, transform: CGAffineTransform(a: narrow, b: 0, c: 0, d: -1, tx: middle.x + (shape.x - set.width / 2) * narrow, ty: middle.y)) }
        return path
    }

    /// Along the ribbon: a flat arch from `left` to `right` whose middle is `rise` higher than its ends.
    static func arch(_ text: String, size: CGFloat, left: CGPoint, right: CGPoint, rise: CGFloat, narrow: CGFloat) -> CGPath {
        let set = glyphs(text, EmberStyle.uiFont(.title, size)), path = CGMutablePath(), middle = (left.x + right.x) / 2, half = (right.x - left.x) / 2
        for shape in set.shapes {
            let x = middle + (shape.x + shape.width / 2 - set.width / 2) * narrow, share = (x - middle) / half
            let y = left.y - rise * (1 - share * share), lean = atan(2 * rise * share / half)
            let place = CGAffineTransform(translationX: x, y: y).rotated(by: lean).scaledBy(x: narrow, y: -1).translatedBy(x: -shape.width / 2, y: 0)
            path.addPath(shape.path, transform: place)
        }
        return path
    }
}

/// Words and numbers drawn once into a small picture with their dark edge. Its layout box is the letters alone, from the top of a capital
/// to the base line; edge and tails hang over.
struct EmberInk: View {
    enum Fill: Hashable { case number, gold, cold, plain(UInt32) }
    let text: String
    let size: CGFloat
    var face: EmberStyle.Face = .title
    var fill = Fill.number
    /// The dark edge, as a share of the size.
    var edge: CGFloat = 0.1
    /// The widest it may get.
    var room: CGFloat = .infinity
    @Environment(\.displayScale) private var scale

    var body: some View {
        let size = (min(self.size, max(7, room / max(EmberLetters.width(text, face), 0.01))) * 2).rounded() / 2
        Image(uiImage: EmberPictures.kept("ink|\(text)|\(size)|\(face)|\(fill)|\(edge)|\(scale)") { draw(size) })
            .padding(-hang(size)).accessibilityHidden(true)
    }
    /// Room for tails and the edge.
    private func hang(_ size: CGFloat) -> CGFloat { max(8, ceil(size * (0.25 + 1.6 * edge))) }

    private func draw(_ size: CGFloat) -> UIImage {
        let font = EmberStyle.uiFont(face, size), width = ceil(EmberLetters.width(text, face) * size), high = ceil(font.capHeight), hang = hang(size)
        return EmberPictures.draw(CGSize(width: width + 2 * hang, height: high + 2 * hang), scale: scale) { cg in
            let path = EmberLetters.line(text, size: size, face: face, middle: CGPoint(x: hang + width / 2, y: hang + high))
            if edge > 0 {
                cg.ember(stroke: path, EmberStyle.ink, 2 * edge * size)
                cg.translateBy(x: 0, y: edge * size * 0.6); cg.ember(stroke: path, EmberStyle.ink, 2 * edge * size); cg.translateBy(x: 0, y: -edge * size * 0.6)
            }
            switch fill {
            case .number: cg.ember(fill: path, [0xFFFFFF, 0xFFF4DC, 0xFFD48A], [0, 0.6, 1], from: CGPoint(x: 0, y: hang), to: CGPoint(x: 0, y: hang + high))
            // Two metals meeting in the middle, as the big words of the design.
            case .gold: cg.ember(fill: path, [0xFFFBE6, 0xFFD873, 0xF0A02C, 0xB4560F], [0, 0.52, 0.54, 1], from: CGPoint(x: 0, y: hang), to: CGPoint(x: 0, y: hang + high))
            case .cold: cg.ember(fill: path, [0xF2F6FF, 0xB9C4DA, 0x8A96B2, 0x4B5670], [0, 0.52, 0.54, 1], from: CGPoint(x: 0, y: hang), to: CGPoint(x: 0, y: hang + high))
            case .plain(let color): cg.ember(fill: path, color)
            }
        }
    }
}

/// A line of letters that fits the room it gets: `EmberInk` in a layout, one capital high. Names in letters no face has (an emoji) are
/// set by the system.
struct EmberLine: View {
    let text: String
    let size: CGFloat
    var face: EmberStyle.Face = .title
    var fill = EmberInk.Fill.plain(EmberStyle.paper)
    var edge: CGFloat = 0.1
    var align = Alignment.leading

    var body: some View {
        if EmberLetters.draws(text) {
            Fit(width: EmberLetters.width(text, face) * size, height: EmberStyle.uiFont(face, size).capHeight) {
                GeometryReader { proxy in
                    EmberInk(text: text, size: size, face: face, fill: fill, edge: edge, room: proxy.size.width + 0.5).frame(width: proxy.size.width, height: proxy.size.height, alignment: align)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(Text(text)).accessibilityAddTraits(.isStaticText)
        } else {
            Text(text).font(EmberStyle.font(face, size)).foregroundStyle(EmberStyle.text).shadow(color: .black, radius: 1.5, y: 1).lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    private struct Fit: Layout {
        let width: CGFloat, height: CGFloat
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            CGSize(width: min(width.rounded(.up), max(0, proposal.width ?? .infinity)), height: height.rounded(.up))
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// Soft light or shade round a plate, baked once for each size and stretched to none. A glow starts a little outside the plate.
struct EmberGlow: View {
    enum Outline: Hashable { case tile, commander, land, plate(cut: CGFloat), card(corner: CGFloat), arch }
    enum Kind: Hashable { case glow(blur: CGFloat, spread: CGFloat), rim(CGFloat) }
    let outline: Outline
    let size: CGSize
    let kind: Kind
    let color: Color

    private var reach: CGFloat { switch kind { case .glow(let blur, let spread): ceil(blur * 1.25 + spread); case .rim(let line): ceil(line) + 1 } }

    var body: some View {
        let w = (size.width * 2).rounded() / 2, h = (size.height * 2).rounded() / 2
        Image(uiImage: EmberPictures.kept("light|\(outline)|\(w)x\(h)|\(kind)") { bake(CGSize(width: w, height: h)) })
            .renderingMode(.template).resizable().foregroundStyle(color)
            .frame(width: size.width + 2 * reach, height: size.height + 2 * reach).frame(width: size.width, height: size.height)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func bake(_ box: CGSize) -> UIImage {
        let scale: CGFloat = if case .rim = kind { 3 } else { 1 }
        return EmberPictures.draw(CGSize(width: box.width + 2 * reach, height: box.height + 2 * reach), scale: scale) { cg in
            let path = Self.path(outline, CGRect(x: reach, y: reach, width: box.width, height: box.height))
            cg.setLineJoin(.round); cg.setFillColor(UIColor.black.cgColor); cg.setStrokeColor(UIColor.black.cgColor)
            switch kind {
            case .glow(let blur, let spread):
                // Only the shadow lands in the picture; the shape that throws it stands outside.
                let away: CGFloat = 2000
                cg.setShadow(offset: CGSize(width: away, height: 0), blur: blur, color: UIColor.black.cgColor)
                cg.translateBy(x: -away, y: 0)
                cg.setLineWidth(2 * spread); cg.addPath(path); cg.drawPath(using: .fillStroke)
            case .rim(let line):
                cg.setLineWidth(2 * line); cg.addPath(path); cg.drawPath(using: .fillStroke)
            }
        }
    }

    private static func path(_ outline: Outline, _ rect: CGRect) -> CGPath {
        switch outline {
        case .tile, .commander:
            var place = EmberTile.Measure(size: rect.size).place(in: rect)
            return EmberTile.plate(commander: outline == .commander).copy(using: &place) ?? CGPath(rect: rect, transform: nil)
        case .land: return CGPath(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerWidth: rect.width * 0.14, cornerHeight: rect.width * 0.14, transform: nil)
        case .plate(let cut): return EmberPlateShape(cut: cut).path(in: rect).cgPath
        case .card(let corner): return CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)
        case .arch: return EmberArch().path(in: rect).cgPath
        }
    }
}
