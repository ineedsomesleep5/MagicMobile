import SwiftUI
import UIKit

extension LookSkin {
    /// Arcana's pages: ink on ivory paper. Foil can't be read there, so the accent is the bronze in its shade; coral is kept for the
    /// one main button and for what you chose.
    static let arcana = LookSkin(
        text: ArcanaStyle.inkColor, dimming: 0.74,
        gold: Color(hex: ArcanaStyle.bronze), ember: Color(hex: 0xC63823), seam: Color(hex: 0xC63823),
        win: Color(hex: ArcanaStyle.sage), loss: Color(hex: ArcanaStyle.deepCoral),
        metal: LinearGradient(colors: [Color(hex: 0x95671A), Color(hex: 0x6B460C)], startPoint: .top, endPoint: .bottom),
        pewter: LinearGradient(colors: [Color(hex: 0x5D678F), Color(hex: 0x3E4770)], startPoint: .top, endPoint: .bottom),
        goldFill: LinearGradient(colors: [Color(hex: 0xF6DD9C), Color(hex: 0xDDB257)], startPoint: .top, endPoint: .bottom), onGold: ArcanaStyle.inkColor,
        orange: LinearGradient(colors: [Color(hex: 0xD64C32), Color(hex: 0xC63823), Color(hex: 0xB22D17)], startPoint: .top, endPoint: .bottom), orangeRim: Color(hex: 0xC79A3A),
        ground: Color(hex: ArcanaStyle.paper), glassTop: Color(hex: 0xFFFDF6), glassBottom: Color(hex: 0xFBF2E1),
        hairline: LinearGradient(colors: [ArcanaStyle.inkColor.opacity(0.3), ArcanaStyle.inkColor.opacity(0.24)], startPoint: .top, endPoint: .bottom),
        light: true,
        title: { size, _ in ArcanaStyle.font(size >= 24 ? .title : .word, size) },
        label: { ArcanaStyle.label($0, $1) })
}

extension ArcanaStyle {
    static let inkColor = Color(hex: ink)
    /// Foil's shade, dark enough for words on paper.
    static let bronze: UInt32 = 0x7F5510
    static let coral: UInt32 = 0xC63823, deepCoral: UInt32 = 0xA92F1D, sage: UInt32 = 0x3F5A3C, softInk: UInt32 = 0x4A5684
    /// The foot of every page.
    static let foot: UInt32 = 0x0E1A48

    /// Everything you read on a page. Never thinner than medium: ink on paper needs the weight.
    static func label(_ size: CGFloat, _ weight: Font.Weight) -> Font {
        switch weight {
        case .semibold, .bold, .heavy, .black: font(.text, size)
        default: UIFont.fontNames(forFamilyName: "Hanken Grotesk").isEmpty ? .system(size: size, weight: .medium) : font(.text, size)
        }
    }

    /// The largest type up to `size` in which no single word is wider than `room`: German words are long and must not break.
    static func wordFont(_ text: String, _ face: Face, _ size: CGFloat, floor: CGFloat = 13, room: CGFloat) -> Font {
        // Smaller first, then broken at its hyphens, then in the narrow face.
        guard writes(text) else { return font(.name, max(floor + 0.5, size - 2)) }
        let words = text.split(separator: " ").map(String.init), pieces = words.flatMap { word in word.split(separator: "-").map { word.contains("-") ? $0 + "-" : String($0) } }
        for part in [words, pieces] {
            let widest = part.map { ArcanaArt.width($0, face, size) }.max() ?? 0
            if widest * floor <= room * size { return font(face, min(size, (size * room / max(widest, 1) * 4).rounded(.down) / 4)) }
        }
        return font(.name, floor + 0.5)
    }
}

extension ArcanaArt {
    // MARK: Paper

    /// A playing card of ivory paper with an ink and a foil line round it, its shadow in `buttonEdge`.
    static func paperCard(_ size: CGSize, scale: CGFloat) -> UIImage {
        made("paper", size, edge: buttonEdge, scale: scale) { cg in
            let box = CGRect(origin: .zero, size: size), outer = rounded(box, 7)
            cg.saveGState()
            shadow(cg, y: 2.5, blur: 5, .arcana(ArcanaStyle.ink, 0.38), scale: scale)
            UIColor.arcana(0xFFFDF7).setFill()
            outer.fill()
            cg.restoreGState()
            fill(outer, [.arcana(0xFFFDF7), .arcana(0xFBF3E3)], [0, 1], from: .zero, to: CGPoint(x: size.width * 0.4, y: size.height), in: cg)
            for (inset, width, color) in [(0.25, 0.5, UIColor.arcana(ArcanaStyle.ink, 0.35)), (4, 1.25, .arcana(ArcanaStyle.ink)), (6.5, 0.75, .arcana(0xC79A3A))] as [(CGFloat, CGFloat, UIColor)] {
                color.setStroke()
                let line = rounded(box.insetBy(dx: inset, dy: inset), max(2, 7 - inset * 0.7))
                line.lineWidth = width
                line.stroke()
            }
        }
    }

    // MARK: A deck's picture

    struct DeckMount: Hashable {
        /// The name's panel under the art; none where the name lies on the art.
        var panel: CGFloat = 0
        /// How much of the art's foot is night, for what lies on it.
        var shade: CGFloat = 0
        var strength: CGFloat = 0.8
        var chosen = false
    }
    /// The mount's width around a deck's art.
    static let deckBorder: CGFloat = 4

