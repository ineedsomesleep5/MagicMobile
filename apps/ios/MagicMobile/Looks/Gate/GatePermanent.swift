import SwiftUI
import UIKit

/// A permanent in The Gate: its art in a narrow navy frame with an arched head, the name over the top, the numbers in the lower
/// corners. A land has no words: its border says what it makes.
struct GatePermanent: View {
    let model: LookPermanentModel

    private var width: CGFloat { model.size.width }
    private var height: CGFloat { model.size.height }
    private var tile: GateStyle.Tile { .init(width: width, land: model.isLand) }
    private var theirs: Bool { model.zoneName.hasPrefix("Opponent") }
    private var piled: Bool { model.count > 1 }
    private var phasedOut: Bool { model.card.isPhasedOut }
    /// An attacker is turned too, but stays in full colour.
    private var dimmed: Bool { model.tapped && model.mark != .attacking }

    var body: some View {
        ZStack {
            if !phasedOut {
                // The sun stands low at the left: shadows fall to the right and up.
                ModernHalo(corner: 7, blur: tile.shadow, color: GateStyle.shadow.opacity(0.5)).offset(x: tile.small ? 2 : 3.5, y: -1)
                if let ring { ModernHalo(corner: 8, blur: tile.small ? 7 : 11, spread: 3, color: ring.glow) }
            }
            if piled { behind }
            face
            if let ring, !phasedOut { line(ring) }
        }
        .frame(width: width, height: height)
        .overlay(alignment: .topLeading) { if !model.isLand { counters } }
        .overlay { if phasedOut { phasedWord } }
        .rotationEffect(.degrees(model.tapped ? 5 : 0))
        .accessibilityHidden(true)
    }

    // MARK: The card

    private var border: AnyShapeStyle {
        model.isLand ? AnyShapeStyle(GateStyle.landBorder(model.tint)) : AnyShapeStyle(GateStyle.frame(theirs: theirs, commander: model.commander))
    }

    private var face: some View {
        let inner = CGSize(width: width - 2 * tile.border, height: height - 2 * tile.border)
        let window = GateStyle.Tile.outline(top: model.isLand ? 4 : 7, foot: model.isLand ? 2 : 3)
        return ZStack {
            tile.shape.fill(border)
            ZStack {
                Color(hex: 0x0F1A33)
                TavernArtCrop(card: model.card, zoneName: model.zoneName, copyTag: false)
                    .frame(width: inner.width, height: inner.height)
                    .offset(y: model.isLand ? 0 : tile.small ? 3 : 5)
                // Tapped and just arrived dim the picture only: border, name and numbers stay as bright as before.
                if dimmed || model.sick { Color(hex: 0x0A1430, opacity: dimmed ? 0.5 : 0.24) }
                if !model.isLand { shades(inner) }
            }
            .frame(width: inner.width, height: inner.height)
            .clipShape(window)
            window.strokeBorder(Color(hex: model.isLand && model.tint == .black ? 0x1A1626 : 0x0A1226, opacity: model.isLand && model.tint != .black ? 0.55 : 0.9),
                                lineWidth: model.isLand && model.tint == .black ? 1 : 0.5)
                .frame(width: inner.width, height: inner.height)
            tile.shape.strokeBorder(Color(hex: 0x0A1226), lineWidth: 0.75).padding(-0.5)
            LookGilt(outline: tile.shape, model: model)
        }
        .overlay(alignment: .top) { if !model.isLand { heading } }
        .overlay(alignment: .bottomTrailing) { if !model.isLand { stats } }
        .overlay(alignment: .bottomLeading) { if !model.isLand { marks } }
        .overlay(alignment: .topTrailing) { if model.isLand { landCount } }
    }

