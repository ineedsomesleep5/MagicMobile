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

    /// Each letter on its own, upright, from the start of the line on its base line.
    static func letters(_ text: String, size: CGFloat) -> [(path: CGPath, x: CGFloat, width: CGFloat)] {
        glyphs(text, EmberStyle.uiFont(.title, size)).shapes.map { shape in
            var place = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: shape.x, ty: 0)
            return (shape.path.copy(using: &place) ?? shape.path, shape.x, shape.width)
        }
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
    enum Fill: Hashable {
        case number, plain(UInt32)
        /// Light metal: `top` sinking into `foot` with a fine pattern of dots, a hard shadow of `back` behind its dark rim.
        case metal(top: UInt32, foot: UInt32, back: UInt32)
        static let cool = Fill.metal(top: 0xFFFFFF, foot: 0x9BE8FF, back: 0x0B8FB0), gold = Fill.metal(top: 0xFFFBE0, foot: 0xFFB21A, back: EmberStyle.magenta)
        static let medal = Fill.metal(top: 0xFFFBE0, foot: 0xFFB21A, back: 0x8E2A06), rose = Fill.metal(top: 0xFFFFFF, foot: 0xFFA9CF, back: 0xA00D4E)
        static let cold = Fill.metal(top: 0xF2F6FF, foot: 0x8A9ACC, back: 0x2A3468)
    }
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
        let text = EmberStyle.loud(self.text, face)
        let size = (min(self.size, max(7, room / max(EmberLetters.width(text, face), 0.01))) * 2).rounded() / 2
        Image(uiImage: EmberPictures.kept("ink|\(text)|\(size)|\(face)|\(fill)|\(edge)|\(scale)") { draw(text, size) })
            .padding(-hang(size)).accessibilityHidden(true)
    }
    /// Room for tails and the edge.
    private func hang(_ size: CGFloat) -> CGFloat { max(8, ceil(size * (0.25 + 1.6 * edge))) }

    private func draw(_ text: String, _ size: CGFloat) -> UIImage {
        let font = EmberStyle.uiFont(face, size), width = ceil(EmberLetters.width(text, face) * size), high = ceil(font.capHeight), hang = hang(size)
        return EmberPictures.draw(CGSize(width: width + 2 * hang, height: high + 2 * hang), scale: scale) { cg in
            let path = EmberLetters.line(text, size: size, face: face, middle: CGPoint(x: hang + width / 2, y: hang + high))
            if case .metal(_, _, let back) = fill {
                cg.saveGState(); cg.translateBy(x: size * 0.05, y: size * 0.07); cg.ember(stroke: path, back, 2 * edge * size); cg.restoreGState()
            }
            if edge > 0 { cg.ember(stroke: path, EmberStyle.ink, 2 * edge * size) }
            switch fill {
            case .number: cg.ember(fill: path, [0xFFFFFF, 0xFFFFFF, 0xD6ECFF], [0, 0.55, 1], from: CGPoint(x: 0, y: hang), to: CGPoint(x: 0, y: hang + high))
            case .metal(let top, let foot, _):
                cg.ember(fill: path, [top, top, foot], [0, 0.55, 1], from: CGPoint(x: 0, y: hang), to: CGPoint(x: 0, y: hang + high))
                cg.saveGState(); cg.addPath(path); cg.clip(); cg.setFillColor(EmberStyle.cg(0x3A2A66, 0.35))
                let step = max(3.2, size * 0.075), dot = step * 0.4
                for (row, y) in stride(from: 0, to: high + 2 * hang, by: step * 0.87).enumerated() {
                    for x in stride(from: row % 2 == 0 ? 0 : step / 2, to: width + 2 * hang, by: step) { cg.fillEllipse(in: CGRect(x: x, y: y, width: dot, height: dot)) }
                }
                cg.restoreGState()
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
            Fit(width: EmberLetters.width(EmberStyle.loud(text, face), face) * size, height: EmberStyle.uiFont(face, size).capHeight) {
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

/// A page's loud words: leaning, on one line down to three fifths of their size, then on two. `stacked` takes two lines as soon as one
/// doesn't hold them at full size. With a `fall` its letters land one by one when it appears.
struct EmberHeadline: View {
    let text: String
    let size: CGFloat
    var fill = EmberInk.Fill.cool
    let room: CGFloat
    var lean: Double = -3
    var align = HorizontalAlignment.leading
    var stacked = false
    var fall: EmberFall? = nil

    private var side: Alignment { align == .leading ? .leading : align == .center ? .center : .trailing }

    var body: some View {
        let (lines, size) = Self.lines(EmberStyle.loud(text), size: size, room: room, stacked: stacked)
        Group {
            if let fall { EmberMoment(length: fall.length(lines.reduce(0) { $0 + $1.count })) { set(lines, size, fall, $0) }.id(text) } else { set(lines, size, nil, 0) }
        }
        .frame(maxWidth: room, alignment: side).fixedSize(horizontal: false, vertical: true)
        .rotationEffect(.degrees(lean), anchor: align == .leading ? .bottomLeading : align == .center ? .center : .bottomTrailing)
        .accessibilityElement(children: .ignore).accessibilityLabel(text).accessibilityAddTraits(.isStaticText)
    }

    private func set(_ lines: [String], _ size: CGFloat, _ fall: EmberFall?, _ time: Double) -> some View {
        let before = lines.indices.map { lines[..<$0].reduce(0) { $0 + $1.count } }, moving = fall.map { time < $0.length(lines.reduce(0) { $0 + $1.count }) } ?? false
        return VStack(alignment: align, spacing: size * 0.2) {
            ForEach(lines.indices, id: \.self) { index in
                if moving, let fall, EmberLetters.draws(lines[index]) { EmberFallingLine(text: lines[index], size: size, fill: fill, fall: fall, before: before[index], time: time) }
                else { EmberLine(text: lines[index], size: size, fill: fill, align: side) }
            }
        }
    }

    /// The lines and the size they share, which ends at `least`: what is longer still loses its last words.
    static func lines(_ text: String, size: CGFloat, room: CGFloat, stacked: Bool = false, least: CGFloat = 14) -> ([String], CGFloat) {
        let words = text.split(separator: " ").map(String.init), fit = room / max(EmberLetters.width(text), 0.01)
        guard words.count > 1, fit < (stacked ? 1 : 0.6) * size else { return ([cut(text, room / least)], max(least, min(size, fit))) }
        func wide(_ pair: [String]) -> CGFloat { pair.map { EmberLetters.width($0) }.max() ?? 1 }
        let best = (1..<words.count).map { [words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")] }.min { wide($0) < wide($1) } ?? [text]
        return (best.map { cut($0, room / least) }, max(least, min(size, room / max(wide(best), 0.01))))
    }
    private static func cut(_ line: String, _ most: CGFloat) -> String {
        guard EmberLetters.width(line) > most else { return line }
        var line = line
        while line.count > 2, EmberLetters.width(line + "…") > most { line.removeLast() }
        return line.trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// A name on a picture: one line, else two, never under 14 points.
struct EmberLabel: View {
    let text: String
    let size: CGFloat
    let room: CGFloat
    var fill = EmberInk.Fill.plain(EmberStyle.paper)

    var body: some View {
        let (lines, size) = EmberHeadline.lines(EmberStyle.loud(text), size: size, room: room)
        VStack(alignment: .leading, spacing: size * 0.24) { ForEach(lines.indices, id: \.self) { EmberLine(text: lines[$0], size: size, fill: fill) } }
            .accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}

/// Soft light or shade round a plate, baked once for each size and stretched to none. A glow starts a little outside the plate.
struct EmberGlow: View {
    enum Outline: Hashable { case tile, commander, land, plate(slant: CGFloat), card(corner: CGFloat), arch }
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
        case .plate(let slant): return EmberPlateShape(slant: slant).path(in: rect).cgPath
        case .card(let corner): return CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)
        case .arch: return EmberArch().path(in: rect).cgPath
        }
    }
}
