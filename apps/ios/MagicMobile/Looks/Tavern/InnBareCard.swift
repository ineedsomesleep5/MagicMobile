import SwiftUI
import UIKit

// Settings > Card Frames off: a permanent as on Tavern's approved board. Its art fills the card inside a thin border (gold the
// commander, iron an artifact or a token, walnut the rest), its name lies over the art, its numbers stand on one dark tab. The marks,
// the piles and the signs are the framed card's (InnPermanent.swift).
extension InnPermanent {
    /// A bare card's measures, drawn at 57, 88 and 116 points wide.
    struct Bare {
        let size: CGSize, slim: Bool

        private var more: CGFloat { max(-8, size.width - 57) }
        var border: CGFloat { slim ? 2 : 2.5 }
        var corner: CGFloat { min(9, 6 + more * 0.065) }
        var inner: CGSize { CGSize(width: size.width - 2 * border, height: size.height - 2 * border) }
        /// The art starts lower than the card, so heads stay clear of the name.
        var drop: CGFloat { slim ? 8 : 11 }
        var tab: CGFloat { min(32, 21 + more * 0.152) }
        /// A large card's tab hangs over its corner.
        var out: CGFloat { slim ? 0 : 2 }
        var crown: CGSize { let width = min(24, 15 + more * 0.155); return CGSize(width: width, height: width * InnCrownSign.ratio) }
        var count: CGFloat { slim ? 18 : tab }
        var shield: CGFloat { slim ? 16 : size.width * 0.21 }
    }

    private var bare: Bare { Bare(size: model.size, slim: tile.slim) }
    var bareOutline: InnLight.Outline { .land(corner: bare.corner) }
    private var metal: InnBorder.Metal {
        if model.commander { return .gold }
        return model.isToken || model.card.card.typeLine.localizedCaseInsensitiveContains("artifact") ? .iron : .walnut
    }

    /// The card behind the front one, `index` steps back.
    func bareBehind(_ index: Int) -> some View { InnBorder(metal: metal, size: model.size, corner: bare.corner, kind: .behind(index)) }

    var bareCard: some View {
        // The signs' room: under the name, above the tab and above what stands at the left foot.
        let title = bareTitle, tab = bareTab, top = bare.border + title.size * 1.4, feet = bareFeet(tab, under: top)
        let low = model.size.height - (tab == nil ? bare.border + 2 : bare.tab - bare.out + 2)
        return ZStack {
            Color(hex: InnStyle.outlineInk)
            TavernArtCrop(card: model.card, zoneName: model.zoneName, copyTag: false)
                .frame(width: bare.inner.width, height: bare.inner.height)
                .offset(y: bare.drop)
                .saturation(model.sick ? 0.4 : dimmed ? 0.75 : 1)
            if dimmed || model.sick { Color.black.opacity(dimmed ? 0.4 : 0.22) }
        }
        .frame(width: bare.inner.width, height: bare.inner.height)
        .clipShape(RoundedRectangle(cornerRadius: bare.corner - 1, style: .continuous))
        .frame(width: model.size.width, height: model.size.height)
        .overlay { InnBorder(metal: metal, size: model.size, corner: bare.corner, kind: .front(border: bare.border, name: title.size, drop: bare.drop)) }
        .overlay(alignment: .top) {
            InnInk(lines: title.lines, color: model.commander ? InnStyle.commanderName : InnStyle.name, face: .label, size: title.size, outline: 0.6)
                .padding(.top, bare.border + title.size * 0.36)
        }
        .overlay(alignment: .topLeading) { bareLeft(top: top, low: feet.top, sick: !feet.crowded(under: top, size: bareSign)) }
        .overlay(alignment: .topTrailing) { bareRight(top: top, low: low, sick: feet.crowded(under: top, size: bareSign)) }
        .overlay(alignment: .bottomLeading) { bareFoot(feet) }
        .overlay(alignment: .bottomTrailing) { if let tab { tab.offset(x: bare.out, y: bare.out) } }
        .overlay { if model.mark == .selected { tick } }
    }

    // MARK: Words and numbers

    private var bareTitle: (lines: [String], size: CGFloat) {
        InnInk.name(model.name, legendary: model.card.card.typeLine.localizedCaseInsensitiveContains("legendary"), room: bare.inner.width - 3, size: tile.name, twoLines: false)
    }

