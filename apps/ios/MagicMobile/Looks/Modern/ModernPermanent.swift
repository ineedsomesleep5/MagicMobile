import SwiftUI
import UIKit

/// A permanent in Modern: its art edge to edge, the name over a shade at the top, the numbers in the lower corners. A land has no
/// words at all: its border says what it makes.
struct ModernPermanent: View {
    let model: LookPermanentModel
    @Environment(\.modernDeck) private var deck

    private var tile: ModernStyle.Tile { .init(width: model.size.width, land: model.isLand) }
    private var phasedOut: Bool { model.card.isPhasedOut }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: tile.corner, style: .continuous) }
    private var piled: Bool { model.count > 1 }

    var body: some View {
        ZStack {
            if !phasedOut {
                ModernHalo(corner: tile.corner, blur: tile.shadowBlur, color: .black.opacity(tile.small ? 0.6 : 0.7)).offset(y: tile.small ? 1.5 : 3)
                glow
            }
            if piled { behind }
            face
            line
        }
        .frame(width: model.size.width, height: model.size.height)
        .overlay { if phasedOut { phasedWord } }
        .rotationEffect(.degrees(model.tapped ? tile.tilt : 0))
        .accessibilityHidden(true)
    }

    // MARK: The card

    private var face: some View {
        ZStack {
            ModernStyle.ground
            TavernArtCrop(card: model.card, zoneName: model.zoneName, copyTag: false)
                .frame(width: model.size.width, height: model.size.height)
                .offset(y: tile.artDrop)
                .saturation(model.sick && !model.isLand ? 0.45 : 1)
            // Tapped and just arrived dim the picture only: border, name and numbers stay as bright as before.
            if model.tapped || (model.sick && !model.isLand) { Color.black.opacity(model.tapped ? 0.48 : 0.18) }
            if model.isLand { landBorder } else { shades }
        }
        .frame(width: model.size.width, height: model.size.height)
        .clipShape(shape)
        .overlay { if !model.isLand { shape.strokeBorder(Color(hex: 0xFFFAF0, opacity: 0.42), lineWidth: 0.75) } }
        .overlay { LookGilt(outline: shape, model: model) }
        .overlay(alignment: .topLeading) { if !model.isLand { heading } }
        .overlay(alignment: .topTrailing) { if !model.isLand { counters } }
        .overlay(alignment: .bottomTrailing) { if model.isLand { landCount } else { stats } }
        .overlay(alignment: .bottomLeading) { if !model.isLand { marks } }
    }

    private var shades: some View {
        let top = min(tile.name * 2.3, model.size.height * 0.5)
        let foot = model.size.height * (keywords.isEmpty ? 0.34 : 0.5)
        return VStack(spacing: 0) {
            LinearGradient(stops: [.init(color: Color(hex: 0x06080B, opacity: 0.82), location: 0), .init(color: Color(hex: 0x06080B, opacity: 0.62), location: 0.45),
                                   .init(color: Color(hex: 0x06080B, opacity: 0), location: 1)], startPoint: .top, endPoint: .bottom).frame(height: top)
            Spacer(minLength: 0)
            if model.stats != nil || !keywords.isEmpty || piled {
                LinearGradient(colors: [Color(hex: 0x040508, opacity: 0), Color(hex: 0x040508, opacity: 0.66)], startPoint: .top, endPoint: .bottom).frame(height: foot)
            }
        }
    }

    private var landBorder: some View {
        let black = model.tint == .black
        return ZStack {
            shape.inset(by: tile.landBorder).strokeBorder(Color(hex: 0x050509, opacity: black ? 0.95 : 0.55), lineWidth: black ? 1.25 : 0.5)
            shape.strokeBorder(ModernStyle.landBorder(model.tint), lineWidth: tile.landBorder)
        }
    }

    // MARK: Words and numbers

    private var heading: some View {
        let room = model.size.width - 9
        let legendary = model.card.card.typeLine.localizedCaseInsensitiveContains("legendary")
        let name = ModernName.short(model.name, legendary: legendary) { ModernInk.width($0, face: .name, size: tile.nameFloor) <= room }
        return VStack(alignment: .leading, spacing: tile.name * 0.42) {
            ModernInk([.init(text: name, color: 0xFFFBF2)], face: .name, size: ModernInk.fitting(name, face: .name, size: tile.name, room: room), outline: 0.5)
            if model.card.tokenCopySourceName != nil {
                ModernInk([.init(text: String(localized: "Copy"), color: ModernStyle.goldInk)], face: .name, size: max(11.5, tile.name * 0.85), outline: 0.75)
            }
        }
        .padding(.leading, 5).padding(.top, tile.name * 0.36)
    }

    private var statRuns: [ModernInk.Run] {
        switch model.stats {
        case .body(let power, let toughness, let hurt)?:
            [.init(text: power + "/"), .init(text: toughness, color: hurt ? ModernStyle.danger : ModernStyle.numberInk)]
        case .loyalty(let value)?: [.init(text: "\(value)", color: 0xD9CCFF)]
        case .defense(let value)?: [.init(text: "\(value)", color: 0xFFC9A8)]
        case nil: []
        }
    }
    private var statText: String { statRuns.map(\.text).joined() }
    /// Power, toughness and the pile's number share the foot only while both are short: "×3 1/1", but "×14" over "1/1".
    private var raised: Bool { piled && statText.count + "\(model.count)".count > 4 }

    private var stats: some View {
        VStack(alignment: .trailing, spacing: tile.keyword * 0.3) {
            if !keywords.isEmpty {
                HStack(spacing: tile.keyword * 0.2) { ForEach(keywords, id: \.self) { keyword($0) } }
            }
            if model.stats != nil {
                ModernInk(statRuns, size: ModernInk.fitting(statText, size: tile.number, room: model.size.width - 7))
            }
        }
        .padding(.trailing, 4).padding(.bottom, tile.numberFoot)
    }

    /// Lower left: just arrived, the commander's crown, how many.
    private var marks: some View {
        VStack(alignment: .leading, spacing: 3) {
            if model.sick {
                Image("modern-just-arrived").resizable().frame(width: tile.small ? 14 : 18, height: tile.small ? 14 : 18).foregroundStyle(ModernStyle.ink)
            }
            if model.commander { ModernCrown(size: tile.width * 0.23) }
            if piled {
                ModernInk([.init(text: "×\(model.count)", color: ModernStyle.accent(deck))], size: tile.number - 1)
                    .padding(.bottom, raised ? tile.number : 0)
            }
        }
        .padding(.leading, 4).padding(.bottom, tile.numberFoot)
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
            let size = min(tile.landNumber, max(11.5, (strip.height - tile.landBorder - 3) * 1.4))
            ModernInk([.init(text: "\(model.count)")], size: size)
                .padding(.trailing, tile.landBorder + 3)
                .padding(strip.top ? .top : .bottom, tile.landBorder)
                .frame(height: strip.height)
                .frame(height: model.size.height, alignment: strip.top ? .top : .bottom)
        }
    }

    // MARK: Counters and keywords

    private var counters: some View {
        VStack(alignment: .trailing, spacing: 3) {
            ForEach(model.counters.prefix(tile.small ? 2 : 3), id: \.self) { ModernCounter(badge: $0, size: tile.counter, worded: !tile.small, room: model.size.width - 8) }
        }
        .padding(.trailing, 4).padding(.top, tile.name * 1.5)
    }

    private var keywords: [XmageCardIcon] {
        guard !model.isLand else { return [] }
        let icons = model.keywords.filter { $0.iconType.uppercased() != "COMMANDER" }
        return Array(icons.prefix(tile.small ? (raised ? 1 : 2) : 4))
    }

    @ViewBuilder private func keyword(_ icon: XmageCardIcon) -> some View {
        if icon.textBadge != nil {
            Image(sign: "person.2.fill").font(.system(size: tile.keyword * 0.72, weight: .bold)).foregroundStyle(ModernStyle.ink)
                .frame(height: tile.keyword)
        } else if let name = CardImageURL.xmageIconAssetName(for: icon.iconType), let image = UIImage(named: name) {
            Image(uiImage: image).renderingMode(.template).resizable().scaledToFit().foregroundStyle(ModernStyle.ink)
                .frame(width: tile.keyword, height: tile.keyword)
        }
    }

    private var phasedWord: some View {
        let word = String(localized: "Phased out")
        return ModernInk([.init(text: word)], face: .name, size: ModernInk.fitting(word, face: .name, size: max(11.5, tile.name), room: model.size.width - 4))
    }

    // MARK: Around the card

    /// Two cards stand behind the front one of a pile.
    private var behind: some View {
        ForEach([2, 1], id: \.self) { index in
            shape.fill(Color(hex: 0x15191F))
                .overlay(shape.strokeBorder(model.isLand ? ModernStyle.landBorder(model.tint).opacity(0.7) : Color(hex: 0xFFFAF0, opacity: 0.42), lineWidth: model.isLand ? 1.5 : 0.75))
                .offset(x: CGFloat(index) * tile.step, y: -CGFloat(index) * tile.step)
        }
    }

    /// What you may do is light alone; what is done or chosen adds a line.
    private var light: (color: Color, strength: Double, line: CGFloat)? {
        switch model.mark {
        case .none: nil
        case .playable: (ModernStyle.cardLight(model.tint), model.isLand ? 0.55 : 0.95, 0)
        case .ability: (ModernStyle.gold, 0.9, 0)
        case .payable: (ModernStyle.gold, 0.8, 1.5)
        case .selected: (Color(hex: ModernStyle.accent(deck)), 0.75, 2.5)
        case .target: (ModernStyle.target, 0.6, 2.5)
        case .attacking: (ModernStyle.cardLight(model.tint), 0.69, 2)
        case .blocking: (ModernStyle.blocker, 0.55, 2.5)
        }
    }

    @ViewBuilder private var glow: some View {
        if let light { ModernHalo(corner: tile.corner, blur: tile.glowBlur, spread: tile.small ? 2 : 4, color: light.color.opacity(light.strength)) }
    }

    @ViewBuilder private var line: some View {
        if let light, light.line > 0, !phasedOut {
            RoundedRectangle(cornerRadius: tile.corner + light.line, style: .continuous).strokeBorder(light.color, lineWidth: light.line).padding(-light.line)
        }
    }
}

