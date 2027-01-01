import SwiftUI
import UIKit

/// A permanent in Tavern: its art in a painted frame that says what it is (gold a creature, walnut a token, silver an artifact, rose
/// gold an enchantment, a crown on the commander), the numbers on two gems. Below 80 points the frame is a slim edition of the same.
/// A land keeps a thin border in the colour it makes. With Card Frames off in Settings the same facts stand on bare art (InnBareCard.swift).
struct InnPermanent: View {
    let model: LookPermanentModel
    @Environment(\.cardFrames) private var frames

    private var plain: Bool { !frames && !model.isLand }
    var tile: InnStyle.Tile { .init(size: model.size, land: model.isLand) }
    private var phasedOut: Bool { model.card.isPhasedOut }
    var piled: Bool { model.count > 1 }
    /// An attacker is turned too, but stays in full light.
    var dimmed: Bool { model.tapped && model.mark != .attacking }

    private var outline: InnLight.Outline {
        if model.isLand { return .land(corner: tile.landCorner) }
        if plain { return bareOutline }
        return tile.slim ? (model.commander ? .slimCrown : .slim) : (model.commander ? .fullCrown : .full)
    }
    private var frameName: String {
        let line = model.card.card.typeLine.lowercased()
        let kind = model.commander ? "commander" : model.isToken ? "token" : line.contains("artifact") ? "artifact" : line.contains("enchantment") ? "enchantment" : "creature"
        return "inn-\(tile.slim ? "slim" : "frame")-\(kind)"
    }

    var body: some View {
        ZStack {
            if !phasedOut {
                InnLight(outline: outline, size: model.size, kind: .glow(blur: tile.slim ? 5 : 8), color: .black.opacity(0.6)).offset(x: tile.slim ? 1 : 2, y: tile.slim ? 2 : 4)
                light
            }
            if piled { behind }
            if model.isLand { land } else if plain { bareCard } else { card }
        }
        .frame(width: model.size.width, height: model.size.height)
        .overlay { if phasedOut { phasedWord } }
        .rotationEffect(.degrees(model.tapped ? tile.tilt : 0))
        .accessibilityHidden(true)
    }

    // MARK: Around the card

    /// What you may do is light alone (bare cards add a hairline); what is done or chosen adds a bright rim.
    private var lit: (glow: Color, rim: Color?)? {
        switch model.mark {
        case .none: model.commander && !plain ? (InnStyle.hearth.opacity(0.8), nil) : nil
        case .playable, .ability: (Color(hex: 0xFFD65A), plain ? Color(hex: 0xFFE27A) : nil)
        case .payable: (Color(hex: 0xFFD65A), Color(hex: 0xFFE9AE))
        case .selected: (InnStyle.hearth, Color(hex: 0xFFE27A))
        case .target: (InnStyle.target, InnStyle.target)
        case .attacking: (InnStyle.attackLight(model.tint), InnStyle.attackRim)
        case .blocking: (Color(hex: 0xE9B352), Color(hex: 0xE9B352))
        }
    }

    @ViewBuilder private var light: some View {
        if let lit {
            let strong = model.mark == .attacking || model.mark == .target, may = model.mark == .playable || model.mark == .ability
            InnLight(outline: outline, size: model.size, kind: .glow(blur: (tile.slim ? 8 : 12) + (strong ? 3 : 0)), color: lit.glow)
            if let rim = lit.rim { InnLight(outline: outline, size: model.size, kind: .rim((may ? 1 : tile.slim ? 1.75 : 2.25) + (plain ? 1 : 0)), color: rim) }
        }
    }

    /// The edges of the cards behind the front one.
    private var behind: some View {
        ForEach(Array((1...min(2, model.count - 1)).reversed()), id: \.self) { index in
            Group {
                if model.isLand {
                    let shape = RoundedRectangle(cornerRadius: tile.landCorner, style: .continuous)
                    shape.fill(InnStyle.landBorder(model.tint)).overlay(shape.fill(Color(hex: InnStyle.shade, opacity: 0.2 + 0.14 * Double(index))))
                        .overlay(shape.strokeBorder(InnStyle.outline, lineWidth: 0.75))
                } else if plain {
                    bareBehind(index)
                } else {
                    Image(frameName).resizable()
                        .background(Color(hex: InnStyle.outlineInk).padding(tile.art))
                        .overlay(Color(hex: InnStyle.shade, opacity: 0.16 * Double(index)).padding(.top, model.size.height * 0.07))
                }
            }
            .offset(x: CGFloat(index) * tile.step.width, y: -CGFloat(index) * tile.step.height)
        }
    }