    private var bareTab: InnTab? {
        let (text, hurt): (String, Bool)
        switch model.stats {
        case .body(let power, let toughness, let damaged)?: (text, hurt) = ("\(power)/\(toughness)", damaged)
        case .loyalty(let value)?, .defense(let value)?: (text, hurt) = ("\(value)", false)
        case nil: return nil
        }
        return InnTab(text: text, hurt: hurt, rim: metal == .iron ? 0xA9B2A8 : 0xE2A94C, height: bare.tab, room: model.size.width * (tile.slim ? 0.96 : 0.86))
    }

    // MARK: The left foot

    private enum Foot: Hashable { case shield, count, crown }
    private struct Feet {
        var items: [(Foot, CGSize)] = []
        /// How high the lowest stands over the card's edge, where the highest ends, and the room between two.
        var lift: CGFloat = 0, top: CGFloat = 0, gap: CGFloat = 1
        func crowded(under title: CGFloat, size: CGFloat) -> Bool { top - title < size }
    }

    /// How many, the blocker's shield, the commander's crown: one beside the tab where that leaves room, the rest above it.
    private func bareFeet(_ tab: InnTab?, under title: CGFloat) -> Feet {
        var feet = Feet()
        if piled { feet.items.append((.count, CGSize(width: InnSign.width("×\(model.count)", kind: .count, height: bare.count, room: bareCountRoom), height: bare.count))) }
        if model.mark == .blocking { feet.items.append((.shield, CGSize(width: bare.shield, height: bare.shield * 1.15))) }
        if model.commander { feet.items.append((.crown, bare.crown)) }
        let free = model.size.width - (tab.map { $0.width - bare.out } ?? 0) - 2
        // The widest that fits beside the tab stands on the foot.
        if let beside = feet.items.indices.filter({ feet.items[$0].1.width + bareLead(feet.items[$0].0) <= free }).max(by: { feet.items[$0].1.width < feet.items[$1].1.width }) {
            feet.items.insert(feet.items.remove(at: beside), at: 0)
            feet.lift = feet.items[0].0 == .count ? -bare.out : bare.border + 2
            // What stands on it is clear of the tab too.
            if feet.items.count > 1 { feet.lift = max(feet.lift, bare.tab - bare.out + 1 - feet.items[0].1.height) }
        } else if !feet.items.isEmpty {
            feet.lift = bare.tab - bare.out + 1
        }
        func tall() -> CGFloat { feet.items.reduce(-1) { $0 + $1.1.height + 1 } }
        let room = model.size.height - feet.lift - title
        // The gold border and the gold name say commander too; a shield may look out from behind the number.
        if tall() > room, feet.items.count > 1 { feet.items.removeAll { $0.0 == .crown } }
        if tall() > room, feet.items.count > 1 { feet.gap = 1 - (tall() - room) / CGFloat(feet.items.count - 1) }
        feet.top = model.size.height - feet.lift - min(tall(), room)
        return feet
    }
    private func bareLead(_ foot: Foot) -> CGFloat { foot == .count ? -bare.out : bare.border + (tile.slim ? 1 : 3) }
    private var bareCountRoom: CGFloat { model.size.width * (tile.slim && !model.counters.isEmpty ? 0.5 : 0.62) }

    private func bareFoot(_ feet: Feet) -> some View {
        VStack(alignment: .leading, spacing: feet.gap) {
            ForEach(feet.items.reversed(), id: \.0) { foot, size in
                Group {
                    switch foot {
                    case .shield: InnShield(width: bare.shield)
                    case .count: InnSign(text: "×\(model.count)", kind: .count, height: bare.count, room: bareCountRoom)
                    case .crown: InnCrownSign(width: size.width)
                    }
                }
                .frame(width: size.width, height: size.height).padding(.leading, bareLead(foot))
            }
        }
        .padding(.bottom, feet.lift)
    }

    // MARK: Signs at the sides

    private var bareSign: CGFloat { tile.slim ? 14 : min(18, max(15, model.size.width * 0.165)) }

    /// Just arrived, then what it can do.
    private func bareLeft(top: CGFloat, low: CGFloat, sick: Bool) -> some View {
        let size = bareSign, sick = sick && model.sick
        let icons = model.keywords.filter { $0.iconType.uppercased() != "COMMANDER" }
        let shown = icons.prefix(max(0, Int((low - top - (sick ? size + 1 : 0) + 1) / (size + 1))))
        return VStack(alignment: .leading, spacing: 1) {
            if sick { hourglass(size) }
            ForEach(Array(shown.enumerated()), id: \.offset) { _, icon in keyword(icon, size) }
        }
        .padding(.leading, bare.border + 1).padding(.top, top)
    }