    private func shades(_ size: CGSize) -> some View {
        let dark = Color(hex: 0x0A1430)
        return VStack(spacing: 0) {
            LinearGradient(stops: [.init(color: dark.opacity(0.88), location: 0), .init(color: dark.opacity(0.66), location: 0.5), .init(color: dark.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom).frame(height: tile.name * 2.1)
            Spacer(minLength: 0)
            if model.stats != nil || piled || !keywords.isEmpty {
                LinearGradient(colors: [dark.opacity(0), dark.opacity(0.72)], startPoint: .top, endPoint: .bottom)
                    .frame(height: size.height * (keywords.isEmpty ? 0.32 : 0.48))
            }
        }
    }

    /// A pile's other cards: edges only, up and to the right.
    private var behind: some View {
        ForEach((1...min(3, model.count - 1)).reversed(), id: \.self) { index in
            tile.shape.fill(border)
                .overlay(tile.shape.strokeBorder(Color(hex: 0x0A1226), lineWidth: 0.75))
                .offset(x: CGFloat(index) * tile.pile, y: -CGFloat(index) * tile.pile)
        }
    }

    // MARK: Words and numbers

    private var heading: some View {
        let room = width - 9, floor = max(11.5, tile.name * 0.92)
        let legendary = model.card.card.typeLine.localizedCaseInsensitiveContains("legendary")
        let name = ModernName.short(model.name, legendary: legendary) { GateInk.width($0, face: .name, size: floor) <= room }
        return VStack(spacing: tile.name * 0.45) {
            GateInk([.init(text: name)], face: .name, size: GateInk.fitting(name, face: .name, size: tile.name, room: room), outline: 0)
            if model.card.tokenCopySourceName != nil {
                GateInk([.init(text: String(localized: "Copy"), color: GateStyle.countInk)], face: .name, size: 11.5, outline: 0.75)
            }
        }
        .frame(width: width)
        .padding(.top, tile.border + tile.name * 0.3)
    }

    private var statRuns: [GateInk.Run] {
        switch model.stats {
        case .body(let power, let toughness, let hurt)?: [.init(text: power + "/"), .init(text: toughness, color: hurt ? 0xFF9A8C : 0xFFFFFF)]
        case .loyalty(let value)?: [.init(text: "\(value)", color: 0xDCD0FF)]
        case .defense(let value)?: [.init(text: "\(value)", color: 0xFFC9A8)]
        case nil: []
        }
    }
    private var statText: String { statRuns.map(\.text).joined() }
    private var countText: String { "×\(model.count)" }
    private var countSize: CGFloat { tile.number - (tile.small ? 3.5 : 3) }
    /// The pile's number and the power share the foot while both fit: "×3 1/1".
    private var raised: Bool {
        piled && !statText.isEmpty && GateInk.width(countText, size: countSize) + GateInk.width(statText, size: tile.number) > width - 13
    }

    private var stats: some View {
        VStack(alignment: .trailing, spacing: tile.keyword * 0.35) {
            if !keywords.isEmpty {
                HStack(spacing: tile.keyword * 0.2) { ForEach(Array(keywords.enumerated()), id: \.offset) { keyword($0.element) } }
            }
            if model.stats != nil { GateInk(statRuns, size: GateInk.fitting(statText, size: tile.number, room: width - 10)) }
        }
        .padding(.trailing, tile.border + 3).padding(.bottom, tile.border + 3.5)
    }

    /// Lower left: just arrived, the commander's crown, how many.
    private var marks: some View {
        VStack(alignment: .leading, spacing: 4) {
            if model.sick { GateDoorway(condition: .shut).frame(width: tile.small ? 13 : 17, height: tile.small ? 15.5 : 20) }
            if model.commander { GateCrown(width: tile.small ? 16 : 25) }
            if piled {
                GateInk([.init(text: countText, color: GateStyle.countInk)], size: countSize).padding(.bottom, raised ? tile.number * 0.95 : 0)
            }
        }
        .padding(.leading, tile.border + 3).padding(.bottom, tile.border + 3.5)
    }

    /// A land pile's number, in the strip that looks out when the row in front covers the rest.
    @ViewBuilder private var landCount: some View {
        if piled {
            let strip: (height: CGFloat, top: Bool) = switch model.seen {
            case .whole: (height, false)
            case .foot(let shows): (min(shows, height), false)
            case .head(let shows): (min(shows, height), true)
            }
            // A capital is about seven tenths of its size.
            let size = min(tile.landNumber, max(11.5, (strip.height - tile.border - 5) * 1.4))
            GateInk([.init(text: "\(model.count)")], size: size)
                .padding(.trailing, tile.border + 3)
                .padding(strip.top ? .top : .bottom, tile.border + 3.5)
                .frame(height: height, alignment: strip.top ? .top : .bottom)
        }
    }

    private var phasedWord: some View {
        let word = String(localized: "Phased out")
        return GateInk([.init(text: word)], face: .name, size: GateInk.fitting(word, face: .name, size: max(11.5, tile.name), room: width - 4), outline: 1)
    }

    // MARK: Counters and keywords

    /// Plates at the left edge, standing out a little.
    private var counters: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(model.counters.prefix(tile.small ? 2 : 3), id: \.self) { GateCounter(badge: $0, size: tile.plate, worded: !tile.small, room: width * 0.8) }
        }
        .offset(x: -4, y: tile.border + tile.name * 1.75)
    }

