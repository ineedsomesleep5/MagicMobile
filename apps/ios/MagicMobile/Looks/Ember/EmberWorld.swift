import SwiftUI

// The head of a page over another, a table to join, the top of a deck's page and a card in a list (LookWorlds.swift).

/// A ribbon across the page with a coin at each end.
struct EmberPanelHead: View {
    let model: LookPanelHeadModel

    var body: some View {
        HStack(spacing: 2) {
            LookPanelHeadButton(role: .back, model: model) { EmberIconFace(symbol: "chevron.left", size: 42) }
            GeometryReader { proxy in
                EmberRibbon(text: model.title, size: CGSize(width: proxy.size.width - 10, height: 60), letters: 27).frame(width: proxy.size.width, height: proxy.size.height)
            }
            .frame(height: 60).padding(.leading, model.back == nil ? 50 : 0)
            .accessibilityElement(children: .ignore).accessibilityLabel(model.title).accessibilityAddTraits(.isHeader)
            LookPanelHeadButton(role: .close, model: model) { EmberIconFace(symbol: "xmark", size: 42) }
        }
        .padding(.horizontal, 10).padding(.top, 6)
    }
}

/// An open table: the host's plate with its commander, and an arch for every chair.
struct EmberTableTile: View {
    let model: LookTableTileModel

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            Group {
                if model.draft {
                    ZStack {
                        pack(.graveyard, turn: -13, x: -26)
                        pack(.artifacts, turn: 13, x: 26)
                        pack(.creatures, turn: 0, x: 0)
                    }
                } else {
                    EmberPageTile(name: model.host, commander: model.commander ?? "Command Tower", width: 116, gold: true, bare: true)
                }
            }
            .frame(width: 122, height: 146, alignment: .bottom)
            VStack(alignment: .leading, spacing: 8) {
                EmberLine(text: model.title, size: 22, edge: 0.12)
                VStack(alignment: .leading, spacing: 2) {
                    Text((model.mood.isEmpty ? [model.host] : model.mood).joined(separator: " · ")).font(EmberStyle.font(.label, 16, .heavy)).foregroundStyle(Color(hex: 0xFFE2A8))
                    if !model.leftOut.isEmpty { Text(model.leftOut.joined(separator: ", ")).font(EmberStyle.font(.label, 15, .bold)).foregroundStyle(Color(hex: 0xE0C6AC)) }
                }
                .lineLimit(1).minimumScaleFactor(13 / 16).emberEdge(0.7)
                HStack(alignment: .bottom, spacing: 7) {
                    ForEach(Array(model.seats.enumerated()), id: \.offset) { seat, name in
                        EmberSeat(initial: name.map { $0.isEmpty ? "?" : String($0.prefix(1)).uppercased() }, seat: seat, size: 34).frame(width: 34, height: 38)
                            .accessibilityElement(children: .ignore).accessibilityLabel(name.map { $0.isEmpty ? String(localized: "Player") : $0 } ?? String(localized: "Open"))
                    }
                }
                HStack(spacing: 8) {
                    model.join
                    if let waited = model.waited { Text(waited).font(EmberStyle.font(.label, 15, .bold)).foregroundStyle(Color(hex: 0xCFE8F5)).lineLimit(1).fixedSize() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 16).padding(.bottom, 6)
        .frame(minHeight: 176)
        .contentShape(Rectangle())
    }

    private func pack(_ theme: PackDraft.Theme, turn: Double, x: CGFloat) -> some View {
        PackFace(look: .theme(theme), title: "").frame(width: 68, height: 68 * CGFloat(PackPouch.height / PackPouch.width)).rotationEffect(.degrees(turn)).offset(x: x, y: abs(x) * 0.2).shadow(color: .black.opacity(0.6), radius: 5, y: 4)
    }
}

/// The commander before the fire; the hall sinks into the page's dark where the name stands.
struct EmberDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize

    var body: some View {
        let tall = size.width * 1848 / 854
        ZStack(alignment: .topLeading) {
            Image("ember-hall").resizable().frame(width: size.width, height: tall).offset(y: min(0, size.height * 0.66 - tall * 0.42))
                .frame(width: size.width, height: size.height, alignment: .top).clipped()
                .overlay(LinearGradient(colors: [Color(hex: 0x0A0610, opacity: 0.45), Color(hex: 0x0A0610, opacity: 0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.2)))
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 0.97)], startPoint: .top, endPoint: .bottom))
            EmberHero(commander: model.commander, colors: model.colors, size: size, foot: size.height * 0.74, high: size.height * 0.74 - 50, art: model.art)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.64), .init(color: .clear, location: 0.75)], startPoint: .top, endPoint: .bottom))
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// A card in a list: its small plate, its name, its cost once.
struct EmberCardRow: View {
    let model: LookCardRowModel

    var body: some View {
        HStack(spacing: 11) {
            EmberPageTile(name: "", commander: model.name, colors: model.colors, width: 45, art: model.art, bare: true, cuts: false).padding(.leading, 2)
            if model.quantity > 1 { EmberInk(text: "\(model.quantity)", size: 22, fill: .plain(0xFFD27A), edge: 0.11) }
            VStack(alignment: .leading, spacing: 1) {
                Text(model.name).font(EmberStyle.font(.title, 17)).foregroundStyle(EmberStyle.text).lineLimit(model.note == nil ? 2 : 1).minimumScaleFactor(0.77)
                if let note = model.note { Text(note).font(EmberStyle.font(.label, 15, .heavy)).foregroundStyle(DeckStudioPalette.warning).lineLimit(1).minimumScaleFactor(13 / 15) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ShowcaseCost(cost: model.cost, size: 19).fixedSize()
            model.trailing
        }
        .frame(height: 62).contentShape(Rectangle())
    }
}
