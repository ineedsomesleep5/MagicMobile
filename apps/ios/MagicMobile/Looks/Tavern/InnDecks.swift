import SwiftUI

/// Your decks in the inn's oak cabinet. The open deck stands on the counter in the lantern's light with its lid up; the others wait
/// on the shelves under it, three to a shelf, their names on the shelf's edge.
struct InnDecksPage: View {
    let model: LookDecksModel
    let size: CGSize
    @Environment(\.magicReduceMotion) private var reduceMotion
    /// Which way the last swipe went.
    @State private var way = 1

    private var k: CGFloat { size.width / 390 }
    /// Where the first shelf would not show whole, the moulding over the lantern goes.
    private var lift: CGFloat { max(0, min(30, 148 + (338 * k + InnShelf.tall * k) + 12 - size.height)) }
    private struct Row: Identifiable { let id: String; let decks: [LookDeck] }

    var body: some View {
        let groups = model.groups.map { group in
            (title: group.title, count: group.decks.count, rows: stride(from: 0, to: group.decks.count, by: 3).map { at in
                Row(id: group.id + group.decks[at].id, decks: Array(group.decks[at..<min(at + 3, group.decks.count)]))
            })
        }
        let used = groups.reduce(0) { $0 + CGFloat($1.rows.count) * InnShelf.tall * k + ($1.title == nil ? 0 : 40 * k) }
        VStack(spacing: 0) {
            controls
            ScrollViewReader { reader in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        counter.id("inn.counter")
                        if model.edit != nil || model.play != nil { deeds }
                        if !model.filters.isEmpty { filters }
                        model.notice.frame(maxWidth: .infinity).padding(.horizontal, 26 * k).background { InnStyle.night }
                        ForEach(groups.indices, id: \.self) { at in
                            if let title = groups[at].title { InnBeam(title: title, count: groups[at].count, zoom: k) }
                            ForEach(groups[at].rows) { row in InnShelf(decks: row.decks, model: model, zoom: k) }
                        }
                        // The cabinet goes on down to the floor.
                        ForEach(0..<max(0, Int(((size.height - 440 * k - used) / (InnShelf.tall * k)).rounded(.up))), id: \.self) { _ in InnShelf(decks: [], model: model, zoom: k) }
                    }
                }
                .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
                .onChange(of: model.open?.id) {
                    // The box you took from a shelf is on the counter now.
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { reader.scrollTo("inn.counter", anchor: .top) }
                }
            }
        }
        .foregroundStyle(InnStyle.ink)
    }

    // MARK: Over the cabinet

    private var controls: some View {
        HStack(spacing: 8) {
            if let search = model.search { search } else {
                Text(model.title).font(InnStyle.font(.title, 28)).lineLimit(1).minimumScaleFactor(0.7).innOnWood().accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            model.narrow
            model.importDeck
            model.newDeck.fixedSize()
            model.close
        }
        .padding(.horizontal, 14).frame(height: 48)
    }

    // MARK: The counter

    private var counter: some View {
        let height = 298 * k - lift
        return ZStack(alignment: .topLeading) {
            Image("inn-niche").resizable().frame(width: 390 * k, height: 298 * k).offset(y: -lift).frame(height: height, alignment: .top).clipped().accessibilityHidden(true)
            if let open = model.open {
                LookDeckButton(deck: open, model: model) {
                    InnCaseView(kind: .open, commander: open.tile.commander, colors: open.tile.colors, art: open.tile.art, width: 134 * k)
                }
                .id(open.id).transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(x: 60 * k * CGFloat(way)).combined(with: .opacity), removal: .offset(x: -60 * k * CGFloat(way)).combined(with: .opacity)))
                .offset(x: 27 * k, y: height - 34 * k - 134 * k * InnCase.Kind.open.tall)
                words(open.tile)
                    .frame(width: 190 * k, height: height - (model.tools == nil ? 44 : 24) * k - (118 * k - lift), alignment: .bottomLeading)
                    .offset(x: 174 * k, y: 118 * k - lift)
            }
        }
        .frame(width: 390 * k, height: height, alignment: .topLeading).contentShape(Rectangle())
        // A swipe along the counter takes the next box from the shelf.
        .highPriorityGesture(DragGesture(minimumDistance: 24).onEnded { drag in
            let across = drag.translation.width
            if abs(across) > 44, abs(across) > abs(drag.translation.height) * 1.4 { swipe(across < 0 ? 1 : -1) }
        }, including: model.turn == nil ? .subviews : .all)
    }

    private func swipe(_ step: Int) {
        let decks = model.groups.flatMap(\.decks)
        guard let turn = model.turn, decks.count > 1, let at = decks.firstIndex(where: \.open) else { return }
        way = step
        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.86)) { turn(decks[(at + step + decks.count) % decks.count]) }
    }

    private func words(_ deck: LookDeckTileModel) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let tag = deck.tag { Text(tag).font(InnStyle.label(14, .heavy)).foregroundStyle(InnStyle.picked) }
            Text(deck.name).font(InnStyle.font(.title, 25)).foregroundStyle(Color(hex: 0xFFEFD2)).lineLimit(2).minimumScaleFactor(0.6).lineSpacing(-2)
            if let detail = deck.detail { Text(detail).font(InnStyle.label(14, .semibold)).lineLimit(1).minimumScaleFactor(13.0 / 14) }
            HStack(spacing: 7) {
                if !deck.colors.isEmpty { ArenaPips(colors: deck.colors, size: 16) }
                if let bracket = deck.bracket { Text(bracket.name).font(InnStyle.label(14, .heavy)).foregroundStyle(InnStyle.picked).lineLimit(1).fixedSize() }
            }
            .padding(.top, 2)
            if let tools = model.tools { tools.frame(height: 44).padding(.top, 2) }
        }
        .innOnWood()
    }

    /// What you do with the open deck, on the counter's front.
    private var deeds: some View {
        HStack(spacing: 12) { model.edit; model.play }
            .frame(height: 46).padding(.horizontal, 24 * k).frame(width: 390 * k, height: 54)
            .background { InnPlank(dark: 0.35) }
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 18) { ForEach(model.filters) { option in LookOptionButton(option: option) { LookWord(title: option.title, on: option.on, size: 16).fixedSize() } } }
                .padding(.horizontal, 20).frame(minWidth: 390 * k)
        }
        .scrollIndicators(.hidden).frame(height: 44).background { InnPlank(dark: 0.62) }
    }
}