    private var keywords: [XmageCardIcon] {
        guard !model.isLand else { return [] }
        return Array(model.keywords.filter { $0.iconType.uppercased() != "COMMANDER" }.prefix(tile.small ? (raised ? 1 : 2) : 4))
    }

    @ViewBuilder private func keyword(_ icon: XmageCardIcon) -> some View {
        if icon.textBadge != nil {
            Image(sign: "person.2.fill").font(.system(size: tile.keyword * 0.72, weight: .bold)).foregroundStyle(.white).frame(height: tile.keyword)
        } else if let name = CardImageURL.xmageIconAssetName(for: icon.iconType), let image = UIImage(named: name) {
            Image(uiImage: image).renderingMode(.template).resizable().scaledToFit().foregroundStyle(.white).frame(width: tile.keyword, height: tile.keyword)
        }
    }

    // MARK: The ring

    private struct Ring {
        let color: Color, width: CGFloat, edge: Color, edgeWidth: CGFloat, glow: Color
    }

    /// Light and, outside it, the dark line that keeps it visible on pale stone.
    private var ring: Ring? {
        func gold(_ strength: Double) -> Ring { Ring(color: GateStyle.gold, width: 2.5, edge: GateStyle.goldLine, edgeWidth: 1, glow: Color(hex: 0xFFD98A, opacity: strength)) }
        return switch model.mark {
        case .none: nil
        case .playable, .ability:
            Ring(color: Color(hex: 0x4DFF7A), width: tile.small ? 1.5 : 2, edge: Color(hex: 0x0B5A26), edgeWidth: 0.75, glow: Color(hex: 0x1FE05A, opacity: 0.55))
        case .payable: Ring(color: GateStyle.gold, width: 1.5, edge: GateStyle.goldLine, edgeWidth: 1, glow: Color(hex: 0xFFD98A, opacity: 0.5))
        case .selected, .attacking: gold(0.9)
        case .blocking: Ring(color: Color(hex: 0xDCEAFF), width: 2.5, edge: Color(hex: 0x1D3D78), edgeWidth: 1, glow: Color(hex: 0xBCDCFF, opacity: 0.9))
        case .target: Ring(color: .white, width: 2.5, edge: Color(hex: 0xC2281C), edgeWidth: 1.5, glow: Color(hex: 0xFF8A72, opacity: 0.8))
        }
    }

    private func line(_ ring: Ring) -> some View {
        let base: (top: CGFloat, foot: CGFloat) = model.isLand ? (7, 4) : (9, 5), whole = ring.width + ring.edgeWidth
        return ZStack {
            GateStyle.Tile.outline(top: base.top + whole, foot: base.foot + whole).strokeBorder(ring.edge, lineWidth: ring.edgeWidth + 0.5).padding(-whole)
            GateStyle.Tile.outline(top: base.top + ring.width, foot: base.foot + ring.width).strokeBorder(ring.color, lineWidth: ring.width).padding(-ring.width)
        }
        .allowsHitTesting(false)
    }
}

/// Counters on a plate: green for +1/+1, red for -1/-1, navy for any other, with its word where there is room.
private struct GateCounter: View {
    let badge: CardCounterBadge
    let size: CGSize
    let worded: Bool
    let room: CGFloat

    var body: some View {
        let plus = badge.label == "+1/+1", minus = badge.label == "-1/-1", word = ModernName.counter(badge.name)
        let text = plus ? "+\(badge.count)" : minus ? "−\(badge.count)" : !worded ? "\(badge.count)" : badge.count > 1 ? "\(word) \(badge.count)" : word
        let type = GateInk.fitting(text, size: size.height * 0.58, room: room - 12)
        GateInk([.init(text: text)], size: max(11.5, type), outline: 0)
            .padding(.horizontal, 6)
            .frame(minWidth: size.width)
            .frame(height: size.height)
            .background(GatePlate().fill(Color(hex: plus ? 0x1F7A43 : minus ? 0x8F1F17 : 0x14264A)))
            .overlay(GatePlate().stroke(Color(hex: plus ? 0xC9F5D6 : minus ? 0xFFD9A0 : 0xF0C25C), lineWidth: 1.25))
    }
}
