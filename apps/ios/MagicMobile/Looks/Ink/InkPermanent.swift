import SwiftUI

/// A permanent in Ink: the art fills a card cut by a blade, 4 wide to 5 high, with its name and its numbers lying over it.
/// A land is the same shape in the colour it makes, without a name.
struct InkPermanent: View {
    let model: LookPermanentModel
    @Environment(\.inkTint) private var deck

    private var width: CGFloat { model.size.width }
    private var height: CGFloat { model.size.height }
    private var small: Bool { width < InkStyle.smallCard }
    private var theirs: Bool { model.zoneName.hasPrefix("Opponent") }
    private var border: CGFloat { model.isLand ? 3 : small ? 2 : 2.5 }
    private var slab: InkSlab { model.isLand ? InkSlab(cut: 2, rise: 1) : InkSlab() }
    /// The height of a number on the card.
    private var number: CGFloat { min(34, max(19, width * 0.3)) }
    /// An attacker is turned too, but stays in full colour.
    private var dimmed: Bool { model.tapped && model.mark != .attacking }

    private var edge: UInt32 {
        if model.isLand { return InkStyle.land(model.tint) }
        switch model.mark {
        case .playable, .payable, .ability, .selected: return InkStyle.accent(deck)
        case .target: return InkStyle.bone
        case .attacking, .blocking: return InkStyle.accent(model.tint)
        case .none: return theirs ? InkStyle.cold : InkStyle.ink
        }
    }

    /// The light behind the card. What you could use shows by its edge alone, so a full board stays calm; a land's edge is
    /// taken, so its ability and what can pay need the light.
    private var light: UInt32? {
        switch model.mark {
        case .none, .playable: nil
        case .ability: model.isLand ? InkStyle.accent(deck) : nil
        case .payable, .selected: InkStyle.accent(deck)
        case .target: InkStyle.bone
        case .attacking, .blocking: InkStyle.accent(model.tint)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            InkHalo(color: InkStyle.ink, blur: 4).opacity(0.7).offset(x: 3, y: small ? 4 : 6)
            if let light { InkHalo(color: light) }
            if model.count > 1 { sheets }
            face
            details
        }
        .frame(width: width, height: height)
        .rotationEffect(.degrees(model.tapped ? 6 : 0))
        .modifier(InkSlant(slope: InkStyle.rowSlope))
        .accessibilityHidden(true)
    }

    /// The cards of a pile: two sheets behind the front one.
    private var sheets: some View {
        ForEach([2, 1], id: \.self) { sheet in
            let step = CGFloat(sheet)
            slab.fill(Color(hex: edge == InkStyle.ink ? 0x7D7785 : edge))
                .overlay(slab.fill(Color(hex: InkStyle.ink).opacity(0.28 + 0.17 * Double(sheet))))
                .offset(x: step * (small ? 3 : 4), y: -step * (small ? 1 : 3))
        }
    }

    // MARK: The card

