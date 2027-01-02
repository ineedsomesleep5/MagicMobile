import SwiftUI
import UIKit

/// Arcana's mounts, tabs, coins, words and buttons, each painted once per size and kept. Foil, an arched window, an outline or a
/// shadow drawn live would cost each of 45 cards several passes every frame; a finished picture costs none.
enum ArcanaArt {
    /// Room around a picture for what hangs over its box: outlines, shadows, tails.
    static let edge: CGFloat = 8
    /// Around a button, for its shadow.
    static let buttonEdge: CGFloat = 20

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 400
        return cache
    }()

    static func made(_ key: String, _ size: CGSize, edge: CGFloat = 0, scale: CGFloat, _ draw: (CGContext) -> Void) -> UIImage {
        let key = "\(key)|\(size.width)x\(size.height)|\(scale)" as NSString
        if let kept = cache.object(forKey: key) { return kept }
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = scale
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: size.width + 2 * edge, height: size.height + 2 * edge), format: format).image { context in
            context.cgContext.translateBy(x: edge, y: edge)
            draw(context.cgContext)
        }
        cache.setObject(image, forKey: key)
        return image
    }

    // MARK: Brushes

    /// UIBezierPath's own round corners swell past a third of the height; these are true arcs.
    static func rounded(_ box: CGRect, _ radius: CGFloat) -> UIBezierPath {
        let radius = max(0, min(radius, box.width / 2, box.height / 2))
        return UIBezierPath(cgPath: CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil))
    }

    static func fill(_ path: UIBezierPath, _ colors: [UIColor], _ stops: [CGFloat], from: CGPoint, to: CGPoint, in cg: CGContext) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: stops) else { return }
        cg.saveGState()
        path.addClip()
        cg.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        cg.restoreGState()
    }

    /// Real foil, cropped to the shape.
    static func foil(_ path: UIBezierPath, in cg: CGContext) {
        cg.saveGState()
        path.addClip()
        UIColor.arcana(ArcanaStyle.foil).setFill()
        let box = path.bounds
        cg.fill(box)
        if let picture = UIImage(named: "arcana-foil") {
            let side = max(box.width, box.height, 60)
            picture.draw(in: CGRect(x: box.midX - side / 2, y: box.midY - side / 2, width: side, height: side))
        }
        cg.restoreGState()
    }

    /// Shadows count in pixels, not in the context's points.
    static func shadow(_ cg: CGContext, y: CGFloat, blur: CGFloat, _ color: UIColor, scale: CGFloat) {
        cg.setShadow(offset: CGSize(width: 0, height: y * scale), blur: blur * scale, color: color.cgColor)
    }

    /// The window: a shallow arch over straight sides.
    private static func window(_ box: CGRect, foot: CGFloat, arched: Bool) -> UIBezierPath {
        guard arched else { return rounded(box, foot) }
        let rise = (box.height + 5) * 0.085, bend: CGFloat = 0.5523
        let path = UIBezierPath()
        path.move(to: CGPoint(x: box.minX, y: box.minY + rise))
        path.addCurve(to: CGPoint(x: box.midX, y: box.minY), controlPoint1: CGPoint(x: box.minX, y: box.minY + rise * (1 - bend)),
                      controlPoint2: CGPoint(x: box.midX - box.width / 2 * bend, y: box.minY))
        path.addCurve(to: CGPoint(x: box.maxX, y: box.minY + rise), controlPoint1: CGPoint(x: box.midX + box.width / 2 * bend, y: box.minY),
                      controlPoint2: CGPoint(x: box.maxX, y: box.minY + rise * (1 - bend)))
        path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - foot))
        path.addArc(withCenter: CGPoint(x: box.maxX - foot, y: box.maxY - foot), radius: foot, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        path.addLine(to: CGPoint(x: box.minX + foot, y: box.maxY))
        path.addArc(withCenter: CGPoint(x: box.minX + foot, y: box.maxY - foot), radius: foot, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        path.close()
        return path
    }

    // MARK: The mount

    enum Mount: Hashable { case ivory, foil, land(LookTint) }

    /// The card without its art: the mount with its window cut out, and the ink-blue cap the name lies on. It lies over the art, so
    /// no card needs a mask.
    static func mount(_ mount: Mount, size: CGSize, tile: ArcanaStyle.Tile, scale: CGFloat) -> UIImage {
        made("mount|\(mount)", size, scale: scale) { cg in
            let box = CGRect(origin: .zero, size: size), outer = rounded(box, tile.corner)
            var arched = true, line: (width: CGFloat, color: UIColor) = (0.5, .arcana(ArcanaStyle.ink))
            switch mount {
            case .ivory:
                fill(outer, [.arcana(0xFFFDF6), .arcana(0xEFE4CF)], [0, 1], from: .zero, to: CGPoint(x: size.width * 0.6, y: size.height), in: cg)
            case .foil: foil(outer, in: cg)
            case .land(let tint):
                arched = false
                UIColor.arcana(ArcanaStyle.land(tint)).setFill()
                outer.fill()
                if tint == .black { line = (1.25, .arcana(0x1C1424)) }
            }
            // One card's edge on the next, in a pile and in a strip of lands.
            UIColor.arcana(ArcanaStyle.ink, 0.45).setStroke()
            let hair = rounded(box.insetBy(dx: 0.25, dy: 0.25), tile.corner)
            hair.lineWidth = 0.5
            hair.stroke()

            let hole = window(box.insetBy(dx: tile.border, dy: tile.border), foot: tile.foot, arched: arched)
            cg.setBlendMode(.clear)
            hole.fill()
            cg.setBlendMode(.normal)
            if arched {
                fill(hole, [0.94, 0.84, 0.42, 0].map { .arcana(ArcanaStyle.night, $0) }, [0, 0.58, 0.84, 1], from: CGPoint(x: 0, y: tile.border),
                     to: CGPoint(x: 0, y: max(size.height * 0.26, tile.name * 1.9)), in: cg)
            }
            line.color.setStroke()
            hole.lineWidth = line.width
            hole.stroke()
        }
    }

    // MARK: Words and numbers

    struct Run: Hashable {
        var text: String
        var color: UInt32 = ArcanaStyle.ivory
    }

    static func width(_ text: String, _ face: ArcanaStyle.Face, _ size: CGFloat) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: ArcanaStyle.uiFont(face, size)]).width)
    }
    /// The largest size up to `size` at which the text is no wider than `room`, in half points.
    static func fitting(_ text: String, _ face: ArcanaStyle.Face, _ size: CGFloat, room: CGFloat) -> CGFloat {
        let width = width(text, face, size)
        return (width <= room ? size * 2 : max(16, size * room / width * 2)).rounded(.down) / 2
    }

    private static func string(_ runs: [Run], _ font: UIFont, over color: UIColor? = nil, stroke: CGFloat = 0) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for run in runs {
            var look: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color ?? .arcana(run.color)]
            if stroke > 0 { look[.strokeColor] = color; look[.strokeWidth] = stroke / font.pointSize * 100 }
            result.append(NSAttributedString(string: run.text, attributes: look))
            // The number face draws its slash as a hairline: at a card's size 4/4 read as 44.
            if stroke == 0, run.text.hasSuffix("/") {
                let slash = NSRange(location: result.length - 1, length: 1), before = max(0, slash.location - 1)
                result.addAttributes([.strokeColor: color ?? .arcana(run.color), .strokeWidth: -5.5], range: slash)
                result.addAttribute(.kern, value: font.pointSize * 0.035, range: NSRange(location: before, length: result.length - before))
            }
        }
        return result
    }
    /// Draws text with the middle of its capitals on `middle`. Without `usesLineFragmentOrigin` the point is the baseline itself, whatever
    /// room a font asks for above its lines (Gloock asks for a lot).
    private static func draw(_ text: NSAttributedString, _ font: UIFont, middle: CGPoint) {
        text.draw(with: CGRect(x: middle.x - text.size().width / 2, y: middle.y + font.capHeight / 2, width: 0, height: 0), options: [], context: nil)
    }

    /// Letters with a dark edge. The box is the letters' own, from the top of a capital to the baseline; `edge` lies around it.
    static func words(_ runs: [Run], _ face: ArcanaStyle.Face, _ size: CGFloat, outline: CGFloat, scale: CGFloat) -> UIImage {
        let font = ArcanaStyle.uiFont(face, size), text = string(runs, font)
        let box = CGSize(width: ceil(text.size().width), height: ceil(font.capHeight))
        return made("words|\(runs)|\(face)|\(size)|\(outline)", box, edge: edge, scale: scale) { cg in
            let middle = CGPoint(x: box.width / 2, y: box.height / 2)
            shadow(cg, y: 1, blur: outline > 0 ? 4 : 2.5, .arcana(0x060B2B), scale: scale)
            if outline > 0 {
                cg.setLineJoin(.round)
                draw(string(runs, font, over: .arcana(ArcanaStyle.edge), stroke: outline), font, middle: middle)
                cg.setShadow(offset: .zero, blur: 0, color: nil)
            } else {
                // The shadow twice: names lie on art where a cap ends.
                draw(text, font, middle: middle)
            }
            draw(text, font, middle: middle)
        }
    }

    // MARK: What lies on a card

    static func tabWidth(_ text: String, tile: ArcanaStyle.Tile) -> CGFloat {
        min(tile.width - 2 * tile.border, max(tile.tabWidth, width(text, .number, tile.number) + (tile.small ? 8 : 11)))
    }
    /// Power and toughness, flush in the window's lower right corner under a gold line.
    static func tab(_ runs: [Run], tile: ArcanaStyle.Tile, scale: CGFloat) -> UIImage {
        let text = runs.map(\.text).joined(), size = CGSize(width: tabWidth(text, tile: tile), height: tile.tabHeight)
        return made("tab|\(runs)|\(tile.foot)|\(tile.number)", size, scale: scale) { cg in
            func shape(_ box: CGRect, _ turn: CGFloat) -> UIBezierPath {
                let path = UIBezierPath()
                path.move(to: CGPoint(x: box.minX, y: box.maxY))
                path.addLine(to: CGPoint(x: box.minX, y: box.minY + turn))
                path.addArc(withCenter: CGPoint(x: box.minX + turn, y: box.minY + turn), radius: turn, startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
                path.addLine(to: CGPoint(x: box.maxX, y: box.minY))
                path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - tile.foot))
                path.addArc(withCenter: CGPoint(x: box.maxX - tile.foot, y: box.maxY - tile.foot), radius: tile.foot, startAngle: 0, endAngle: .pi / 2, clockwise: true)
                path.close()
                return path
            }
            let box = CGRect(origin: .zero, size: size), inner = CGRect(x: 1, y: 1, width: size.width - 1, height: size.height - 1), turn: CGFloat = tile.small ? 7 : 9
            UIColor.arcana(ArcanaStyle.foilLine).setFill()
            shape(box, turn).fill()
            UIColor.arcana(ArcanaStyle.tab).setFill()
            shape(inner, turn - 1).fill()
            let font = ArcanaStyle.uiFont(.number, fitting(text, .number, tile.number, room: size.width - 5))
            draw(string(runs, font), font, middle: CGPoint(x: inner.midX, y: inner.midY))
        }
    }

    enum Chip: Hashable { case paper, night }
    static func chipWidth(_ text: String, _ kind: Chip, height: CGFloat) -> CGFloat {
        max(kind == .paper ? height * 1.3 : height, width(text, .name, height * 0.8) + height * 0.36)
    }
    /// How many: a paper chip on a pile of cards, a dark one on lands.
    static func chip(_ text: String, _ kind: Chip, height: CGFloat, scale: CGFloat) -> UIImage {
        let type = height * 0.8, size = CGSize(width: chipWidth(text, kind, height: height), height: height)
        return made("chip|\(text)|\(kind)", size, edge: edge, scale: scale) { cg in
            let shape = rounded(CGRect(origin: .zero, size: size), kind == .night ? height / 3 : height / 2)
            let line = kind == .paper ? UIColor.arcana(ArcanaStyle.ink) : .arcana(ArcanaStyle.ivory, 0.9)
            cg.saveGState()
            shadow(cg, y: 2, blur: 3, .arcana(ArcanaStyle.shade, 0.6), scale: scale)
            line.setStroke()
            shape.lineWidth = 2
            shape.stroke()
            cg.restoreGState()
            UIColor.arcana(kind == .paper ? ArcanaStyle.paper : ArcanaStyle.tab).setFill()
            shape.fill()
            let font = ArcanaStyle.uiFont(.name, type)
            draw(string([Run(text: text, color: kind == .paper ? ArcanaStyle.ink : ArcanaStyle.ivory)], font), font, middle: CGPoint(x: size.width / 2, y: height / 2))
        }
    }

    enum Metal: Hashable { case foil, silver, night }
    private static func coinType(_ text: String, _ metal: Metal, height: CGFloat, room: CGFloat) -> (face: ArcanaStyle.Face, size: CGFloat) {
        let face: ArcanaStyle.Face = metal == .night ? .name : .number
        return (face, fitting(text, face, height * 0.62, room: room - height * 0.4))
    }
    static func coinWidth(_ text: String, _ metal: Metal, height: CGFloat, room: CGFloat) -> CGFloat {
        let type = coinType(text, metal, height: height, room: room)
        return max(height, width(text, type.face, type.size) + height * 0.4)
    }
    /// A counter: gold for +1/+1, dark silver for -1/-1, ink with a gold rim for every other kind.
    static func coin(_ text: String, _ metal: Metal, height: CGFloat, room: CGFloat, scale: CGFloat) -> UIImage {
        let (face, type) = coinType(text, metal, height: height, room: room), size = CGSize(width: coinWidth(text, metal, height: height, room: room), height: height)
        return made("coin|\(text)|\(metal)", size, edge: edge, scale: scale) { cg in
            let shape = rounded(CGRect(origin: .zero, size: size), height / 2)
            cg.saveGState()
            shadow(cg, y: 1.5, blur: 3, .arcana(ArcanaStyle.shade, 0.7), scale: scale)
            UIColor.arcana(ArcanaStyle.ink).setFill()
            shape.fill()
            cg.restoreGState()
            switch metal {
            case .foil: foil(shape, in: cg)
            case .silver: fill(shape, [.arcana(0x5E6687), .arcana(0x2F3654)], [0, 1], from: .zero, to: CGPoint(x: 0, y: height), in: cg)
            case .night: UIColor.arcana(ArcanaStyle.tab).setFill(); shape.fill()
            }
            let rim = rounded(CGRect(origin: .zero, size: size).insetBy(dx: 0.6, dy: 0.6), height / 2)
            UIColor.arcana(metal == .foil ? 0x8A6420 : metal == .silver ? 0xC4CCE4 : ArcanaStyle.foilLine).setStroke()
            rim.lineWidth = 1.2
            rim.stroke()
            let font = ArcanaStyle.uiFont(face, type)
            draw(string([Run(text: text, color: metal == .foil ? ArcanaStyle.ink : ArcanaStyle.ivory)], font), font, middle: CGPoint(x: size.width / 2, y: height / 2))
        }
    }

    /// Keyword signs in one row on a dark ground.
    static func keywords(_ names: [String], size: CGFloat, scale: CGFloat) -> UIImage {
        let pad: CGFloat = 2.5, gap: CGFloat = 2, count = CGFloat(names.count)
        let box = CGSize(width: count * size + (count - 1) * gap + 2 * pad, height: size + 2 * pad)
        return made("keywords|\(names)", box, scale: scale) { _ in
            UIColor.arcana(ArcanaStyle.tab, 0.86).setFill()
            rounded(CGRect(origin: .zero, size: box), min(6, box.height / 2)).fill()
            for (index, name) in names.enumerated() {
                guard let sign = (name.isEmpty ? UIImage.sign("person.2.fill") : UIImage.ability(name))?.withTintColor(.arcana(ArcanaStyle.ivory), renderingMode: .alwaysOriginal),
                      sign.size.width > 0, sign.size.height > 0 else { continue }
                let fit = min(size / sign.size.width, size / sign.size.height)
                let middle = CGPoint(x: pad + CGFloat(index) * (size + gap) + size / 2, y: box.height / 2)
                sign.draw(in: CGRect(x: middle.x - sign.size.width * fit / 2, y: middle.y - sign.size.height * fit / 2, width: sign.size.width * fit, height: sign.size.height * fit))
            }
        }
    }

    // MARK: Sun and moon

    /// A disc of foil, to stand behind a round portrait as its ring.
    static func disc(_ diameter: CGFloat, scale: CGFloat) -> UIImage {
        made("disc", CGSize(width: diameter, height: diameter), scale: scale) { foil(UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: diameter, height: diameter)), in: $0) }
    }

    enum Emblem: Hashable { case sun, moon, sunCoin }
    /// The sun marks a commander, the moon a creature still asleep.
    static func emblem(_ kind: Emblem, size: CGFloat, scale: CGFloat) -> UIImage {
        made("emblem|\(kind)", CGSize(width: size, height: size), edge: edge, scale: scale) { cg in
            let path = UIBezierPath(), unit = size / 24
            var within = CGAffineTransform(scaleX: unit, y: unit)
            shadow(cg, y: 0.5, blur: 2.5, .arcana(0x060B2B), scale: scale)
            if kind == .moon {
                UIColor.arcana(ArcanaStyle.moonlight).setFill()
                let disc = CGRect(x: 2 * unit, y: 2 * unit, width: 20 * unit, height: 20 * unit)
                cg.fillEllipse(in: disc)
                cg.fillEllipse(in: disc)
                // What the earth hides of it.
                cg.setShadow(offset: .zero, blur: 0, color: nil)
                cg.setBlendMode(.clear)
                cg.fillEllipse(in: CGRect(x: 8.5 * unit, y: 0, width: 17 * unit, height: 17 * unit))
                return
            }
            for ray in 0..<8 {
                let angle = CGFloat(ray) * .pi / 4, far: CGFloat = ray % 2 == 0 ? 12 : 11
                func point(_ radius: CGFloat, _ turn: CGFloat) -> CGPoint { CGPoint(x: 12 + radius * cos(angle + turn), y: 12 + radius * sin(angle + turn)) }
                path.move(to: point(far, 0))
                path.addLine(to: point(6.6, 0.24))
                path.addLine(to: point(6.6, -0.24))
                path.close()
            }
            path.append(UIBezierPath(ovalIn: CGRect(x: 6.8, y: 6.8, width: 10.4, height: 10.4)))
            if kind == .sunCoin { within = CGAffineTransform(translationX: 4.5, y: 4.5).scaledBy(x: 0.625, y: 0.625).concatenating(within) }
            path.apply(within)
            if kind == .sunCoin {
                let disc = UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: size, height: size))
                UIColor.arcana(ArcanaStyle.tab).setFill()
                disc.fill()
                cg.setShadow(offset: .zero, blur: 0, color: nil)
                UIColor.arcana(ArcanaStyle.foilLine).setStroke()
                disc.lineWidth = 1.25
                disc.stroke()
            }
            UIColor.arcana(ArcanaStyle.foilLight).setFill()
            path.fill()
            if kind != .sunCoin { path.fill() }
        }
    }

    // MARK: Buttons

    enum Press: Hashable { case normal, pressed, off }

    /// On cloth a button throws a deep shadow; on paper a light one that ends inside the picture.
    private static func buttonShadow(_ cg: CGContext, _ state: Press, y: CGFloat, blur: CGFloat, strength: CGFloat, paper: Bool, scale: CGFloat) {
        let down = state == .pressed
        shadow(cg, y: down ? 1 : paper ? 2.5 : y, blur: down ? 3 : paper ? 4.5 : blur, paper ? .arcana(ArcanaStyle.ink, 0.4) : .arcana(ArcanaStyle.shade, strength), scale: scale)
    }

    /// The one main button: foil, a line of paper, coral.
    static func mainButton(_ size: CGSize, _ state: Press, paper: Bool = false, scale: CGFloat) -> UIImage {
        made("main|\(state)|\(paper)", size, edge: buttonEdge, scale: scale) { cg in
            let box = CGRect(origin: .zero, size: size)
            func capsule(_ inset: CGFloat) -> UIBezierPath { rounded(box.insetBy(dx: inset, dy: inset), size.height / 2 - inset) }
            cg.saveGState()
            buttonShadow(cg, state, y: 4, blur: 9, strength: 0.6, paper: paper, scale: scale)
            UIColor.arcana(ArcanaStyle.foil).setFill()
            capsule(0).fill()
            cg.restoreGState()
            foil(capsule(0), in: cg)
            UIColor.arcana(ArcanaStyle.paper).setFill()
            capsule(1.75).fill()
            let face = capsule(3), colors: [UInt32] = state == .off ? [0x8A4537, 0x7A392C, 0x672C20] : [0xD64C32, 0xC63823, 0xB22D17]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map { UIColor.arcana($0).cgColor } as CFArray, locations: [0, 0.55, 1]) {
                cg.saveGState()
                face.addClip()
                cg.translateBy(x: size.width * 0.4, y: 3)
                cg.scaleBy(x: size.width * 1.2, y: size.height * 1.5)
                cg.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: .drawsAfterEndLocation)
                cg.restoreGState()
            }
            fill(capsule(3), [.arcana(0xFFDCBE, state == .normal ? 0.32 : 0.1), .arcana(0xFFDCBE, 0)], [0, 1], from: CGPoint(x: 0, y: 3), to: CGPoint(x: 0, y: 7), in: cg)
            if state != .normal {
                UIColor.arcana(state == .off ? 0x101634 : ArcanaStyle.shade, state == .off ? 0.42 : 0.12).setFill()
                capsule(0).fill()
            }
        }
    }

    /// The second button and the round ones: ink silk in a gold ring.
    static func silkButton(_ size: CGSize, _ state: Press, lit: Bool, paper: Bool = false, scale: CGFloat) -> UIImage {
        made("silk|\(state)|\(lit)|\(paper)", size, edge: buttonEdge, scale: scale) { cg in
            let box = CGRect(origin: .zero, size: size), shape = rounded(box, size.height / 2)
            cg.saveGState()
            if lit { shadow(cg, y: 0, blur: 8, .arcana(ArcanaStyle.foilLight, 0.8), scale: scale) } else {
                buttonShadow(cg, state, y: 3, blur: 7, strength: state == .off ? 0.25 : 0.5, paper: paper, scale: scale)
            }
            UIColor.arcana(0x101A4C).setFill()
            shape.fill()
            cg.restoreGState()
            fill(shape, state == .pressed ? [.arcana(0x17235A), .arcana(0x0D153F)] : [.arcana(0x1D2C6C), .arcana(0x101A4C)], [0, 1], from: .zero, to: CGPoint(x: 0, y: size.height), in: cg)
            let line: CGFloat = lit ? 2 : 1.25, ring = rounded(box.insetBy(dx: line / 2, dy: line / 2), (size.height - line) / 2)
            UIColor.arcana(lit ? ArcanaStyle.foilLight : 0xDEB660, state == .off ? 0.4 : 0.9).setStroke()
            ring.lineWidth = line
            ring.stroke()
        }
    }
}

/// Letters painted by ArcanaArt; its layout box is the letters alone.
struct ArcanaWords: View {
    let runs: [ArcanaArt.Run]
    let face: ArcanaStyle.Face
    let size: CGFloat
    var outline: CGFloat = 0
    @Environment(\.displayScale) private var scale

    var body: some View {
        Image(uiImage: ArcanaArt.words(runs, face, (size * 2).rounded() / 2, outline: outline, scale: scale)).padding(-ArcanaArt.edge).accessibilityHidden(true)
    }
}

/// The commander's sun, the sleeper's moon.
struct ArcanaEmblem: View {
    let kind: ArcanaArt.Emblem
    let size: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        Image(uiImage: ArcanaArt.emblem(kind, size: size.rounded(), scale: scale)).padding(-ArcanaArt.edge).accessibilityHidden(true)
    }
}
