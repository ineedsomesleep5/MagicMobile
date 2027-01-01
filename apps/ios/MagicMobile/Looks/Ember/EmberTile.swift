import SwiftUI
import UIKit

/// A permanent of Ember as one finished picture: a dark plate with a metal rim in the card's colour, its figure standing out over the
/// upper edge, its name on a ribbon across the chest, power on a sword and toughness on a shield. Drawn off the main thread, once for
/// each state, so a full board is forty still pictures.
enum EmberTile {
    /// Everything that changes the picture besides the art.
    struct Face: Hashable, Sendable {
        struct Sign: Hashable, Sendable { var icon: String }
        struct Counter: Hashable, Sendable { var text: String, kind: Int }
        enum Stats: Hashable, Sendable { case none, body(String, String, Bool), loyalty(Int), defense(Int) }

        var size: CGSize, scale: CGFloat
        var land = false, commander = false, legendary = false
        var name = "", tint = LookTint.none
        var stats = Stats.none
        var count = 1
        /// Where a land's number stands when only its foot or its head looks out: 0 whole, above 0 the foot's height, below 0 the head's.
        var strip: CGFloat = 0
        var signs: [Sign] = [], counters: [Counter] = []
        var sick = false, tapped = false, copy = false
        /// The art is laid behind by the view (a face-down card, a copy's own face).
        var open = false
        /// On a page: a line of its own stands in the foot, the name is a deck's and never shortened like a card's, and nothing is under 13 points.
        var page = false
        /// A card on a page goes by its short name, as on the table.
        var card = false
        /// No line in the foot, so the picture takes its room; a figure may still step out.
        var bare = false
        /// Gold without the crown.
        var crowned = true

        var window: EmberFigure.Window { land ? .land : stats != .none || (page && !bare) ? .figure : name.isEmpty && page ? .full : .tall }
        /// Large plates need more of the art's points.
        var fine: Bool { size.width > 130 }
        var key: String {
            "\(size.width)x\(size.height)@\(scale)|\(land)\(commander)\(legendary)|\(name)|\(tint.rawValue)|\(stats)|\(count)|\(strip)|\(signs.map(\.icon).joined(separator: ","))|\(counters.map { "\($0.text)/\($0.kind)" }.joined(separator: ","))|\(sick)\(tapped)\(copy)\(open)\(page)\(card)\(bare)\(crowned)"
        }
    }

    /// The box the plate is drawn in: 112 units to the slot's width, its foot 4 below the plate's.
    struct Measure {
        let size: CGSize
        var unit: CGFloat { size.width / 112 }
        /// How far the picture hangs over its slot.
        var hang: CGFloat { (size.width * 0.09).rounded(.up) }
        /// From units to points, for a slot whose corner is at `corner`.
        func place(in slot: CGRect) -> CGAffineTransform { CGAffineTransform(a: unit, b: 0, c: 0, d: unit, tx: slot.midX - 60 * unit, ty: slot.maxY - 148 * unit) }
    }

    static func plate(commander: Bool) -> CGPath { commander ? crowned : plain }
    /// The plate as it stands in a slot: what light, lift and flight follow.
    static func outline(_ slot: CGRect) -> Path {
        var place = Measure(size: slot.size).place(in: slot)
        return Path(plain.copy(using: &place) ?? plain)
    }
    private static let plain = EmberPath.make("M20 26H100L112 38V128L99 141H21L8 128V38Z")
    private static let crowned = EmberPath.make("M20 26H100L112 38V127L96 141H72L60 148L48 141H24L8 127V38Z")

    // MARK: Painting

