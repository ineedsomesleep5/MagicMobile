import SwiftUI
import UIKit

/// A permanent in Arcana: a tarot card. The art stands in an arched window in an ivory mount (foil for a commander), its name on the
/// ink-blue cap, its power in the corner tab. A land has no words: its border says what it makes.
struct ArcanaPermanent: View {
    let model: LookPermanentModel
    @Environment(\.displayScale) private var scale

    private var size: CGSize { model.size }
    private var tile: ArcanaStyle.Tile { .init(width: model.size.width, land: model.isLand) }
    private var piled: Bool { model.count > 1 }
    private var phasedOut: Bool { model.card.isPhasedOut }
    /// An attacker is turned too, but keeps its colours.
    private var dimmed: Bool { model.tapped && model.mark != .attacking }
    private var sick: Bool { model.sick && !model.isLand }
    private var mount: ArcanaArt.Mount { model.isLand ? .land(model.tint) : model.commander ? .foil : .ivory }

    var body: some View {
        ZStack {
            if !phasedOut {
                ModernHalo(corner: tile.corner, blur: tile.small ? 5 : 9, color: Color(hex: ArcanaStyle.shade, opacity: 0.75)).offset(x: tile.small ? 1.5 : 3, y: tile.small ? 2.5 : 4)
                light
            }
            if piled { behind }
            art
            Image(uiImage: ArcanaArt.mount(mount, size: size, tile: tile, scale: scale)).resizable()
            if dimmed { RoundedRectangle(cornerRadius: tile.corner).fill(Color(hex: ArcanaStyle.night, opacity: 0.24)) }
            LookGilt(outline: RoundedRectangle(cornerRadius: tile.corner), model: model)
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .top) { if !model.isLand { heading } }
        .overlay(alignment: .bottomTrailing) { if !model.isLand { stats } }
        .overlay(alignment: .bottomLeading) { if !model.isLand { marks } }
        .overlay { if model.isLand { landMarks } }
        .overlay { if phasedOut { phasedWord } }
        .rotationEffect(.degrees(model.tapped ? ArcanaStyle.tilt : 0))
        .accessibilityHidden(true)
    }

    // MARK: The card

    /// The art starts a little under the window's top, so faces stay clear of the name. Its square corners lie under the mount.
    private var art: some View {
        let inset = tile.border - 0.5, drop = model.isLand ? 0 : tile.name * 0.75
        return ZStack(alignment: .bottom) {
            Color(hex: ArcanaStyle.night)
            TavernArtCrop(card: model.card, zoneName: model.zoneName, copyTag: false)
                .frame(width: size.width - 2 * inset, height: size.height - 2 * inset - drop)
            // Only the picture dims: name and numbers stay as bright as before.
            if dimmed || sick { Color(hex: ArcanaStyle.night, opacity: dimmed ? 0.46 : 0.36) }
        }
        .frame(width: size.width - 2 * inset, height: size.height - 2 * inset)
    }

    /// Up to two mounts behind the front card of a pile.
    private var behind: some View {
        ForEach(Array((1...min(2, model.count - 1)).reversed()), id: \.self) { index in
            RoundedRectangle(cornerRadius: tile.corner)
                .fill(Color(hex: model.isLand ? ArcanaStyle.land(model.tint) : index == 1 ? 0xF1E8D6 : 0xE2D7C1))
                .overlay(RoundedRectangle(cornerRadius: tile.corner).strokeBorder(Color(hex: ArcanaStyle.ink, opacity: 0.6), lineWidth: 0.5))
                .offset(x: CGFloat(index) * tile.step, y: -CGFloat(index) * tile.step)
        }
    }

    // MARK: Light

    /// A ring and its glow. Gold says you may, ivory that you may choose it, coral that you did; in combat a card has its own light.
    private var shine: (color: UInt32, ring: CGFloat, glow: Double)? {
        switch model.mark {
        case .none: nil
        case .playable, .ability: (ArcanaStyle.foilGlow, 1.5, 0.75)
        case .payable: (ArcanaStyle.foilLight, 2, 0.9)
        case .target: (ArcanaStyle.ivory, 2.5, 0.7)
        case .selected: (ArcanaStyle.chosen, 2.5, 0.85)
        case .attacking, .blocking: (ArcanaStyle.light(model.tint), 2.5, 0.85)
        }
    }

    @ViewBuilder private var light: some View {
        if let shine {
            ModernHalo(corner: tile.corner, blur: tile.small ? 9 : 13, spread: shine.ring, color: Color(hex: shine.color, opacity: shine.glow))
            RoundedRectangle(cornerRadius: tile.corner + shine.ring).fill(Color(hex: shine.color)).padding(-shine.ring)
        }
    }

    // MARK: Name

    private var heading: some View {
        let room = size.width - 2 * tile.border - (tile.small ? 2 : 7)
        let legendary = model.card.card.typeLine.localizedCaseInsensitiveContains("legendary")
        let name = ModernName.short(model.name, legendary: legendary) { ArcanaArt.width($0, .name, tile.nameFloor) <= room }
        return VStack(spacing: tile.name * 0.5) {
            ArcanaWords(runs: [.init(text: name, color: model.commander ? ArcanaStyle.sunlight : ArcanaStyle.ivory)], face: .name,
                        size: ArcanaArt.fitting(name, .name, tile.name, room: room))
            if model.card.tokenCopySourceName != nil {
                ArcanaWords(runs: [.init(text: String(localized: "Copy"), color: ArcanaStyle.foilLight)], face: .name, size: max(11.5, tile.name * 0.86))
            }
        }
        .padding(.top, tile.border + tile.name * 0.58)
    }

    // MARK: Lower right