/// A planed oak board as wide as the cabinet.
struct InnPlank: View {
    var dark = 0.0

    var body: some View {
        Image("inn-oak").resizable()
            .overlay { InnStyle.night.opacity(dark) }
            .overlay(alignment: .top) { Color(hex: 0xE09A4E, opacity: 0.34).frame(height: 1) }
            .overlay(alignment: .bottom) { Color.black.opacity(0.7).frame(height: 1.5) }
            .accessibilityHidden(true)
    }
}

/// The carved beam over a group of shelves, the group's name cut into it and laid with gold.
struct InnBeam: View {
    let title: String
    let count: Int
    let zoom: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(InnStyle.font(.title, 21)).foregroundStyle(InnStyle.gilt).lineLimit(1).minimumScaleFactor(0.7)
            Text("\(count)").font(InnStyle.label(16, .heavy)).monospacedDigit().foregroundStyle(InnStyle.ink)
        }
        .shadow(color: .black.opacity(0.95), radius: 1, y: -1).shadow(color: .black.opacity(0.7), radius: 2.5, y: 1)
        .padding(.horizontal, 80 * zoom).frame(width: 390 * zoom, height: 40 * zoom)
        .background { Image("inn-beam").resizable().accessibilityHidden(true) }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

/// One shelf with up to three boxes. The deck that stands on the counter has left its place empty.
struct InnShelf: View {
    static let tall: CGFloat = 197.33
    let decks: [LookDeck]
    let model: LookDecksModel
    let zoom: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(decks) { deck in
                let tile = deck.tile
                if deck.open {
                    place(tile, away: true).accessibilityHidden(true)
                } else {
                    LookDeckButton(deck: deck, model: model) { place(tile, away: false) }
                }
            }
        }
        .padding(.horizontal, 20 * zoom)
        .frame(width: 390 * zoom, height: Self.tall * zoom, alignment: .topLeading)
        .background(alignment: .bottom) { Image("inn-bay").resizable().frame(height: 205.33 * zoom).accessibilityHidden(true) }.clipped()
    }

    private func place(_ deck: LookDeckTileModel, away: Bool) -> some View {
        let wide = 99 * zoom, tall = wide * InnCase.Kind.closed.tall
        return VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                if away {
                    // The print it left in the dust.
                    Ellipse().fill(Color.black.opacity(0.42)).frame(width: wide, height: 13 * zoom).offset(y: 3 * zoom)
                } else {
                    InnCaseView(kind: .closed, commander: deck.commander, colors: deck.colors, art: deck.art, width: wide)
                        .overlay(alignment: .top) { if let tag = deck.tag { InnTag(word: tag).offset(y: -3 * zoom) } }
                }
            }
            .frame(width: 116 * zoom, height: tall, alignment: .bottom).padding(.top, 129 * zoom - tall)
            VStack(spacing: 1) {
                Text(deck.name).font(InnStyle.label(14, .heavy)).foregroundStyle(away ? InnStyle.picked : Color(hex: 0xFFEBCB)).multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.84).lineSpacing(-2.5)
                if !deck.colors.isEmpty { ArenaPips(colors: deck.colors, size: 13.5) }
            }
            .innOnWood().padding(.horizontal, 6).frame(width: 116 * zoom, height: 56 * zoom).padding(.top, 9 * zoom)
        }
    }
}

/// A parchment label tied to a box.
struct InnTag: View {
    let word: String

    var body: some View {
        Text(word).font(InnStyle.label(13, .heavy)).foregroundStyle(Color(hex: 0x3A1608)).lineLimit(1).fixedSize()
            .padding(.horizontal, 9).frame(height: 22)
            .background {
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(LinearGradient(colors: [Color(hex: 0xFFF0CC), Color(hex: 0xDDB97C)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.7), radius: 2, y: 2)
            }
            .rotationEffect(.degrees(-3))
    }
}