    /// Its counters and whether it is a copy, above the tab; the hourglass where the left side is full.
    private func bareRight(top: CGFloat, low: CGFloat, sick: Bool) -> some View {
        let size: CGFloat = tile.slim ? 17 : min(24, model.size.width * 0.215), height = max(size, low - top), sick = sick && model.sick
        return VStack(alignment: .trailing, spacing: 1) {
            if sick, model.counters.isEmpty { hourglass(bareSign).padding(.trailing, bare.border + 1) }
            counterSigns(slots: max(1, Int((height + 2) / (size + 2))), size: size)
        }
        .frame(height: height, alignment: .bottom)
        .padding(.trailing, tile.slim ? 0 : 3).padding(.top, top)
    }
}

// MARK: The parts

/// A bare card's border, the shade under its name and the soft dark inside its edge, one picture over the art; or a whole card
/// that stands behind it.
struct InnBorder: View {
    enum Metal: Hashable {
        case gold, walnut, iron
        fileprivate var colors: [UInt32] {
            switch self { case .gold: [0xFFE09A, 0xC98A34, 0x7A4716]; case .walnut: [0xC98F5A, 0x7A4826, 0x4A2814]; case .iron: [0x6C796F, 0x464A41, 0x2A211A] }
        }
    }
    enum Kind: Hashable { case front(border: CGFloat, name: CGFloat, drop: CGFloat), behind(Int) }

    let metal: Metal, size: CGSize, corner: CGFloat, kind: Kind
    @Environment(\.displayScale) private var scale