    private var statRuns: [ArcanaArt.Run] {
        switch model.stats {
        case .body(let power, let toughness, let hurt)?: [.init(text: power + "/"), .init(text: toughness, color: hurt ? ArcanaStyle.hurt : ArcanaStyle.ivory)]
        case .loyalty(let value)?: [.init(text: "\(value)", color: ArcanaStyle.sunlight)]
        case .defense(let value)?: [.init(text: "\(value)", color: ArcanaStyle.softMoon)]
        case nil: []
        }
    }

    /// Icons this build has no picture for are left out; a commander wears its sun already.
    private var keywords: [String] {
        let names: [String] = model.keywords.compactMap { icon in
            if icon.textBadge != nil { return "" }
            guard icon.iconType.uppercased() != "COMMANDER", let name = CardImageURL.xmageIconAssetName(for: icon.iconType), UIImage(named: name) != nil else { return nil }
            return name
        }
        return Array(names.prefix(tile.small ? 2 : 4))
    }

    private var stats: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if !keywords.isEmpty {
                Image(uiImage: ArcanaArt.keywords(keywords, size: tile.keyword, scale: scale)).padding(.trailing, 2).padding(.bottom, statRuns.isEmpty ? 2 : 0)
            }
            if !statRuns.isEmpty { Image(uiImage: ArcanaArt.tab(statRuns, tile: tile, scale: scale)) }
        }
        .padding(tile.border)
    }

    // MARK: Lower left

    private var countText: String { "×\(model.count)" }
    /// How far a pile's chip hangs over the card's corner.
    private var overhang: CGFloat { tile.small ? 2 : 4 }
    private var hasRow: Bool { piled || sick || model.commander }
    private var shownCounters: [CardCounterBadge] { Array(model.counters.prefix(tile.small && hasRow ? 1 : 2)) }

    /// Whether what stands lowest on the left would meet the tab: then it stands above it.
    private var raised: Bool {
        guard !statRuns.isEmpty else { return false }
        var left: CGFloat = 0
        if hasRow {
            let emblems = CGFloat((sick ? 1 : 0) + (model.commander ? 1 : 0))
            left = (piled ? ArcanaArt.chipWidth(countText, .paper, height: tile.count) - overhang : tile.small ? 0 : 3) + emblems * (tile.emblem + 2)
        } else if let lowest = shownCounters.last.map(coinage) {
            left = ArcanaArt.coinWidth(lowest.text, lowest.metal, height: lowest.height, room: size.width - 8) + 2
        }
        return left > 0 && left + ArcanaArt.tabWidth(statRuns.map(\.text).joined(), tile: tile) > size.width - 2 * tile.border
    }

    /// Counters over one row with the pile's number, the moon and the sun. A small card has no height for both above its tab: there
    /// they share the row.
    private var marks: some View {
        let one = tile.small && raised
        return VStack(alignment: .leading, spacing: tile.small ? 1 : 3) {
            if !one { ForEach(shownCounters, id: \.self) { coin($0) } }
            if hasRow || one {
                HStack(spacing: tile.small ? 1 : 2) {
                    if piled { Image(uiImage: ArcanaArt.chip(countText, .paper, height: tile.count, scale: scale)).padding(-ArcanaArt.edge) }
                    if sick { ArcanaEmblem(kind: .moon, size: tile.emblem) }
                    if model.commander { ArcanaEmblem(kind: .sun, size: tile.emblem) }
                    if one { ForEach(shownCounters, id: \.self) { coin($0) } }
                }
                .padding(.leading, piled ? -overhang : tile.small ? 1 : 3)
            }
        }
        .padding(.leading, hasRow || one ? 0 : 2)
        .padding(.bottom, raised ? tile.border + tile.tabHeight + 1 : piled ? -overhang : tile.small ? 4 : 6)
    }

    private func coinage(_ badge: CardCounterBadge) -> (text: String, metal: ArcanaArt.Metal, height: CGFloat) {
        if badge.label == "+1/+1" { return ("+\(badge.count)", .foil, tile.coin) }
        if badge.label == "-1/-1" { return ("−\(badge.count)", .silver, tile.coin) }
        let word = ModernName.counter(badge.name)
        return (tile.small ? "\(badge.count)" : badge.count > 1 ? "\(word) \(badge.count)" : word, .night, tile.coin * (tile.small ? 0.9 : 0.8))
    }
    private func coin(_ badge: CardCounterBadge) -> some View {
        let coin = coinage(badge)
        return Image(uiImage: ArcanaArt.coin(coin.text, coin.metal, height: coin.height, room: size.width - 8, scale: scale)).padding(-ArcanaArt.edge)
    }

    /// Lands: how many, at the left where the next land leaves them free, and in the strip that looks out when a row stands in front.
    private var landMarks: some View {
        let strip: (height: CGFloat, top: Bool) = switch model.seen {
        case .whole: (size.height, false)
        case .foot(let height): (min(height, size.height), false)
        case .head(let height): (min(height, size.height), true)
        }
        let height = min(tile.width < 50 ? 16 : 19, strip.height - 5)
        return HStack(alignment: .bottom, spacing: 3) {
            if piled { Image(uiImage: ArcanaArt.chip("\(model.count)", .night, height: height, scale: scale)).padding(-ArcanaArt.edge) }
            if let badge = model.counters.first { coin(badge) }
        }
        .padding(4)
        .frame(width: size.width, height: size.height, alignment: strip.top ? .topLeading : .bottomLeading)
    }

    private var phasedWord: some View {
        let word = String(localized: "Phased out")
        return ArcanaWords(runs: [.init(text: word)], face: .name, size: ArcanaArt.fitting(word, .name, max(11.5, tile.name), room: size.width - 4), outline: 3)
    }
}