    private var face: some View {
        let inkLine = model.isLand && model.tint == .black
        return ZStack(alignment: .top) {
            slab.fill(Color(hex: edge))
            if inkLine { slab.inset(by: border).fill(Color(hex: InkStyle.ink)) }
            ZStack(alignment: .top) {
                TavernArtCrop(card: model.card, zoneName: model.zoneName, copyTag: false)
                if dimmed { Color(hex: InkStyle.ink).opacity(model.isLand ? 0.58 : 0.42) }
                if model.sick { sleep }
                if !model.isLand {
                    let shade = Color(hex: InkStyle.ink)
                    LinearGradient(stops: [.init(color: shade, location: 0), .init(color: shade.opacity(0.82), location: 0.45), .init(color: shade.opacity(0), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: nameHeight * 1.75 + 4)
                }
            }
            .frame(width: width, height: height)
            .clipShape(slab.inset(by: border + (inkLine ? 1.2 : 0)))
            LookGilt(outline: slab, model: model)
            if !model.isLand { nameLine }
        }
    }

    /// Dots rise over a creature that can't attack yet and thin out before its name: an edge there read as a line across the card.
    private var sleep: some View {
        ZStack(alignment: .bottomLeading) {
            Color(hex: InkStyle.ink).opacity(0.4)
            Image("ink-halftone").resizable().foregroundStyle(Color(hex: InkStyle.ink))
                .frame(width: width * 4, height: height)
        }
        .frame(width: width, height: height, alignment: .bottomLeading)
        .clipped()
        .mask(LinearGradient(stops: [.init(color: .clear, location: nameHeight / height), .init(color: .black, location: 0.62)], startPoint: .top, endPoint: .bottom))
    }

    private var shownName: (text: String, size: CGFloat) {
        InkName.fitted(model.name, legend: model.card.card.typeLine.localizedCaseInsensitiveContains("legendary"),
                       room: width - 2 * border - 5, largest: width >= 100 ? 17 : small ? 13 : 14, least: InkStyle.leastName) { InkStyle.unit($0, .label) }
    }
    private var nameHeight: CGFloat { model.isLand ? 0 : (small ? 13 : width >= 100 ? 17 : 14) * 1.25 }

    private var nameLine: some View {
        let name = shownName
        return Text(name.text)
            .font(InkStyle.font(.label, name.size))
            .foregroundStyle(Color(hex: InkStyle.bone))
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(width: width - 2 * border - 3, height: nameHeight)
            .padding(.leading, 2).padding(.top, border + 2)
    }

    // MARK: What lies over it

    /// The part of the card that looks out, from the top. A full side's lands stand behind the row in front.
    private var strip: (top: CGFloat, height: CGFloat) {
        switch model.seen {
        case .whole: (0, height)
        case .foot(let shows): (height - min(shows, height), min(shows, height))
        case .head(let shows): (0, min(shows, height))
        }
    }

    /// Everything that must be read stands in the open part.
    private var details: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            keywordColumn
            chipColumn
            if model.count > 1 { countMark }
            if model.commander { crown }
            stateMark
            if let stats = model.stats { plate(stats) }
        }
        .frame(width: width, height: strip.height)
        .offset(y: strip.top)
        .allowsHitTesting(false)
    }

