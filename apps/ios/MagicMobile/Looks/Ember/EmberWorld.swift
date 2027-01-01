import SwiftUI

// The head of a page over another, a table to join, the top of a deck's page and a card in a list (LookWorlds.swift).

struct EmberPanelHead: View {
    let model: LookPanelHeadModel

    var body: some View {
        HStack(spacing: 10) {
            LookPanelHeadButton(role: .back, model: model) { EmberIconFace(symbol: "chevron.left", size: 44) }
            GeometryReader { proxy in EmberHeadline(text: model.title, size: 38, room: proxy.size.width, lean: -2).frame(height: proxy.size.height) }
                .frame(height: 56).accessibilityElement(children: .ignore).accessibilityLabel(model.title).accessibilityAddTraits(.isHeader)
            LookPanelHeadButton(role: .close, model: model) { EmberIconFace(symbol: "xmark", size: 44) }
        }
        .padding(.leading, model.back == nil ? 20 : 10).padding(.trailing, 10).padding(.top, 8)
    }
}

/// An open table: the host's commander as a picture, what is played, and a plate for every chair.
struct EmberTableTile: View {
    let model: LookTableTileModel

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            if model.draft {
                ZStack {
                    pack(.graveyard, turn: -13, x: -24)
                    pack(.artifacts, turn: 13, x: 24)
                    pack(.creatures, turn: 0, x: 0)
                }
                .frame(width: 118, height: 134)
            } else {
                EmberArtPanel(commander: model.commander ?? "Command Tower", size: CGSize(width: 114, height: 130), slant: 12) { EmberPanelWords(title: model.host, size: 21, room: 96) }.frame(width: 118, height: 134)
            }
            VStack(alignment: .leading, spacing: 9) {
                GeometryReader { EmberLabel(text: model.title, size: 25, room: $0.size.width).frame(height: $0.size.height) }.frame(height: EmberLetters.width(EmberStyle.loud(model.title)) * 15 > 190 ? 42 : 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text((model.mood.isEmpty ? [model.host] : model.mood).joined(separator: " · ")).font(EmberStyle.font(.label, 18)).foregroundStyle(Color(hex: EmberStyle.gold))
                    if !model.leftOut.isEmpty { Text(model.leftOut.joined(separator: ", ")).font(EmberStyle.font(.label, 17, .medium)).foregroundStyle(Color(hex: EmberStyle.pale)) }
                }
                .lineLimit(1).minimumScaleFactor(14 / 18)
                HStack(spacing: 6) {
                    ForEach(Array(model.seats.enumerated()), id: \.offset) { seat, name in
                        EmberSeat(initial: name.map { $0.isEmpty ? "?" : String($0.prefix(1)).uppercased() }, seat: seat, size: 34).frame(width: 36, height: 32)
                            .accessibilityElement(children: .ignore).accessibilityLabel(name.map { $0.isEmpty ? String(localized: "Player") : $0 } ?? String(localized: "Open"))
                    }
                }
                HStack(spacing: 8) {
                    model.join.environment(\.emberStill, true)
                    if let waited = model.waited { Text(waited).font(EmberStyle.font(.label, 17, .medium)).foregroundStyle(Color(hex: EmberStyle.frost)).lineLimit(1).fixedSize() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 14)
        .frame(minHeight: 170)
        .contentShape(Rectangle())
    }

    private func pack(_ theme: PackDraft.Theme, turn: Double, x: CGFloat) -> some View {
        PackFace(look: .theme(theme), title: "").frame(width: 66, height: 66 * CGFloat(PackPouch.height / PackPouch.width)).rotationEffect(.degrees(turn)).offset(x: x, y: abs(x) * 0.2).shadow(color: .black.opacity(0.6), radius: 5, y: 4)
    }
}

/// The commander before the town; both sink into the page's dark where the name stands.
struct EmberDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize

    var body: some View {
        let words = CGRect(x: 0, y: size.height * 0.55, width: size.width, height: size.height * 0.45), bar = CGRect(x: 0, y: 0, width: size.width, height: min(104, size.height * 0.28))
        ZStack(alignment: .topLeading) {
            EmberNight(size: size, tall: 1.1).overlay(Color(hex: EmberStyle.ink, opacity: 0.3))
            EmberHero(commander: model.commander, colors: model.colors, scene: EmberScene(size: size, free: CGRect(x: 0, y: bar.maxY - 8, width: size.width, height: words.minY - bar.maxY + 4), words: [CGRect(x: 0, y: 0, width: size.width, height: bar.maxY - 8), words], foot: size.height * 0.78), art: model.art)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.54), .init(color: .black.opacity(0.25), location: 0.68), .init(color: .clear, location: 0.86)], startPoint: .top, endPoint: .bottom))
    }
}

/// A card in a list: its small picture, its name, its cost once.
struct EmberCardRow: View {
    let model: LookCardRowModel

    var body: some View {
        HStack(spacing: 12) {
            EmberArtPanel(commander: model.name, colors: model.colors, size: CGSize(width: 62, height: 46), slant: 7, art: model.art, line: 1.6).padding(.leading, 2)
            if model.quantity > 1 { EmberLine(text: "\(model.quantity)", size: 25, fill: .plain(EmberStyle.yellow)).fixedSize() }
            VStack(alignment: .leading, spacing: 1) {
                Text(model.name).font(EmberStyle.font(.label, 20)).foregroundStyle(EmberStyle.text).lineLimit(model.note == nil ? 2 : 1).minimumScaleFactor(0.75)
                if let note = model.note { Text(note).font(EmberStyle.font(.label, 17)).foregroundStyle(DeckStudioPalette.warning).lineLimit(1).minimumScaleFactor(14 / 17) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ShowcaseCost(cost: model.cost, size: 19).fixedSize()
            model.trailing
        }
        .frame(height: 62).contentShape(Rectangle())
    }
}
