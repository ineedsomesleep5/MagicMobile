import SwiftUI
import UIKit

/// A permanent in Observatory: its art edge to edge in a hairline of brass, the name over the top, its strength in a dark lens in the
/// lower right corner. A land has no words at all: its border says what it makes.
struct ObservatoryPermanent: View {
    let model: LookPermanentModel

    private var tile: ObservatoryStyle.Tile { .init(width: model.size.width, land: model.isLand, commander: model.commander) }
    private var phasedOut: Bool { model.card.isPhasedOut }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: tile.corner, style: .continuous) }
    private var piled: Bool { model.count > 1 }
    private var hairline: Color { model.commander ? ObservatoryStyle.brassBright : ObservatoryStyle.brass }
    private var fade: Color { Color(hex: 0x060C28) }

    var body: some View {
        ZStack {
            if !phasedOut {
                ModernHalo(corner: tile.corner, blur: tile.small ? 5 : 9, color: Color(hex: 0x020516, opacity: 0.65)).offset(y: tile.small ? 2 : 4)
                glow
            }
            if piled { behind }
            edges
            face
        }
        .frame(width: model.size.width, height: model.size.height)
        .overlay { if phasedOut { phasedWord } }
        .rotationEffect(.degrees(model.tapped ? tile.tilt : 0))
        .accessibilityHidden(true)
    }

    // MARK: The card

    private var face: some View {
        ZStack {
            Color(hex: ObservatoryStyle.night)
            TavernArtCrop(card: model.card, zoneName: model.zoneName, copyTag: false)
                .frame(width: model.size.width, height: model.size.height)
                // The art slides down a little, so faces stay clear of the name.
                .offset(y: model.isLand ? 0 : model.size.height * 0.07)
                .saturation(model.sick && !model.isLand ? 0.4 : 1)
            // Tapped and just arrived dim the picture only: border, name and numbers stay readable.
            if model.tapped || (model.sick && !model.isLand) {
                Color(hex: 0x060A22, opacity: !model.tapped ? 0.16 : model.isLand ? 0.58 : 0.44)
            }
            if model.isLand { landBorder } else { shade }
        }
        .frame(width: model.size.width, height: model.size.height)
        .overlay(alignment: .bottomTrailing) { if model.stats != nil { lens } }
        .clipShape(shape)
        .overlay { LookGilt(outline: shape, model: model) }
        .overlay(alignment: .top) { if !model.isLand { heading } }
        .overlay(alignment: .topTrailing) { if !model.isLand { counters } }
        .overlay(alignment: .bottomTrailing) { if model.isLand { landCount } else { stats } }
        .overlay(alignment: .bottomLeading) { if !model.isLand { marks } }
    }

    /// The name's ground.
    private var shade: some View {
        VStack(spacing: 0) {
            LinearGradient(stops: [.init(color: fade.opacity(0.96), location: 0), .init(color: fade.opacity(0.86), location: 0.44),
                                   .init(color: fade.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: min(tile.name * 2.5, model.size.height * 0.5))
            Spacer(minLength: 0)
        }
    }

    private var landBorder: some View {
        let black = model.tint == .black
        return ZStack {
            shape.inset(by: tile.landBorder).strokeBorder(Color(hex: black ? 0x0B0810 : 0x060A22, opacity: black ? 1 : 0.65), lineWidth: black ? 1.2 : 0.6)
            shape.strokeBorder(ObservatoryStyle.landBorder(model.tint), lineWidth: tile.landBorder)
            if model.tapped { shape.strokeBorder(.black.opacity(0.2), lineWidth: tile.landBorder) }
        }
    }

    // MARK: Words and numbers

    private var heading: some View {
        let room = model.size.width - 6
        let legendary = model.card.card.typeLine.localizedCaseInsensitiveContains("legendary")
        let name = ModernName.short(model.name, legendary: legendary) { ObservatoryInk.width($0, face: .name, size: tile.nameFloor) <= room }
        return VStack(spacing: tile.name * 0.42) {
            ObservatoryInk(name, color: model.commander ? ObservatoryStyle.gold : ObservatoryStyle.paper, face: .name,
                           size: ObservatoryInk.fitting(name, face: .name, size: tile.name, room: room), outline: 0.5)
            if model.card.tokenCopySourceName != nil {
                ObservatoryInk(String(localized: "Copy"), color: ObservatoryStyle.gold, face: .name, size: max(11.5, tile.name * 0.85), outline: 0.75)
            }
        }
        .padding(.top, tile.name * 0.38)
    }

    private var statText: (text: String, color: UInt32) {
        switch model.stats {
        case .body(let power, let toughness, let hurt)?: ("\(power)/\(toughness)", hurt ? ObservatoryStyle.loss : ObservatoryStyle.paper)
        case .loyalty(let value)?: ("\(value)", ObservatoryStyle.ice)
        case .defense(let value)?: ("\(value)", 0xFFC9A8)
        case nil: ("", ObservatoryStyle.paper)
        }
    }
    private var statSize: CGFloat { ObservatoryInk.fitting(statText.text, size: tile.number, room: model.size.width - 8) }
    /// Strength and the pile's number share the foot only while both are short.
    private var raised: Bool { piled && statText.text.count + "\(model.count)".count > 4 }

    /// The dark lens the strength stands in, cut off by the card's corner. It grows with the number.
    private var lens: some View {
        let high = tile.width * 0.6, shown = max(tile.width * 0.42, ObservatoryInk.width(statText.text, size: statSize) + 11)
        let wide = shown / 0.7 * 1.12
        return Ellipse()
            .fill(RadialGradient(colors: [Color(hex: 0x263A7A, opacity: 0.94), Color(hex: 0x080E2E, opacity: 0.95)], center: UnitPoint(x: 0.34, y: 0.24),
                                 startRadius: 0, endRadius: high * 0.6))
            .overlay(Ellipse().strokeBorder(hairline, lineWidth: 1))
            .frame(width: wide, height: high)
            .offset(x: wide - shown, y: high * 0.5)
    }

    private var stats: some View {
        VStack(alignment: .trailing, spacing: tile.keyword * 0.7) {
            if !keywords.isEmpty {
                HStack(spacing: tile.keyword * 0.2) { ForEach(keywords, id: \.self) { keyword($0) } }
                    .padding(.horizontal, 3).padding(.vertical, 2)
                    .background(Capsule().fill(fade.opacity(0.72)))
            }
            if model.stats != nil { ObservatoryInk(statText.text, color: statText.color, size: statSize) }
        }
        .padding(.trailing, tile.width * 0.045).padding(.bottom, model.stats == nil ? 4 : 5)
    }

    /// Lower left: just arrived, the commander's crown, how many.
    private var marks: some View {
        VStack(alignment: .leading, spacing: 4) {
            if model.sick {
                Image("observatory-just-arrived").resizable().foregroundStyle(ObservatoryStyle.brassBright)
                    .frame(width: tile.small ? 14 : 18, height: tile.small ? 14 : 18)
            }
            if model.commander { ObservatoryCrown(width: tile.width >= 80 ? tile.width * 0.27 : 16) }
            if piled { ObservatoryInk("×\(model.count)", color: ObservatoryStyle.gold, size: tile.count).padding(.bottom, raised ? tile.number + 2 : 0) }
        }
        .padding(.leading, tile.width * 0.055).padding(.bottom, 5)
    }

    /// A land pile's number, in the strip that looks out when the row in front covers the rest.
    @ViewBuilder private var landCount: some View {
        if piled {
            let strip: (height: CGFloat, top: Bool) = switch model.seen {
            case .whole: (tile.landNumber + 2 * tile.landBorder + 4, false)
            case .foot(let height): (height, false)
            case .head(let height): (height, true)
            }
            // A capital is about two thirds of its size.
            ObservatoryInk("\(model.count)", size: min(tile.landNumber, max(11.5, (strip.height - tile.landBorder - 3) * 1.4)))
                .padding(.trailing, tile.landBorder + 3)
                .padding(strip.top ? .top : .bottom, tile.landBorder)
                .frame(height: strip.height)
                .frame(height: model.size.height, alignment: strip.top ? .top : .bottom)
        }
    }

    // MARK: Counters and keywords

    private var counters: some View {
        VStack(alignment: .trailing, spacing: 2) {
            ForEach(model.counters.prefix(tile.small ? 2 : 3), id: \.self) {
                ObservatoryCounter(badge: $0, size: tile.counter, worded: !tile.small, room: model.size.width - 8)
            }
        }
        .padding(.trailing, 2).padding(.top, tile.name * 1.5)
    }

    private var keywords: [XmageCardIcon] {
        guard !model.isLand else { return [] }
        let icons = model.keywords.filter { $0.iconType.uppercased() != "COMMANDER" }
        return Array(icons.prefix(tile.small ? (raised ? 1 : 2) : 4))
    }

    @ViewBuilder private func keyword(_ icon: XmageCardIcon) -> some View {
        if icon.textBadge != nil {
            Image(sign: "person.2.fill").font(.system(size: tile.keyword * 0.72, weight: .bold)).foregroundStyle(ObservatoryStyle.title)
                .frame(height: tile.keyword)
        } else if let name = CardImageURL.xmageIconAssetName(for: icon.iconType), let image = UIImage(named: name) {
            Image(uiImage: image).renderingMode(.template).resizable().scaledToFit().foregroundStyle(ObservatoryStyle.title)
                .frame(width: tile.keyword, height: tile.keyword)
        }
    }

    private var phasedWord: some View {
        let word = String(localized: "Phased out")
        return ObservatoryInk(word, face: .name, size: ObservatoryInk.fitting(word, face: .name, size: tile.name, room: model.size.width - 4))
    }

    // MARK: Around the card

    /// The brass hairline and the dark one outside it, both outside the art. A land has only the dark one.
    private var edges: some View {
        ZStack {
            grown(tile.edge).fill(Color(hex: ObservatoryStyle.night)).padding(-tile.edge)
            if !model.isLand { grown(tile.line).fill(hairline).padding(-tile.line) }
            if let light, light.line > 0, !phasedOut {
                grown(tile.edge + light.line).strokeBorder(light.color, lineWidth: light.line).padding(-tile.edge - light.line)
            }
        }
    }
    private func grown(_ by: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: tile.corner + by, style: .continuous) }

    /// Two cards stand behind the front one of a pile.
    private var behind: some View {
        ForEach([2, 1], id: \.self) { index in
            grown(tile.line).fill(Color(hex: 0x0B1638))
                .overlay(grown(tile.line).strokeBorder(model.isLand ? ObservatoryStyle.landBorder(model.tint).opacity(0.75) : hairline.opacity(0.7), lineWidth: model.isLand ? 1.6 : 1))
                .padding(-tile.line)
                .offset(x: CGFloat(index) * (tile.step + 0.6), y: -CGFloat(index) * (tile.step + 0.6))
        }
    }

    /// What you may do is light alone; what is done or chosen adds a line.
    private var light: (color: Color, strength: Double, line: CGFloat)? {
        switch model.mark {
        case .none: nil
        case .playable: (ObservatoryStyle.glow, model.isLand ? 0.5 : 0.75, 0)
        case .ability: (ObservatoryStyle.glow, 0.6, 0)
        case .payable: (ObservatoryStyle.glow, 0.75, 1.2)
        case .selected: (Color(hex: 0xFFE09A), 0.7, 2)
        case .target: (.white, 0.75, 1.6)
        case .attacking: (ObservatoryStyle.cardLight(model.tint), 0.75, 1.6)
        case .blocking: (Color(hex: 0xB9D2FF), 0.65, 1.6)
        }
    }

    @ViewBuilder private var glow: some View {
        if let light { ModernHalo(corner: tile.corner + 2, blur: tile.small ? 9 : 13, spread: 4, color: light.color.opacity(light.strength)) }
    }
}