    var body: some View {
        let w = (size.width * 2).rounded() / 2, h = (size.height * 2).rounded() / 2
        Image(uiImage: InnPictures.kept("plate|\(metal)|\(w)x\(h)|\(corner)|\(kind)|\(scale)") { draw(CGSize(width: w, height: h)) })
            .resizable().frame(width: size.width + 2 * Self.edge, height: size.height + 2 * Self.edge).padding(-Self.edge)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private static let edge: CGFloat = 1

    private func draw(_ card: CGSize) -> UIImage {
        let edge = Self.edge, rect = CGRect(x: edge, y: edge, width: card.width, height: card.height)
        return InnPictures.draw(CGSize(width: card.width + 2 * edge, height: card.height + 2 * edge), scale: scale) { cg in
            let outer = UIBezierPath(roundedRect: rect, cornerRadius: corner)
            func blend(_ colors: [UIColor], _ places: [CGFloat], from: CGPoint, to: CGPoint) {
                guard let blend = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: places) else { return }
                cg.drawLinearGradient(blend, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            func fill() { blend(metal.colors.map { UIColor(Color(hex: $0)) }, [0, 0.45, 1], from: CGPoint(x: rect.minX + rect.width * 0.1, y: rect.minY), to: CGPoint(x: rect.maxX - rect.width * 0.1, y: rect.maxY)) }
            func dark(_ opacity: CGFloat) -> UIColor { UIColor(Color(hex: InnStyle.shade)).withAlphaComponent(opacity) }

            UIColor(InnStyle.outline).setStroke()
            outer.lineWidth = 2
            outer.stroke()
            switch kind {
            case .behind(let index):
                outer.addClip()
                fill()
                dark(0.05 + 0.15 * CGFloat(index)).setFill()
                UIRectFillUsingBlendMode(rect, .normal)
                dark(0.85).setStroke()
                outer.stroke()
            case .front(let border, let name, let drop):
                let hole = rect.insetBy(dx: border, dy: border), inner = UIBezierPath(roundedRect: hole, cornerRadius: corner - 1)
                cg.saveGState()
                outer.append(inner)
                outer.usesEvenOddFillRule = true
                outer.addClip()
                fill()
                cg.restoreGState()

                inner.addClip()
                // The name's shade is whole where the art hasn't begun.
                let tall = name * 2.6
                blend([dark(1), dark(0.97), dark(0.68), dark(0)], [0, drop / tall, 0.56, 1], from: hole.origin, to: CGPoint(x: hole.minX, y: hole.minY + tall))
                cg.setShadow(offset: .zero, blur: 5 * scale, color: UIColor.black.withAlphaComponent(0.55).cgColor)
                let ring = UIBezierPath(rect: hole.insetBy(dx: -12, dy: -12))
                ring.append(inner)
                ring.usesEvenOddFillRule = true
                UIColor.black.setFill()
                ring.fill()
            }
        }
    }
}

/// Power and toughness, or one number, on a dark tab with a thin rim. A damaged creature's toughness is yellow.
struct InnTab: View {
    let text: String
    let hurt: Bool
    let rim: UInt32
    let height: CGFloat
    /// The widest it may get.
    let room: CGFloat
    @Environment(\.displayScale) private var scale

    private var tall: CGFloat { (height * 2).rounded() / 2 }
    private var side: CGFloat { height < 24 ? 1.5 : 4 }
    private var size: CGFloat { InnInk.fitting(text, size: height * (height < 24 ? 0.81 : 0.86), room: room - 2 * side) }
    var width: CGFloat { min(room, max(height * 1.4, ceil(InnInk.unit(text, .title) * size) + 2 * side)) }

    var body: some View {
        Image(uiImage: InnPictures.kept("tab|\(text)|\(hurt)|\(rim)|\(tall)|\(width)|\(scale)") { draw() })
            .padding(-Self.edge).accessibilityHidden(true)
    }

    private static let edge: CGFloat = 9

    private func draw() -> UIImage {
        let edge = Self.edge, rect = CGRect(x: edge, y: edge, width: width, height: tall)
        return InnPictures.draw(CGSize(width: width + 2 * edge, height: tall + 2 * edge), scale: scale) { cg in
            let corner: CGFloat = height < 24 ? 6 : 8, body = rect.insetBy(dx: 0.6, dy: 0.6)
            // UIBezierPath's own rounded rectangle turns into a capsule at this height.
            let shape = UIBezierPath(cgPath: CGPath(roundedRect: body, cornerWidth: corner, cornerHeight: corner, transform: nil))
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 1.5 * scale), blur: 2.5 * scale, color: UIColor.black.withAlphaComponent(0.65).cgColor)
            UIColor(Color(hex: 0x1E0D07)).setFill()
            shape.fill()
            cg.restoreGState()
            cg.saveGState()
            shape.addClip()
            if let blend = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(Color(hex: 0x3E2012)).cgColor, UIColor(Color(hex: 0x1E0D07)).cgColor] as CFArray, locations: nil) {
                cg.drawLinearGradient(blend, start: rect.origin, end: CGPoint(x: rect.minX, y: rect.maxY), options: [])
            }
            cg.restoreGState()
            UIColor(Color(hex: rim)).setStroke()
            shape.lineWidth = 1.2
            shape.stroke()

            let font = InnStyle.uiFont(.title, size)
            let word = NSMutableAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor(Color(hex: 0xFFF4DC))])
            if hurt, let slash = text.lastIndex(of: "/") {
                word.addAttribute(.foregroundColor, value: UIColor(Color(hex: 0xFFD23C)), range: NSRange(text.index(after: slash)..<text.endIndex, in: text))
            }
            word.draw(at: CGPoint(x: rect.midX - word.size().width / 2, y: rect.midY - font.ascender + font.capHeight / 2))
        }
    }
}

/// The crown on a bare commander's art.
struct InnCrownSign: View {
    let width: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        Image(uiImage: InnPictures.kept("crown|\(width)|\(scale)") {
            let size = CGSize(width: width, height: width * Self.ratio), edge = Self.edge
            return InnPictures.draw(CGSize(width: size.width + 2 * edge, height: size.height + 2 * edge), scale: scale) { cg in
                let path = UIBezierPath(cgPath: InnCrown().path(in: CGRect(origin: CGPoint(x: edge, y: edge), size: size)).cgPath)
                path.lineJoinStyle = .round
                path.lineWidth = max(2, width * 0.13)
                cg.setShadow(offset: CGSize(width: 0, height: scale), blur: 2 * scale, color: UIColor.black.cgColor)
                UIColor(Color(hex: 0x3A1A06)).setStroke()
                path.stroke()
                cg.setShadow(offset: .zero, blur: 0, color: nil)
                UIColor(Color(hex: 0xFFCF62)).setFill()
                path.fill()
            }
        })
        .padding(-Self.edge).accessibilityHidden(true)
    }

    static let ratio: CGFloat = 0.62
    private static let edge: CGFloat = 4
}