    /// Power and toughness, or loyalty and defense on bone, hanging over the lower right corner.
    private func plate(_ stats: LookPermanentModel.Stats) -> some View {
        let bone = Color(hex: InkStyle.bone), ink = Color(hex: InkStyle.ink)
        let words: Text, text: String, body: Bool
        switch stats {
        case .body(let power, let toughness, let hurt):
            text = "\(power)/\(toughness)"
            body = true
            words = Text(verbatim: "\(power)/") + Text(verbatim: toughness).foregroundColor(hurt ? Color(hex: InkStyle.destroy) : bone)
        case .loyalty(let value), .defense(let value):
            text = "\(value)"
            body = false
            words = Text(verbatim: text)
        }
        let plateWidth = min(width + 2, max(number * 1.1, InkStyle.unit(text, .display) * number + 12))
        return words
            .font(InkStyle.font(.display, number))
            .foregroundColor(body ? bone : ink)
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, 4)
            .frame(width: plateWidth, height: number * 1.2)
            .background(InkSlab(cut: 5, rise: 1).fill(body ? ink : bone))
            .frame(width: width, height: strip.height, alignment: .bottomTrailing)
            .offset(x: 2, y: 2)
    }

    /// How many stand here, in the corner away from the row that covers a land.
    private var countMark: some View {
        let size = model.isLand ? min(20, max(16, width * 0.32)) : model.count < 10 ? number - 2 : number - 4
        return InkOutlined(text: model.isLand ? "\(model.count)" : "×\(model.count)", size: size, edge: model.isLand ? 2 : 3)
            .frame(width: width, height: strip.height, alignment: headOnly ? .topLeading : .bottomLeading)
            .offset(x: model.isLand ? 2 : -1, y: headOnly ? 3 : model.isLand ? -2 : 1)
    }

    private var headOnly: Bool { if case .head = model.seen { true } else { false } }

    /// Above the card, or inside its corner on a small one.
    private var crown: some View {
        InkMark(kind: .crown, color: theirs ? InkStyle.cold : InkStyle.accent(deck), width: small ? 19 : 26)
            .frame(width: width, height: strip.height, alignment: small ? .bottomLeading : .top)
            .offset(x: small ? 5 : 0, y: small ? -5 : -17)
    }

    @ViewBuilder private var stateMark: some View {
        switch model.mark {
        case .attacking, .blocking:
            InkMark(kind: model.mark == .attacking ? .attack : .block, color: InkStyle.accent(model.tint), width: small ? 19 : 26)
                .frame(width: width, height: strip.height, alignment: .bottomLeading)
                .offset(x: 5, y: -5 - footer)
        case .selected:
            let size = min(max(26, width * 0.5), max(20, strip.height))
            Image("ink-mark-tick").resizable().foregroundStyle(Color(hex: InkStyle.accent(deck)))
                .frame(width: size, height: size * 81 / 78)
                .shadow(color: Color(hex: InkStyle.ink), radius: 1.5)
                .position(x: width * 0.5, y: strip.height * 0.52)
        default: EmptyView()
        }
    }

    /// What the lower left corner already holds.
    private var footer: CGFloat {
        if model.commander, small { return 17 }
        return model.count > 1 ? number * 1.1 : 0
    }

    private var top: CGFloat { model.isLand ? border + 2 : nameHeight + border + 4 }

    private var keywordColumn: some View {
        let icons = model.keywords.filter { !(model.commander && $0.iconType.uppercased() == "COMMANDER") }
        let size = BattlefieldAbilityBadgePlan.iconSize(for: width) + 4
        let marked = model.mark == .attacking || model.mark == .blocking
        let room = strip.height - top - footer - (marked ? (small ? 22 : 28) : 4)
        // A strip of a covered land has no room beside its number.
        let slots = max(model.seen == .whole ? 1 : 0, Int(room / (size + 1)))
        let shown = icons.count > slots ? max(0, slots - 1) : icons.count
        return VStack(spacing: 1) {
            ForEach(Array(icons.prefix(shown).enumerated()), id: \.offset) { _, icon in
                Group {
                    if icon.textBadge != nil {
                        Image(sign: "person.2.fill").resizable().scaledToFit()
                    } else if let image = icon.picture {
                        Image(uiImage: image).renderingMode(.template).resizable().scaledToFit()
                    }
                }
                .foregroundStyle(Color(hex: InkStyle.bone))
                .padding(2)
                .frame(width: size, height: size)
                .background(InkSlab(cut: 2, rise: 1).fill(Color(hex: InkStyle.ink)))
            }
            if slots > 0, icons.count > shown { chip("+\(icons.count - shown)", size: size) }
        }
        .offset(x: border + 1, y: top)
    }

    private var chips: [String] {
        (model.card.tokenCopySourceName == nil ? [] : [String(localized: "Copy")]) + model.counters.map(Self.words)
    }

    /// "+3/+3" for three +1/+1 counters, "2 CHARGE" for the rest.
    static func words(_ badge: CardCounterBadge) -> String {
        switch badge.label {
        case "+1/+1": "+\(badge.count)/+\(badge.count)"
        case "-1/-1": "-\(badge.count)/-\(badge.count)"
        default: "\(badge.count) \(badge.label)"
        }
    }

    private var chipColumn: some View {
        let line: CGFloat = small ? 15 : 18
        let slots = max(1, Int((strip.height - top - (model.stats == nil ? 4 : number * 1.2)) / (line + 1)))
        let shown = chips.count > slots ? max(0, slots - 1) : chips.count
        return VStack(alignment: .trailing, spacing: 1) {
            ForEach(Array(chips.prefix(shown).enumerated()), id: \.offset) { _, text in chip(text, size: line) }
            if chips.count > shown { chip("+\(chips.count - shown)", size: line) }
        }
        .frame(width: width * 0.66, alignment: .trailing)
        .offset(x: width * 0.34 - border, y: top)
    }

    private func chip(_ text: String, size: CGFloat) -> some View {
        Text(verbatim: text)
            .font(InkStyle.font(.label, max(InkStyle.leastName, size * 0.8)))
            .foregroundStyle(Color(hex: text.hasPrefix("-") ? InkStyle.destroy : InkStyle.bone))
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 4)
            .frame(height: size)
            .background(InkSlab(cut: 3, rise: 1).fill(Color(hex: InkStyle.ink)))
    }
}