/// The one mark of a commander.
struct ModernCrown: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            Image("modern-crown").resizable().foregroundStyle(Color(hex: 0x0A0B0E)).scaleEffect(1.2)
            Image("modern-crown").resizable().foregroundStyle(ModernStyle.gold)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Counters: light for +1/+1, dark with a violet line for -1/-1, a gold line for any other, with its word where there is room.
private struct ModernCounter: View {
    let badge: CardCounterBadge
    let size: CGFloat
    let worded: Bool
    let room: CGFloat

    var body: some View {
        let plus = badge.label == "+1/+1", minus = badge.label == "-1/-1", named = !plus && !minus
        let word = ModernName.counter(badge.name)
        let text = !named || !worded ? "\(badge.count)" : badge.count > 1 ? "\(word) \(badge.count)" : word
        ModernInk([.init(text: text, color: plus ? 0x14171C : minus ? 0xE9DCFF : 0xFFF6E8)],
                  size: ModernInk.fitting(text, size: size * 0.62, room: room - size * 0.5), outline: 0)
            .padding(.horizontal, size * 0.25)
            .frame(minWidth: size, minHeight: size)
            .background(Capsule().fill(Color(hex: plus ? 0xFFF6E8 : minus ? 0x1A1420 : 0x12161D)))
            .overlay(Capsule().strokeBorder(plus ? Color(hex: 0x14171C) : minus ? Color(hex: 0xA48FC9) : ModernStyle.gold, lineWidth: 1.5))
    }
}