/// The one mark of a commander.
struct ObservatoryCrown: View {
    let width: CGFloat

    var body: some View {
        Image("observatory-crown").resizable().frame(width: width, height: width * 15 / 26).accessibilityHidden(true)
    }
}

/// Counters are planets: gold for +1/+1, violet for -1/-1. Any other is a dark capsule with its word where there is room.
private struct ObservatoryCounter: View {
    let badge: CardCounterBadge
    let size: CGFloat
    let worded: Bool
    let room: CGFloat

    private var planet: String? { badge.label == "+1/+1" ? "observatory-planet-gold" : badge.label == "-1/-1" ? "observatory-planet-violet" : nil }

    var body: some View {
        if let planet {
            let text = "\(badge.count)"
            Image(planet).resizable().frame(width: size, height: size)
                .overlay { ObservatoryInk(text, size: ObservatoryInk.fitting(text, size: size * 0.68, room: size)) }
        } else {
            let word = ModernName.counter(badge.name)
            let text = !worded ? "\(badge.count)" : badge.count > 1 ? "\(word) \(badge.count)" : word
            ObservatoryInk(text, color: ObservatoryStyle.gold, size: ObservatoryInk.fitting(text, size: size * 0.56, room: room - size * 0.5), outline: 0)
                .padding(.horizontal, size * 0.25)
                .frame(minWidth: size * 0.84, minHeight: size * 0.84)
                .background(Capsule().fill(Color(hex: ObservatoryStyle.night)))
                .overlay(Capsule().strokeBorder(ObservatoryStyle.brass, lineWidth: 1))
        }
    }
}