    /// Everything of a deck's picture but its art and words: the ink mount with an arched window cut out, a line of foil round it, the
    /// panel, and coral round a chosen deck. It lies over the art, so no deck needs a mask.
    static func deckMount(_ mount: DeckMount, size: CGSize, scale: CGFloat) -> UIImage {
        made("deck|\(mount)", size, edge: edge, scale: scale) { cg in
            let box = CGRect(origin: .zero, size: size), outer = rounded(box, 9), border = deckBorder
            cg.saveGState()
            if mount.chosen {
                UIColor.arcana(0xC63823).setFill()
                rounded(box.insetBy(dx: -4.5, dy: -4.5), 13).fill()
                UIColor.arcana(ArcanaStyle.paper).setFill()
                rounded(box.insetBy(dx: -2.5, dy: -2.5), 11).fill()
            } else {
                shadow(cg, y: 1.5, blur: 2.8, .arcana(ArcanaStyle.ink, 0.45), scale: scale)
            }
            UIColor.arcana(ArcanaStyle.foot).setFill()
            outer.fill()
            cg.restoreGState()

            let window = CGRect(x: border, y: border, width: size.width - 2 * border, height: size.height - (mount.panel > 0 ? mount.panel + 2 * border : 2 * border) + (mount.panel > 0 ? 1 : 0))
            let hole = arch(window, foot: mount.panel > 0 ? 1.5 : 5)
            cg.setBlendMode(.clear)
            hole.fill()
            cg.setBlendMode(.normal)
            if mount.shade > 0 {
                fill(hole, [0, 0.7, 1].map { .arcana(ArcanaStyle.night, $0 * mount.strength) }, [0, 0.5, 1], from: CGPoint(x: 0, y: window.maxY - mount.shade), to: CGPoint(x: 0, y: window.maxY), in: cg)
            }
            UIColor.arcana(ArcanaStyle.foilLine).setStroke()
            hole.lineWidth = 1
            hole.stroke()
            if mount.panel > 0 {
                let panel = rounded(CGRect(x: border, y: size.height - border - mount.panel, width: size.width - 2 * border, height: mount.panel), 3)
                UIColor.arcana(mount.chosen ? 0xC63823 : 0xF8EFDF).setFill()
                panel.fill()
            }
        }
    }

    /// Straight sides under an arch as wide as they stand apart.
    static func arch(_ box: CGRect, foot: CGFloat) -> UIBezierPath {
        let rise = min(box.width * 0.31, box.height * 0.3), bend: CGFloat = 0.5523, path = UIBezierPath()
        path.move(to: CGPoint(x: box.minX, y: box.minY + rise))
        path.addCurve(to: CGPoint(x: box.midX, y: box.minY), controlPoint1: CGPoint(x: box.minX, y: box.minY + rise * (1 - bend)), controlPoint2: CGPoint(x: box.midX - box.width / 2 * bend, y: box.minY))
        path.addCurve(to: CGPoint(x: box.maxX, y: box.minY + rise), controlPoint1: CGPoint(x: box.midX + box.width / 2 * bend, y: box.minY), controlPoint2: CGPoint(x: box.maxX, y: box.minY + rise * (1 - bend)))
        path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - foot))
        path.addArc(withCenter: CGPoint(x: box.maxX - foot, y: box.maxY - foot), radius: foot, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        path.addLine(to: CGPoint(x: box.minX + foot, y: box.maxY))
        path.addArc(withCenter: CGPoint(x: box.minX + foot, y: box.maxY - foot), radius: foot, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        path.close()
        return path
    }

    // MARK: Sun and moon

    /// The sun with its coral face, small, as a slider's knob.
    static func sun(_ diameter: CGFloat, scale: CGFloat) -> UIImage {
        made("sun", CGSize(width: diameter, height: diameter), edge: edge, scale: scale) { cg in
            shadow(cg, y: 1, blur: 2, .arcana(ArcanaStyle.ink, 0.45), scale: scale)
            UIImage(named: "arcana-sun")?.draw(in: CGRect(x: 0, y: 0, width: diameter, height: diameter))
            cg.setShadow(offset: .zero, blur: 0, color: nil)
            let face = diameter * 0.47
            UIColor.arcana(0xC63823).setFill()
            cg.fillEllipse(in: CGRect(x: (diameter - face) / 2, y: (diameter - face) / 2, width: face, height: face))
        }
    }

    /// A moon of foil on a night disc, lit from the right as far as `share`.
    static func moon(_ diameter: CGFloat, share: CGFloat, scale: CGFloat) -> UIImage {
        let share = (min(1, max(0, share)) * 40).rounded() / 40
        return made("moon|\(share)", CGSize(width: diameter, height: diameter), edge: edge, scale: scale) { cg in
            let box = CGRect(x: 0, y: 0, width: diameter, height: diameter), rim = max(1.5, diameter * 0.055)
            cg.saveGState()
            shadow(cg, y: 1, blur: 2, .arcana(ArcanaStyle.ink, 0.45), scale: scale)
            UIColor.arcana(ArcanaStyle.foil).setFill()
            cg.fillEllipse(in: box)
            cg.restoreGState()
            foil(UIBezierPath(ovalIn: box), in: cg)
            UIColor.arcana(ArcanaStyle.foot).setFill()
            cg.fillEllipse(in: box.insetBy(dx: rim, dy: rim))
            guard share > 0 else { return }
            let radius = diameter / 2 - rim * 2, middle = diameter / 2, path = UIBezierPath()
            path.addArc(withCenter: CGPoint(x: middle, y: middle), radius: radius, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: true)
            for step in 1...32 {
                let angle = CGFloat.pi / 2 - CGFloat(step) / 32 * .pi
                path.addLine(to: CGPoint(x: middle + radius * (1 - 2 * share) * cos(angle), y: middle + radius * sin(angle)))
            }
            path.close()
            foil(path, in: cg)
        }
    }
}