    // MARK: A framed card

    private var card: some View {
        let title = shownName
        return ZStack {
            picture(title)
            Image(frameName).resizable().colorMultiply(dimmed ? Color(white: 0.66) : .white)
        }
        .frame(width: model.size.width, height: model.size.height)
        .overlay(alignment: tile.slim ? .top : .bottom) { nameLines(title) }
        .overlay(alignment: .topLeading) { leftSigns(title) }
        .overlay(alignment: .topTrailing) { rightSigns(title) }
        .overlay(alignment: .bottom) { gems }
        .overlay(alignment: .topTrailing) { if piled, !tile.slim { countSign.offset(x: 6, y: model.size.height * 0.1) } }
        .overlay { if model.mark == .selected { tick } }
    }

    private func picture(_ title: Title) -> some View {
        let art = tile.art, size = CGSize(width: model.size.width - art.leading - art.trailing, height: model.size.height - art.top - art.bottom)
        return ZStack(alignment: tile.slim ? .top : .bottom) {
            Color(hex: InnStyle.outlineInk)
            // Slim frames carry the name on top: the art slides down a little, so faces stay clear of it.
            TavernArtCrop(card: model.card, zoneName: model.zoneName, copyTag: false)
                .frame(width: size.width, height: size.height)
                .offset(y: tile.slim ? 4 : 0)
                .saturation(model.sick ? 0.4 : dimmed ? 0.75 : 1)
            if dimmed || model.sick { Color.black.opacity(dimmed ? 0.4 : 0.22) }
            shade(title, height: size.height)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: model.size.width * 0.07, style: .continuous))
        .offset(y: (art.top - art.bottom) / 2)
    }

    private func shade(_ title: Title, height: CGFloat) -> some View {
        func dark(_ opacity: Double) -> Color { Color(hex: InnStyle.shade, opacity: opacity) }
        let words = CGFloat(title.lines.count) * InnInk.lineHeight(title.size)
        if tile.slim {
            return LinearGradient(stops: [.init(color: dark(0.92), location: 0), .init(color: dark(0.8), location: 0.48), .init(color: dark(0), location: 1)],
                                  startPoint: .top, endPoint: .bottom).frame(height: min(height, title.size * 2.5))
        }
        let foot = max(0, title.foot - tile.art.bottom), whole = min(height, foot + words + title.size * 1.3)
        return LinearGradient(stops: [.init(color: dark(model.stats == nil ? 0.8 : 0.35), location: 0), .init(color: dark(0.74), location: min(0.9, foot / whole)),
                                      .init(color: dark(0.7), location: min(0.95, (foot + words * 0.8) / whole)), .init(color: dark(0), location: 1)],
                              startPoint: .bottom, endPoint: .top).frame(height: whole)
    }

    // MARK: The name

    private struct Title { let lines: [String], size: CGFloat, foot: CGFloat }

    /// Slim: on top, one line. Full: low in the arch, above the gems, on two lines when it needs them.
    private var shownName: Title {
        let art = tile.art, room = model.size.width - art.leading - art.trailing - (tile.slim ? 3 : 10)
        let fitted = InnInk.name(model.name, legendary: model.card.card.typeLine.localizedCaseInsensitiveContains("legendary"), room: room, size: tile.name,
                                 twoLines: !tile.slim)
        let foot = model.stats == nil ? model.size.height * 0.107 : tile.gem * InnStyle.Tile.gemRatio - tile.gemDrop + 3
        return Title(lines: fitted.lines, size: fitted.size, foot: foot)
    }
    private func nameLines(_ title: Title) -> some View {
        InnInk(lines: title.lines, color: model.commander ? InnStyle.commanderName : InnStyle.name, face: .label, size: title.size, outline: 0.6)
            .padding(tile.slim ? .top : .bottom, tile.slim ? tile.art.top + title.size * 0.2 : title.foot + title.size * 0.22)
    }

    // MARK: Numbers

    @ViewBuilder private var gems: some View {
        HStack(spacing: 0) {
            switch model.stats {
            case .body(let power, let toughness, let hurt)?:
                InnGem(text: power, power: true, width: tile.gem)
                Spacer(minLength: 0)
                InnGem(text: toughness, power: false, color: hurt ? 0xFFD23C : InnStyle.numberInk, width: tile.gem)
            case .loyalty(let value)?, .defense(let value)?:
                Spacer(minLength: 0)
                InnGem(text: "\(value)", power: false, width: tile.gem)
            case nil: EmptyView()
            }
        }
        .padding(.horizontal, -tile.gemOut)
        .overlay(alignment: .bottom) { if model.mark == .blocking { InnShield(width: tile.slim ? 17 : tile.width * 0.28).offset(y: tile.slim ? -1 : 3) } }
        .frame(width: model.size.width)
        .offset(y: tile.gemDrop)
    }

    private var countSign: some View {
        InnSign(text: "×\(model.count)", kind: .count, height: tile.slim ? 17 : min(26, tile.width * 0.23), room: model.size.width * 0.72)
    }

    /// The height signs may use at a side: between the name and the gems, or between the arch and the name.
    private func open(_ title: Title) -> (top: CGFloat, height: CGFloat) {
        let height = model.size.height, gem = model.stats == nil ? 0 : tile.gem * InnStyle.Tile.gemRatio - tile.gemDrop
        if tile.slim {
            let top = tile.art.top + title.size * 1.25 + 1
            return (top, height - top - (model.stats == nil ? height * 0.05 : gem - 1))
        }
        let top = height * (piled ? 0.36 : 0.17)
        return (top, height - top - title.foot - CGFloat(title.lines.count) * InnInk.lineHeight(title.size) - 1)
    }

    /// Left: how many (on a slim card), just arrived, then what it can do.
    private func leftSigns(_ title: Title) -> some View {
        let open = open(title), count = piled && tile.slim, sick = model.sick
        let size = tile.slim ? 14 : min(18, max(15, tile.width * 0.165))
        let icons = model.keywords.filter { $0.iconType.uppercased() != "COMMANDER" }
        // The number of a full card stands on the right; the arch leaves the left side free.
        let top = tile.slim ? open.top : model.size.height * 0.17
        let free = open.height + open.top - top - (count ? 18 : 0) - (sick ? size + 1 : 0)
        let shown = icons.prefix(max(0, Int(free / (size + 1))))
        return VStack(alignment: .leading, spacing: 1) {
            if count { countSign.padding(.leading, -3) }
            if sick { hourglass(size) }
            ForEach(Array(shown.enumerated()), id: \.offset) { _, icon in
                keyword(icon, size)
            }
        }
        .padding(.leading, tile.slim ? 2 : tile.width * 0.075).padding(.top, top)
    }

    func hourglass(_ size: CGFloat) -> some View { disc(size) { Image("inn-hourglass").resizable() } }

    @ViewBuilder func keyword(_ icon: XmageCardIcon, _ size: CGFloat) -> some View {
        if icon.textBadge != nil {
            disc(size) { Image(sign: "person.2.fill").resizable().scaledToFit() }
        } else if let name = XmageCardIcon.assetName(for: icon.iconType), let image = UIImage(named: name) {
            disc(size) { Image(uiImage: image).renderingMode(.template).resizable().scaledToFit() }
        }
    }

    private func disc(_ size: CGFloat, @ViewBuilder _ picture: () -> some View) -> some View {
        picture().foregroundStyle(InnStyle.title)
            .padding(size * 0.17)
            .frame(width: size, height: size)
            .background(Circle().fill(Color(hex: 0x2A140B)))
            .overlay(Circle().strokeBorder(Color(hex: 0xD59A42), lineWidth: 0.9))
    }

    /// Right: its counters, just above the toughness, and whether it is a copy.
    private func rightSigns(_ title: Title) -> some View {
        let open = open(title), size: CGFloat = tile.slim ? 17 : min(24, tile.width * 0.215)
        return counterSigns(slots: max(1, Int(open.height / (size + 2))), size: size)
        .frame(height: max(open.height, size), alignment: tile.slim ? .top : .bottom)
        .padding(.trailing, tile.slim ? -1 : tile.width * 0.03).padding(.top, open.top)
    }

    func counterSigns(slots: Int, size: CGFloat) -> some View {
        let copy = model.card.tokenCopySourceName != nil, counters = model.counters, all = counters.count + (copy ? 1 : 0)
        // Counters first: a copy is told by its inspector too.
        let shown = all > slots ? counters.prefix(max(1, slots - 1)) : counters.prefix(slots)
        let hidden = all > slots && slots > 1 ? counters.count - shown.count : 0
        return VStack(alignment: .trailing, spacing: 2) {
            if copy, all <= slots { InnSign(text: String(localized: "Copy"), kind: .word, height: size * 0.85, room: model.size.width * 0.7) }
            ForEach(Array(shown.enumerated()), id: \.offset) { _, badge in counter(badge, size: size) }
            if hidden > 0 { InnSign(text: "+\(hidden)", kind: .word, height: size * 0.85, room: model.size.width * 0.5) }
        }
    }

    /// "+2" on green for two +1/+1 counters, "−1" on violet, any other its number on blue, with its word where there is room.
    private func counter(_ badge: CardCounterBadge, size: CGFloat) -> some View {
        let text: String, kind: InnSign.Kind
        switch badge.label {
        case "+1/+1": (text, kind) = ("+\(badge.count)", .plus)
        case "-1/-1": (text, kind) = ("−\(badge.count)", .minus)
        default:
            let word = ModernName.counter(badge.name)
            (text, kind) = (tile.slim ? "\(badge.count)" : badge.count > 1 ? "\(word) \(badge.count)" : word, .other)
        }
        return InnSign(text: text, kind: kind, height: size, room: model.size.width * (tile.slim ? 0.55 : 0.72))
    }

    // MARK: A land

    private var land: some View {
        let shape = RoundedRectangle(cornerRadius: tile.landCorner, style: .continuous), black = model.tint == .black
        return ZStack {
            Color(hex: InnStyle.outlineInk)
            TavernArtCrop(card: model.card, zoneName: model.zoneName, copyTag: false).frame(width: model.size.width, height: model.size.height)
            if dimmed { Color.black.opacity(0.46) }
            shape.inset(by: tile.landBorder).strokeBorder(Color(hex: 0x120A14, opacity: black ? 1 : 0.7), lineWidth: black ? 1.2 : 0.5)
            shape.strokeBorder(InnStyle.landBorder(model.tint), lineWidth: tile.landBorder)
            if dimmed { shape.strokeBorder(Color.black.opacity(0.16), lineWidth: tile.landBorder) }
        }
        .frame(width: model.size.width, height: model.size.height)
        .clipShape(shape)
        .overlay(shape.stroke(InnStyle.outline, lineWidth: 0.75))
        .overlay(alignment: strip.top ? .top : .bottom) { landSigns }
        .overlay { if model.mark == .selected { tick } }
    }

    /// The part of a land that looks out when the row in front covers the rest.
    private var strip: (height: CGFloat, top: Bool) {
        switch model.seen {
        case .whole: (model.size.height, false)
        case .foot(let height): (min(height, model.size.height), false)
        case .head(let height): (min(height, model.size.height), true)
        }
    }

    /// Its number in the right corner, a counter in the left.
    private var landSigns: some View {
        let edge = tile.landBorder + 2, most: CGFloat = model.size.width < 50 ? 16 : 22
        // A figure is about 0.7 of its size.
        let size = min(most, max(11.5, (strip.height - 2 * edge) * 1.35))
        return HStack(alignment: .bottom, spacing: 0) {
            if let badge = model.counters.first { counter(badge, size: min(18, max(13, strip.height - 2 * edge))) }
            Spacer(minLength: 0)
            if piled { InnInk("\(model.count)", size: size) }
        }
        .padding(.horizontal, edge + 1).padding(strip.top ? .top : .bottom, edge)
        .frame(width: model.size.width)
    }

    // MARK: Marks

    var tick: some View {
        let size = min(34, max(20, min(model.size.width * 0.32, strip.height * 0.8)))
        return Circle().fill(InnStyle.brass)
            .background(Circle().fill(InnStyle.outline).padding(-1.5))
            .overlay { Image(sign: "checkmark").font(.system(size: size * 0.52, weight: .black)).foregroundStyle(Color(hex: 0x3A1608)) }
            .frame(width: size, height: size)
            .offset(y: model.seen == .whole ? -model.size.height * 0.06 : (strip.top ? -1 : 1) * (model.size.height - strip.height) / 2)
    }

    private var phasedWord: some View {
        let word = String(localized: "Phased out")
        return InnInk(word, face: .label, size: InnInk.fitting(word, face: .label, size: max(11.5, tile.name), room: model.size.width - 4), outline: 1)
    }
}