    static func paint(_ face: Face, _ art: EmberFigure?) -> UIImage {
        let measure = Measure(size: face.size), hang = measure.hang
        return EmberPictures.draw(CGSize(width: face.size.width + 2 * hang, height: face.size.height + 2 * hang), scale: face.scale) { cg in
            cg.interpolationQuality = .high
            let slot = CGRect(x: hang, y: hang, width: face.size.width, height: face.size.height)
            if face.land {
                let k = face.size.width / 66
                cg.concatenate(CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: slot.minX, ty: slot.maxY - 82.5 * k))
                land(cg, face, art, unit: k)
            } else {
                cg.concatenate(measure.place(in: slot))
                card(cg, face, art, unit: measure.unit)
            }
        }
    }

    /// An upright image in units, in a context that counts from the top.
    private static func draw(_ cg: CGContext, _ image: CGImage, in rect: CGRect) {
        cg.saveGState()
        cg.translateBy(x: rect.minX, y: rect.maxY); cg.scaleBy(x: 1, y: -1)
        cg.draw(image, in: CGRect(origin: .zero, size: rect.size))
        cg.restoreGState()
    }

    /// Out of the light until it is turned back; what is drawn after it stays bright.
    private static func dim(_ cg: CGContext) {
        cg.saveGState()
        cg.setBlendMode(.sourceAtop); cg.setFillColor(EmberStyle.cg(0x0B1024, 0.48)); cg.fill(CGRect(x: -30, y: -30, width: 200, height: 220))
        cg.restoreGState()
    }

    private static func metal(_ face: Face) -> (light: UInt32, body: UInt32, dark: UInt32, line: UInt32) {
        if face.commander || face.tint == .many { return (0xFFE3A0, 0xC98A33, 0x5E3410, 0xFFF6D8) }
        // Dark steel that has taken the card's colour: bright only where the light falls.
        let enamel = EmberStyle.enamel(face.tint)
        guard face.tint != .none else { return (0x9AA3BC, 0x4B5068, 0x23253A, 0xD5DDF2) }
        return (EmberStyle.mix(0x8B93AE, enamel[0], 0.75), EmberStyle.mix(0x3A3D55, enamel[1], 0.8), EmberStyle.mix(0x1C1D30, enamel[1], 0.3), EmberStyle.mix(enamel[0], 0xFFFFFF, 0.35))
    }

    private static func card(_ cg: CGContext, _ face: Face, _ art: EmberFigure?, unit: CGFloat) {
        let metal = metal(face), outline = plate(commander: face.commander && face.crowned), window = face.window.rect, small = unit < 0.76
        let whole = face.window == .full, glass = EmberPath.make(whole ? "M22.5 32H97.5L106 40.5V127L96.5 136.5H23.5L14 127V40.5Z" : "M22.5 32H97.5L106 40.5V\(window.maxY)H14V40.5Z")

        if face.count > 1 {
            for step in [2, 1] as [CGFloat] {
                cg.saveGState(); cg.translateBy(x: step * 4.2, y: -step * 4.2)
                cg.ember(stroke: plain, EmberStyle.ink, 3); cg.ember(fill: plain, [EmberStyle.mix(metal.body, 0x120B1C, 0.35), EmberStyle.mix(metal.dark, 0x120B1C, 0.4)], from: CGPoint(x: 0, y: 26), to: CGPoint(x: 0, y: 141))
                cg.ember(stroke: plain, metal.light, 1, 0.5)
                cg.restoreGState()
            }
        }
        // The plate and its shadow on the table.
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: 3 * unit), blur: 5 * unit, color: EmberStyle.cg(0x03010A, 0.75))
        cg.ember(stroke: outline, EmberStyle.ink, 3)
        cg.restoreGState()
        if face.open {
            // The plate with its opening cut out.
            let ring = CGMutablePath(); ring.addPath(outline); ring.addPath(glass)
            cg.saveGState(); cg.addPath(ring); cg.clip(using: .evenOdd)
            cg.ember(fill: outline, [metal.light, metal.body, metal.dark], [0, 0.38, 1], from: CGPoint(x: 24, y: 26), to: CGPoint(x: 60, y: 142))
            cg.restoreGState()
            cg.saveGState(); cg.setBlendMode(.clear); cg.addPath(glass); cg.fillPath(); cg.restoreGState()
        } else {
            cg.ember(fill: outline, [metal.light, metal.body, metal.dark], [0, 0.38, 1], from: CGPoint(x: 24, y: 26), to: CGPoint(x: 60, y: 142))
        }
        cg.saveGState()
        cg.translateBy(x: 60, y: 84); cg.scaleBy(x: 0.965, y: 0.968); cg.translateBy(x: -60, y: -84)
        cg.ember(stroke: outline, metal.line, 1.1, 0.75)
        cg.restoreGState()

        // The picture under glass.
        cg.saveGState()
        cg.addPath(glass); cg.clip()
        if !face.open {
            cg.ember(fill: glass, EmberStyle.glass(face.tint))
            if let art { draw(cg, art.back, in: window) }
            let deep: CGFloat = art?.figure != nil ? 1 : 0.5, tone = EmberStyle.glass(face.tint)
            cg.ember(fill: glass, [tone, tone, EmberStyle.ink], [0, 0.3, 1], alpha: [0.3 * deep, 0.2 * deep, 0.8 * deep], from: CGPoint(x: 0, y: 32), to: CGPoint(x: 0, y: window.maxY))
        }
        if face.sick { cg.setBlendMode(.saturation); cg.setFillColor(gray: 0.5, alpha: 0.8); cg.fill(window); cg.setBlendMode(.normal) }
        cg.restoreGState()
        cg.ember(stroke: glass, EmberStyle.ink, 2)

        // The foot, where the numbers stand.
        if !whole {
            let foot = EmberPath.make("M14 \(window.maxY)H106V127L96.5 136.5H23.5L14 127Z")
            cg.ember(fill: foot, [0x0C060F, 0x22142B], from: CGPoint(x: 0, y: window.maxY), to: CGPoint(x: 0, y: 136))
        }
        if let figure = art?.figure, !face.open {
            cg.saveGState()
            // Free above the window; below its edge the frame holds the figure.
            let room = CGMutablePath()
            room.addRect(CGRect(x: 23, y: -20, width: 74, height: 52.5)); room.addRect(CGRect(x: 2, y: -20, width: 116, height: 50)); room.addPath(glass)
            cg.addPath(room); cg.clip(using: .winding)
            if face.sick { cg.beginTransparencyLayer(auxiliaryInfo: nil) }
            draw(cg, figure, in: face.window.stage)
            if face.sick {
                cg.setBlendMode(.sourceAtop); cg.setFillColor(EmberStyle.cg(0x6B7286, 0.4)); cg.fill(face.window.stage)
                cg.endTransparencyLayer()
            }
            cg.restoreGState()
        }

        ribbon(cg, face, unit: unit, small: small, drop: face.window == .tall ? 20 : 0)
        if face.stats == .none, !whole, !(face.commander && face.crowned) {
            for x in [17.5, 102.5] as [CGFloat] {
                let rivet = CGPath(ellipseIn: CGRect(x: x - 2, y: 127.5, width: 4, height: 4), transform: nil)
                cg.ember(stroke: rivet, EmberStyle.ink, 1.6); cg.ember(fill: rivet, metal.light)
            }
        }
        if face.tapped { dim(cg) }
        if face.commander, face.crowned { crown(cg, at: CGPoint(x: 60, y: 139), size: small ? 1.15 : 1) }
        stats(cg, face.stats, small: small)
        signs(cg, face, small: small, foot: face.window == .tall ? 102 : 82)
    }

    // MARK: The ribbon

    private static func ribbon(_ cg: CGContext, _ face: Face, unit: CGFloat, small: Bool, drop: CGFloat) {
        guard !face.name.isEmpty else { return }
        let enamel = EmberStyle.enamel(face.tint), top: CGFloat = 93 - (small ? 4.5 : 0), foot: CGFloat = 111 + (small ? 1.5 : 0)
        cg.saveGState(); cg.translateBy(x: 0, y: drop); defer { cg.restoreGState() }
        for side in [0, 1] {
            let tail = EmberPath.make(side == 0 ? "M2 \(top + 2)L12 \(top - 1)V\(foot + 1)L4 \(foot + 6)L8 \((top + foot) / 2 + 4)Z" : "M118 \(top + 2)L108 \(top - 1)V\(foot + 1)L116 \(foot + 6)L112 \((top + foot) / 2 + 4)Z")
            cg.ember(stroke: tail, EmberStyle.ink, 4); cg.ember(fill: tail, enamel, from: CGPoint(x: 0, y: top), to: CGPoint(x: 0, y: foot + 5))
        }
        let band = EmberPath.make("M8 \(top)Q60 \(top - 10) 112 \(top)V\(foot)Q60 \(foot - 10) 8 \(foot)Z")
        cg.ember(stroke: band, EmberStyle.ink, 5.2)
        cg.ember(fill: band, [0x2E1C2D, 0x180D18], from: CGPoint(x: 0, y: top - 5), to: CGPoint(x: 0, y: foot))
        cg.ember(stroke: EmberPath.make("M9.5 \(top + 1.6)Q60 \(top - 8.2) 110.5 \(top + 1.6)"), enamel[0], 1.7)
        cg.ember(stroke: EmberPath.make("M9.5 \(foot - 1.7)Q60 \(foot - 11.5) 110.5 \(foot - 1.7)"), enamel[1], 1.7)

        // As large as the ribbon is high, never under 11.5 points; a long name goes by its short form, then draws its letters in a little.
        let room: CGFloat = 98, point: CGFloat = face.page ? 13 : 11.5, most: CGFloat = max(small ? 18.5 : face.page ? 12.5 : 15, (point + 1) / unit), least = min(most, max(point / unit, face.page ? 8.6 : 10.5))
        let fits = { (name: String) in EmberLetters.width(name) * least * (face.page ? 0.7 : 0.86) <= room }
        let name = face.page && !face.card ? Self.whole(face.name, fits: fits) : ModernName.short(face.name, legendary: face.legendary, fits: fits)
        let wide = EmberLetters.width(name)
        var size = min(most, max(least, room / max(wide, 0.01))), narrow = min(1, room / max(wide * size, 1))
        let tight: CGFloat = face.page ? 0.7 : 0.76
        if narrow < tight { size *= narrow / tight; narrow = tight }
        let base = (top + foot) / 2 + size * 0.34 - (small ? 1.6 : 0.4)
        let letters = EmberLetters.arch(name, size: size, left: CGPoint(x: 8, y: base), right: CGPoint(x: 112, y: base), rise: 5, narrow: narrow)
        cg.saveGState(); cg.translateBy(x: 0, y: 1); cg.ember(stroke: letters, EmberStyle.ink, 2.4); cg.restoreGState()
        cg.ember(fill: letters, EmberStyle.name)
    }

    /// A deck's name as long as it fits, else its first words.
    private static func whole(_ name: String, fits: (String) -> Bool) -> String {
        if fits(name) { return name }
        var words = name.split(separator: " ")
        while words.count > 1 { words.removeLast(); let short = words.joined(separator: " ") + "…"; if fits(short) { return short } }
        var letters = name
        while letters.count > 3, !fits(letters + "…") { letters.removeLast() }
        return letters + "…"
    }

    // MARK: Numbers

    private static func number(_ cg: CGContext, _ text: String, at: CGPoint, size: CGFloat, edge: CGFloat, room: CGFloat = 36, colors: [UInt32] = [0xFFFFFF, 0xFFF4DC, 0xFFD48A]) {
        let narrow = min(1, room / max(EmberLetters.width(text) * size, 1)), size = size * max(narrow, 0.72), path = EmberLetters.line(text, size: size, middle: at, narrow: min(1, narrow / 0.72))
        cg.ember(stroke: path, EmberStyle.ink, edge)
        cg.saveGState(); cg.translateBy(x: 0, y: edge * 0.25); cg.ember(stroke: path, EmberStyle.ink, edge); cg.restoreGState()
        cg.ember(fill: path, colors, [0, 0.6, 1], from: CGPoint(x: 0, y: at.y - size * 0.7), to: CGPoint(x: 0, y: at.y))
    }

    private static func stats(_ cg: CGContext, _ stats: Face.Stats, small: Bool) {
        let size: CGFloat = small ? 34 : 27, edge: CGFloat = small ? 6.5 : 5.2
        switch stats {
        case .none: break
        case .body(let power, let toughness, let hurt):
            cg.saveGState()
            cg.translateBy(x: small ? 18 : 21, y: small ? 133 : 131); cg.scaleBy(x: small ? 0.86 : 0.92, y: small ? 0.86 : 0.92); cg.rotate(by: .pi / 4)
            sword(cg)
            cg.restoreGState()
            shield(cg, at: small ? CGPoint(x: 96, y: 129.5) : CGPoint(x: 96, y: 126), size: small ? 1.1 : 1.06, fill: [0xFF7A55, 0xD42A1C, 0x7C0E12])
            number(cg, power, at: CGPoint(x: small ? 36 : 35, y: small ? 142 : 138), size: size, edge: edge, room: small ? 44 : 36)
            number(cg, toughness, at: CGPoint(x: 96, y: small ? 141 : 135.5), size: size * 0.96, edge: edge, room: small ? 44 : 36, colors: hurt ? [0xFFF3A8, 0xFFD63A, 0xFF9E1B] : [0xFFFFFF, 0xFFF4DC, 0xFFD48A])
        case .loyalty(let value):
            // A flame-blue stone in the same brass: what a walker has left.
            let stone = EmberPath.make("M77 112H115L119 128L96 148L73 128Z"), inner = EmberPath.make("M80.5 115.5H111.5L114.8 127L96 143.2L77.2 127Z")
            cg.ember(stroke: stone, EmberStyle.ink, 3); cg.ember(fill: stone, EmberStyle.brass, [0, 0.45, 1], from: CGPoint(x: 0, y: 112), to: CGPoint(x: 0, y: 148))
            cg.ember(fill: inner, [0x8FB4FF, 0x3B49C4, 0x1A1A66], from: CGPoint(x: 0, y: 115), to: CGPoint(x: 0, y: 143))
            number(cg, "\(value)", at: CGPoint(x: 96, y: small ? 138 : 136), size: size * 0.96, edge: edge, room: 42)
        case .defense(let value):
            shield(cg, at: CGPoint(x: 95, y: 126), size: small ? 1.25 : 1.15, fill: [0xA9C0DA, 0x4A6688, 0x1D2C46])
            number(cg, "\(value)", at: CGPoint(x: 95, y: small ? 138 : 135.5), size: size * 0.96, edge: edge)
        }
    }

    private static let blade = EmberPath.make("M-4.6 -25L0 -33L4.6 -25V5H-4.6Z"), guardPart = EmberPath.make("M-10 4Q0 9 10 4L10 9Q0 14 -10 9Z"), grip = EmberPath.make("M-2.6 11H2.6V18H-2.6Z")
    private static func sword(_ cg: CGContext) {
        cg.ember(stroke: blade, EmberStyle.ink, 4.4)
        cg.ember(fill: blade, [0x8FA0BC, 0xF4F8FF, 0xA9B7D2, 0xE6EEFF], [0, 0.48, 0.52, 1], from: CGPoint(x: -4.6, y: 0), to: CGPoint(x: 4.6, y: 0))
        cg.ember(stroke: grip, EmberStyle.ink, 3.6); cg.ember(fill: grip, 0x7A3A1E)
        cg.ember(stroke: guardPart, EmberStyle.ink, 4); cg.ember(fill: guardPart, EmberStyle.brass, [0, 0.45, 1], from: CGPoint(x: 0, y: 4), to: CGPoint(x: 0, y: 13))
        let knob = CGPath(ellipseIn: CGRect(x: -3.8, y: 16.2, width: 7.6, height: 7.6), transform: nil)
        cg.ember(stroke: knob, EmberStyle.ink, 3.4); cg.ember(fill: knob, EmberStyle.brass, [0, 0.45, 1], from: CGPoint(x: 0, y: 16), to: CGPoint(x: 0, y: 24))
    }

    private static let shieldRim = EmberPath.make("M0 -17Q9 -14 16.5 -15Q18 4 0 18Q-18 4 -16.5 -15Q-9 -14 0 -17Z"), shieldFace = EmberPath.make("M0 -13Q7.5 -10.8 13 -11.4Q13.6 2.8 0 13.6Q-13.6 2.8 -13 -11.4Q-7.5 -10.8 0 -13Z")
    private static let shine = EmberPath.make("M0 -12Q-7 -10 -12 -10.5Q-12.3 -3 -8.5 3.5Q-4 -2 0 -3Z")
    private static func shield(_ cg: CGContext, at: CGPoint, size: CGFloat, fill: [UInt32]) {
        cg.saveGState(); cg.translateBy(x: at.x, y: at.y); cg.scaleBy(x: size, y: size)
        cg.ember(stroke: shieldRim, EmberStyle.ink, 4.4)
        cg.ember(fill: shieldRim, EmberStyle.brass, [0, 0.45, 1], from: CGPoint(x: 0, y: -17), to: CGPoint(x: 0, y: 18))
        cg.ember(fill: shieldFace, fill, from: CGPoint(x: 0, y: -13), to: CGPoint(x: 0, y: 13.6)); cg.ember(fill: shine, 0xFFFFFF, 0.28)
        cg.restoreGState()
    }

    private static let crownShape = EmberPath.make("M-12 0L-14 -12L-7 -7.5L0 -15L7 -7.5L14 -12L12 0Z")
    static func crown(_ cg: CGContext, at: CGPoint, size: CGFloat) {
        cg.saveGState(); cg.translateBy(x: at.x, y: at.y); cg.scaleBy(x: size, y: size)
        cg.ember(stroke: crownShape, EmberStyle.ink, 5); cg.ember(fill: crownShape, EmberStyle.brass, [0, 0.45, 1], from: CGPoint(x: 0, y: -15), to: .zero)
        cg.ember(stroke: EmberPath.make("M-11 -2.6H11"), 0x7A4517, 1, 0.8)
        cg.restoreGState()
    }

    // MARK: Signs and counters

    private static let steel: [UInt32] = [0xC9D2EC, 0x6A7090, 0x2D2F48]
    /// A small dark enamel disc with a metal rim.
    private static func disc(_ cg: CGContext, at: CGPoint, side: CGFloat, rim: [UInt32] = steel, paint: (CGRect) -> Void) {
        let box = CGRect(x: at.x - side / 2, y: at.y - side / 2, width: side, height: side), round = CGPath(ellipseIn: box, transform: nil)
        cg.ember(stroke: round, EmberStyle.ink, 2.4); cg.ember(fill: round, rim, from: CGPoint(x: 0, y: box.minY), to: CGPoint(x: 0, y: box.maxY))
        cg.ember(fill: CGPath(ellipseIn: box.insetBy(dx: side * 0.1, dy: side * 0.1), transform: nil), 0x1B1226)
        paint(box.insetBy(dx: side * 0.21, dy: side * 0.21))
    }
    private static func icon(_ name: String, _ box: CGRect, _ color: UInt32 = EmberStyle.name) {
        guard let image = UIImage(named: name) else { return }
        let fit = min(box.width / max(image.size.width, 1), box.height / max(image.size.height, 1)), size = CGSize(width: image.size.width * fit, height: image.size.height * fit)
        image.withTintColor(UIColor(cgColor: EmberStyle.cg(color)), renderingMode: .alwaysOriginal).draw(in: CGRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height))
    }

    private static func signs(_ cg: CGContext, _ face: Face, small: Bool, foot: CGFloat) {
        let side: CGFloat = small ? 23 : 18, step = side + 1.5
        // Keywords up the left edge, from the ribbon; counters and "just arrived" up the right.
        let room = Int((foot - (face.count > 1 ? 44 : 26)) / step), shown = face.signs.count > room ? max(0, room - 1) : face.signs.count
        for (index, sign) in face.signs.prefix(shown).enumerated() {
            disc(cg, at: CGPoint(x: 13, y: foot - side / 2 - CGFloat(index) * step), side: side) { icon(sign.icon, $0) }
        }
        if face.signs.count > shown {
            disc(cg, at: CGPoint(x: 13, y: foot - side / 2 - CGFloat(shown) * step), side: side) {
                number(cg, "+\(face.signs.count - shown)", at: CGPoint(x: $0.midX, y: $0.midY + side * 0.21), size: side * 0.6, edge: 0, room: side * 0.76)
            }
        }
        var up = foot - side / 2
        for counter in face.counters.prefix(small ? 2 : 3) { chip(cg, counter.text, right: 117, middle: up, high: side, kind: counter.kind); up -= step }
        if face.sick { disc(cg, at: CGPoint(x: 107, y: up), side: side, rim: [0xBFE9FF, 0x4B8FB8, 0x1C3F5E]) { icon("glyph.bold.hourglass", $0, 0xBFE9FF) } }
        if face.count > 1 { chip(cg, "×\(face.count)", left: small ? -3 : 0, middle: small ? 30 : 31, high: small ? 30 : 23, kind: 3) }
        if face.copy { chip(cg, String(localized: "Copy"), right: 117, middle: 30, high: small ? 23 : 17, kind: 2) }
    }

    /// 0 light with dark letters (+1/+1), 1 violet (-1/-1), 2 dark with a brass rim (any other), 3 the white of a pile's number.
    private static func chip(_ cg: CGContext, _ text: String, left: CGFloat? = nil, right: CGFloat? = nil, middle: CGFloat, high: CGFloat, kind: Int) {
        let size = high * 0.74, wide = max(high, min(66, EmberLetters.width(text) * size) + high * 0.55)
        let box = CGRect(x: left ?? (right ?? 0) - wide, y: middle - high / 2, width: wide, height: high)
        let whole = CGPath(roundedRect: box, cornerWidth: high / 2, cornerHeight: high / 2, transform: nil), inner = CGPath(roundedRect: box.insetBy(dx: 1.6, dy: 1.6), cornerWidth: high / 2 - 1.6, cornerHeight: high / 2 - 1.6, transform: nil)
        cg.ember(stroke: whole, EmberStyle.ink, 3)
        let rim: [UInt32] = [[0xFFFFFF, 0xE8D2A0], [0xC9B2F0, 0x5B3F8E], EmberStyle.brass, [0xFFFFFF, 0xFFE3B0]][kind], fill: [UInt32] = [[0xFFFDF4, 0xFFE2A6], [0x4A2F78, 0x24123F], [0x2E1C2D, 0x180D18], [0xFFFFFF, 0xFFF3DA]][kind]
        cg.ember(fill: whole, rim, from: CGPoint(x: 0, y: box.minY), to: CGPoint(x: 0, y: box.maxY)); cg.ember(fill: inner, fill, from: CGPoint(x: 0, y: box.minY), to: CGPoint(x: 0, y: box.maxY))
        let path = EmberLetters.line(text, size: size, middle: CGPoint(x: box.midX, y: box.midY + size * 0.345), narrow: min(1, (wide - high * 0.4) / max(EmberLetters.width(text) * size, 1)))
        cg.ember(fill: path, kind == 1 || kind == 2 ? EmberStyle.name : 0x3A1608)
    }

    // MARK: Lands

    private static func land(_ cg: CGContext, _ face: Face, _ art: EmberFigure?, unit: CGFloat) {
        let box = CGRect(x: 3, y: 3, width: 60, height: 76.5), window = EmberFigure.Window.land.rect, enamel = EmberStyle.enamel(face.tint)
        let outline = CGPath(roundedRect: box, cornerWidth: 8.5, cornerHeight: 8.5, transform: nil), glass = CGPath(roundedRect: window, cornerWidth: 5, cornerHeight: 5, transform: nil)
        let rim = { (shade: CGFloat) in [EmberStyle.mix(enamel[0], 0x120B1C, shade), EmberStyle.mix(enamel[1], 0x120B1C, shade)] }
        if face.count > 1 {
            for step in [2, 1] as [CGFloat] {
                cg.saveGState(); cg.translateBy(x: step * 2.4, y: -step * 2.4)
                cg.ember(stroke: outline, EmberStyle.ink, 2.8); cg.ember(fill: outline, rim(0.45), from: box.origin, to: CGPoint(x: 0, y: box.maxY))
                cg.restoreGState()
            }
        }
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: 2 * unit), blur: 4 * unit, color: EmberStyle.cg(0x03010A, 0.7))
        cg.ember(stroke: outline, EmberStyle.ink, 2.8)
        cg.restoreGState()
        cg.ember(fill: outline, rim(0), from: box.origin, to: CGPoint(x: 0, y: box.maxY))
        cg.saveGState(); cg.addPath(glass); cg.clip()
        if face.open { cg.setBlendMode(.clear); cg.fill(window) } else {
            cg.ember(fill: glass, EmberStyle.glass(face.tint))
            if let art { draw(cg, art.back, in: window) } else if !face.name.isEmpty { word(cg, face.name, window) }
        }
        cg.restoreGState()
        cg.ember(stroke: glass, EmberStyle.ink, 1.6)
        if face.tapped { dim(cg) }
        for (index, counter) in face.counters.prefix(2).enumerated() { chip(cg, counter.text, right: 63, middle: 14 + CGFloat(index) * 15, high: 14, kind: counter.kind) }
        guard face.count > 1 else { return }
        // Its number, in whatever part of it looks out.
        let strip = abs(face.strip) / unit, size = face.strip == 0 ? 27 : min(27, max(12.5 / unit, (strip - 7) * 1.38)), high = size * 0.7
        let base = face.strip < 0 ? 5 + (min(strip, 82) - 5 - high) / 2 + high : face.strip > 0 ? 82.5 - max(4, (strip - high) / 2) : 72
        number(cg, "\(face.count)", at: CGPoint(x: 58 - EmberLetters.width("\(face.count)") * size / 2, y: base), size: size, edge: 6, room: 46)
    }

    /// Until its picture is there a land says what it is.
    private static func word(_ cg: CGContext, _ name: String, _ window: CGRect) {
        let size: CGFloat = min(12, 48 / max(EmberLetters.width(name), 0.01))
        cg.ember(fill: EmberLetters.line(name, size: size, middle: CGPoint(x: window.midX, y: window.midY)), EmberStyle.name)
    }
}

/// Draws tiles one after the other, away from the screen's own thread.
actor EmberPainter {
    static let shared = EmberPainter()
    private nonisolated let queue = ArtQueue.make("ember.paint")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    func paint(_ face: EmberTile.Face, _ art: EmberFigure?, key: String) -> UIImage? {
        if let kept = EmberPictures.find(key) { return kept }
        guard !Task.isCancelled else { return nil }
        let image = autoreleasepool { EmberTile.paint(face, art) }
        EmberPictures.keep(image, key)
        return image
    }
}
