import SwiftUI

// Settings' head, a table to join, the top of a deck's page and a card in a list, as pages of one magazine (LookWorlds.swift).

/// A masthead: the page's name as large as it goes, over a heavy rule.
struct ModernPanelHead: View {
    let model: LookPanelHeadModel

    var body: some View {
        VStack(spacing: 5) {
            HStack(alignment: .center, spacing: 2) {
                LookPanelHeadButton(role: .back, model: model) { ModernIconFace(symbol: "chevron.left", lit: false) }.padding(.leading, -12)
                Text(model.title).font(ModernStyle.font(.serif(.heavy), size: 50)).tracking(-1.8).foregroundStyle(ModernStyle.accentFill(0xF2DCAE))
                    .lineLimit(1).minimumScaleFactor(0.44).frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                LookPanelHeadButton(role: .close, model: model) { ModernIconFace(symbol: "xmark", lit: false) }.padding(.trailing, -12)
            }
            ModernRuleHead()
        }
        .padding(.horizontal, 20).padding(.top, 4)
    }
}

/// An open table as a story on the page: its headline, who hosts it, and a byline with a place for every chair. A taken chair has a
/// name on a heavy rule; a free one is an empty line.
struct ModernTableTile: View {
    let model: LookTableTileModel
    @Environment(\.verticalSizeClass) private var tall

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { proxy in
                Text(model.title).font(ModernStyle.font(.serif(.heavy), size: 38)).tracking(-1.3).foregroundStyle(ModernStyle.ink)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    // Clear of the packs, which spread with the row (`picture`).
                    .frame(width: max(0, proxy.size.width - (model.draft ? proxy.size.width * 0.284 + 54 : 0)), height: 48, alignment: .leading)
            }
            .frame(height: 48)
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    if let waited = model.waited { Text(waited).font(.system(size: 14, weight: .semibold)).foregroundStyle(ArenaMenuStyle.gold) }
                    Text(([model.host] + model.mood).joined(separator: " · ")).font(.system(size: 15, weight: .semibold)).foregroundStyle(ModernStyle.ink)
                    if !model.leftOut.isEmpty { Text(model.leftOut.joined(separator: ", ")).font(.system(size: 14, weight: .medium)).foregroundStyle(Color(hex: 0xD0CABE)) }
                }
                .lineLimit(1).minimumScaleFactor(13 / 15)
                Spacer(minLength: 0)
                model.join
            }
            .frame(height: 62, alignment: .top)
            Spacer(minLength: 8)
            HStack(alignment: .top, spacing: 10) { ForEach(Array(model.seats.enumerated()), id: \.offset) { _, name in chair(name) } }
        }
        .shadow(color: .black.opacity(0.85), radius: 3, y: 1)
        .padding(.top, 10).padding(.bottom, 8)
        .frame(height: 180)
        .background(alignment: .topTrailing) { picture }
        .overlay(alignment: .top) { Rectangle().fill(ModernStyle.ink.opacity(0.34)).frame(height: 0.5) }
        .contentShape(Rectangle())
    }

    private func chair(_ name: String?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Rectangle().fill(name == nil ? ModernStyle.ink.opacity(0.4) : ArenaMenuStyle.gold).frame(height: name == nil ? 1 : 4).frame(height: 4, alignment: .bottom)
            Text(name.flatMap { $0.isEmpty ? nil : $0 } ?? (name == nil ? String(localized: "Open") : String(localized: "Player")))
                .font(ModernStyle.font(.serif(name == nil ? .regular : .bold), size: 16)).foregroundStyle(name == nil ? Color(hex: 0xB5AFA4) : ModernStyle.ink)
                .lineLimit(1).minimumScaleFactor(13 / 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The host's commander at the right, out to the page's edge, with no edge of its own. With the phone on its side two tables stand side by
    /// side, and a picture ends with its own.
    private var picture: some View {
        GeometryReader { proxy in
            let past: CGFloat = tall == .compact ? 0 : 20, out = max(past, 4), wide = proxy.size.width * 0.66 + out, high = proxy.size.height - 46
            Group {
                if model.draft {
                    ZStack {
                        pack(.graveyard, turn: -12, x: -wide * 0.17)
                        pack(.artifacts, turn: 12, x: wide * 0.17)
                        pack(.creatures, turn: 0, x: 0)
                    }
                    .frame(width: wide, height: high).offset(x: wide * 0.24, y: 16).clipped()
                } else {
                    ArenaArt(name: model.commander ?? "Command Tower", variant: .inspection, focus: 0.2).frame(width: wide, height: high)
                }
            }
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.5), location: 0.34), .init(color: .black.opacity(0.95), location: 0.72)], startPoint: .leading, endPoint: .trailing)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.45), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            }
            .offset(x: proxy.size.width + out - wide)
            // The last points of some pictures are the card's own frame.
            .frame(width: proxy.size.width + past, height: proxy.size.height, alignment: .topLeading).clipped()
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func pack(_ theme: PackDraft.Theme, turn: Double, x: CGFloat) -> some View {
        PackFace(look: .theme(theme), title: "").frame(width: 78, height: 78 * CGFloat(PackPouch.height / PackPouch.width)).rotationEffect(.degrees(turn)).offset(x: x, y: abs(x) * 0.14)
    }
}

/// The top of a deck's page is its cover: the commander in the light of their own picture, the face clear of the buttons above and of the
/// deck's name, which stands across the foot (`ModernDeckName`).
struct ModernDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize

    var body: some View {
        ModernCover(deck: LookDeckTileModel(name: "", commander: model.commander, colors: model.colors, art: model.art), width: size.width, height: size.height, above: 0,
                    head: min(78, size.height * 0.2), foot: 74)
    }
}

/// A card as a line of the contents: its picture in a strip that runs down the page's edge, its name, its cost once.
struct ModernCardRow: View {
    let model: LookCardRowModel

    var body: some View {
        HStack(spacing: 10) {
            ArenaArt(name: model.name, colors: model.colors, focus: 0.32, art: model.art).frame(width: 92, height: 58).clipped()
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
                .padding(.trailing, -14)
            if model.quantity > 1 {
                Text("\(model.quantity)").font(ModernStyle.font(.serif(.heavy), size: 27)).tracking(-0.8).monospacedDigit().foregroundStyle(ArenaMenuStyle.gold)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(model.name).font(ModernStyle.font(.serif(.bold), size: 19)).tracking(-0.35).lineLimit(model.note == nil ? 2 : 1).minimumScaleFactor(0.74)
                if let note = model.note { Text(note).font(.system(size: 14, weight: .semibold)).foregroundStyle(DeckStudioPalette.warning).lineLimit(1).minimumScaleFactor(0.85) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ShowcaseCost(cost: model.cost, size: 17).fixedSize()
            model.trailing
        }
        .foregroundStyle(ModernStyle.ink).frame(height: 58)
        .overlay(alignment: .bottom) { Rectangle().fill(ModernStyle.ink.opacity(0.2)).frame(height: 0.5) }
        .contentShape(Rectangle())
    }
}
