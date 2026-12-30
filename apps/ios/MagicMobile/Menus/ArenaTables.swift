import SwiftUI

/// The Tables tab's left side (web TableLobby): who is online, then every public table and draft room with a seat open, on
/// its host's commander art, with what it asks for (its brackets, its mood, its house rules), who sits there, and Join.
/// Joining plays the deck chosen in the blade; when that deck doesn't fit the table, Join offers the decks that do.
/// Draft rooms show only when Draft is available.
struct ArenaTableLobby: View {
    let model: ArenaPlayPanelModel
    let compact: Bool
    @State private var filter = TableFilter()
    /// The table a deck is being picked for.
    @State private var picking: PublicTable?

    private var open: [PublicTable] {
        (model.lobby?.tables ?? []).filter { model.draftReady || $0.listing.kind != .draft }
    }
    private var tables: [PublicTable] { open.filter { filter.shows($0, deck: model.tableDeck) } }

    var body: some View {
        if let picking {
            ArenaTableDeckPicker(model: model, table: picking, compact: compact) { self.picking = nil }
        } else {
            lobby
        }
    }

    private var lobby: some View {
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 0) {
                header
                if !open.isEmpty || filter != TableFilter() { filters }
                if tables.isEmpty { empty } else { grid(width: proxy.size.width) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tables.lobby")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "Open Tables")).font(ArenaMenuStyle.font(compact ? 22 : 24, .bold)).foregroundStyle(ArenaMenuStyle.text)
                    .shadow(color: .black, radius: 2)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 14) {
                    if let lobby = model.lobby {
                        HStack(spacing: 6) {
                            Circle().fill(Color(hex: 0x6FD27A)).frame(width: 7, height: 7).shadow(color: Color(hex: 0x6FD27A).opacity(0.8), radius: 3)
                            Text(String(localized: "\(lobby.online) online")).font(ArenaMenuStyle.font(12.5, .semibold))
                                .foregroundStyle(Color.white.opacity(0.78)).lineLimit(1).fixedSize()
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("tables.online")
                    }
                    if let bracket = model.deckBracket {
                        Button(action: model.explainBracket) {
                            HStack(spacing: 4) {
                                Text(bracket.title).font(ArenaMenuStyle.font(12.5, .semibold)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1)
                                Image(systemName: "info.circle").font(.system(size: 11, weight: .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                            }
                            .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(BrandPressStyle())
                        .accessibilityLabel(String(localized: "Your deck: \(bracket.title). Bracket details"))
                        .accessibilityIdentifier("tables.deck.bracket")
                    }
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            ArenaCloseButton(identifier: "lobby.back", action: model.close)
        }
        .padding(.leading, compact ? 16 : 24)
        .padding(.trailing, compact ? 8 : 12)
        .padding(.top, compact ? 10 : 12)
    }

    // MARK: Filters

    /// Words in a row, the lit one underlined: All, the tables your deck fits, then only what the open tables offer.
    private var filters: some View {
        let kinds = Set(open.map(\.listing.kind))
        let tags = TableTag.allCases.filter { tag in open.contains { $0.listing.tags.contains(tag) } || filter.tag == tag }
        return ScrollView(.horizontal) {
            HStack(spacing: 18) {
                word(String(localized: "All"), on: filter == TableFilter(), identifier: "all") { filter = TableFilter() }
                word(String(localized: "Fits my deck"), on: filter.fitsDeck, identifier: "fits") { filter.fitsDeck.toggle() }
                if kinds.count > 1 || filter.kind != nil {
                    word(String(localized: "Games"), on: filter.kind == .game, identifier: "game") { filter.kind = filter.kind == .game ? nil : .game }
                    word(String(localized: "Drafts"), on: filter.kind == .draft, identifier: "draft") { filter.kind = filter.kind == .draft ? nil : .draft }
                }
                ForEach(tags) { tag in
                    word(tag.title, on: filter.tag == tag, identifier: tag.rawValue) { filter.tag = filter.tag == tag ? nil : tag }
                }
            }
            .padding(.horizontal, compact ? 16 : 24)
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tables.filters")
    }

    private func word(_ title: String, on: Bool, identifier: String, _ action: @escaping () -> Void) -> some View {
        Button {
            GameAudio.shared.play(.uiTap)
            action()
        } label: {
            Text(title).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(on ? Color.white : ArenaMenuStyle.dim)
                .lineLimit(1).fixedSize()
                .padding(.bottom, 5)
                .overlay(alignment: .bottom) { Capsule().fill(on ? ArenaMenuStyle.ember : .clear).frame(height: 2.5) }
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("tables.filter.\(identifier)")
    }

    // MARK: Tables

    private func grid(width: CGFloat) -> some View {
        let gap: CGFloat = compact ? 10 : 14
        let inset: CGFloat = compact ? 12 : 24
        let columns = max(1, Int((width - inset * 2 + gap) / (270 + gap)))
        return ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap, alignment: .top), count: columns), spacing: gap) {
                ForEach(tables) { table in
                    let refusal = table.listing.refusal(model.tableDeck)
                    ArenaLobbyTable(table: table, fits: table.listing.kind == .draft || refusal == nil) {
                        if table.listing.kind == .draft || refusal == nil { model.joinPublic(table) } else { picking = table }
                    }
                }
            }
            .padding(.horizontal, inset)
            .padding(.top, 4)
            .padding(.bottom, compact ? 20 : 24)
        }
        .scrollIndicators(.hidden)
        .mask(ArenaScrollFade(depth: 24))
        .accessibilityIdentifier("tables.list")
    }

    private var empty: some View {
        let filtered = !open.isEmpty
        return VStack(spacing: 10) {
            ArenaEmblem(symbol: "globe", size: 30)
            Text(filtered ? String(localized: "No tables like that") : String(localized: "No open tables"))
                .font(ArenaMenuStyle.font(17, .bold)).foregroundStyle(ArenaMenuStyle.text)
            // Nobody waits alone: a host plays the AI until someone sits down (RelayTablePanel).
            if !filtered {
                Text(String(localized: "Host one and play the AI until someone sits down."))
                    .font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, compact ? 0 : 40)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tables.empty")
    }
}

/// One public table on its host's commander: what it takes, whose it is and its mood, the seats, and Join.
struct ArenaLobbyTable: View {
    let table: PublicTable
    let fits: Bool
    let join: () -> Void

    private var title: String {
        if table.listing.kind == .draft { return String(localized: "Commander Draft") }
        if let brackets = table.listing.brackets { return brackets.title }
        if table.listing.tags.contains(.precons) { return TableTag.precons.title }
        return table.listing.bracket.flatMap(CommanderBracket.init(rawValue:))?.title ?? String(localized: "Commander")
    }

    var body: some View {
        let listing = table.listing
        let taken = listing.seats - listing.openSeats
        let people = [table.host] + listing.players
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            // A draft room has no commander yet, and an older app doesn't send its host's.
            ArenaArt(name: listing.commander ?? "Command Tower", focus: 0.2)
            LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .black.opacity(0.1), location: 0.3),
                                   .init(color: Color(red: 0.03, green: 0.03, blue: 0.045).opacity(0.94), location: 0.82)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Spacer(minLength: 0)
                Text(title).font(ArenaMenuStyle.title(20, .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                // A tag that is already the title isn't said twice.
                Text(([table.host] + listing.tags.map(\.title).filter { $0 != title }).joined(separator: " · "))
                    .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(Color.white.opacity(0.88)).lineLimit(1).minimumScaleFactor(0.8)
                if !listing.rules.isEmpty {
                    Text(listing.rules.map(\.chip).joined(separator: ", "))
                        .font(ArenaMenuStyle.font(12, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1).truncationMode(.tail)
                }
                HStack(spacing: 6) {
                    ForEach(0..<listing.seats, id: \.self) { seat in
                        ArenaSeatAvatar(name: seat < taken ? (seat < people.count ? people[seat] : "") : nil, seat: seat, size: 26)
                    }
                    .accessibilityHidden(true)
                    Spacer(minLength: 8)
                    Button(fits ? String(localized: "Join") : String(localized: "Pick a deck"), action: join)
                        .buttonStyle(ArenaPlayButtonStyle(cancel: !fits, fontSize: 15))
                        .frame(width: fits ? 92 : 124, height: 40)
                        .accessibilityIdentifier("tables.join.\(listing.code)")
                }
                .padding(.top, 4)
            }
            .shadow(color: .black.opacity(0.8), radius: 2, y: 1)
            .padding(12)
        }
        .overlay(alignment: .topTrailing) {
            if let since = table.since {
                Text(TableLobby.waitedFor(since)).font(ArenaMenuStyle.font(12, .semibold)).foregroundStyle(.white).monospacedDigit()
                    .shadow(color: .black, radius: 2).padding(12)
            }
        }
        .frame(height: 170)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.45), radius: 8, y: 5)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "\(title), hosted by \(table.host), \(taken) of \(listing.seats) seats taken"))
        .accessibilityIdentifier("tables.\(listing.code)")
    }
}

/// Your decks that fit a table whose terms the chosen one doesn't meet; a tap brings that deck and sits down.
private struct ArenaTableDeckPicker: View {
    let model: ArenaPlayPanelModel
    let table: PublicTable
    let compact: Bool
    let close: () -> Void

    var body: some View {
        let sections = model.sections.map { ($0, $0.decks.filter { table.listing.refusal($0.tableDeck) == nil }) }.filter { !$0.1.isEmpty }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "Pick a deck")).font(ArenaMenuStyle.font(compact ? 22 : 24, .bold)).foregroundStyle(ArenaMenuStyle.text)
                        .shadow(color: .black, radius: 2).accessibilityAddTraits(.isHeader)
                    Text("\(table.host) · \(table.listing.refusal(model.tableDeck) ?? "")")
                        .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1)
                }
                Spacer(minLength: 0)
                ArenaCloseButton(identifier: "tables.pick.close", action: close)
            }
            .padding(.leading, compact ? 16 : 24).padding(.trailing, compact ? 8 : 12).padding(.top, compact ? 10 : 12)
            GeometryReader { proxy in
                let gap: CGFloat = compact ? 10 : 12
                let usable = proxy.size.width - (compact ? 32 : 48)
                let columns = max(2, Int((usable + gap) / (118 + gap)))
                let width = floor((usable - gap * CGFloat(columns - 1)) / CGFloat(columns))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(sections, id: \.0.id) { section, decks in
                            Text(section.title).font(ArenaMenuStyle.font(15, .bold)).foregroundStyle(ArenaMenuStyle.text).padding(.top, 6)
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: gap, alignment: .top), count: columns),
                                      alignment: .leading, spacing: gap) {
                                ForEach(decks) { deck in
                                    Button {
                                        GameAudio.shared.play(.uiConfirm)
                                        model.selectedDeckID.wrappedValue = deck.id
                                        close()
                                        // The choice reaches the root before the table is joined with it.
                                        Task { @MainActor in model.joinPublic(table) }
                                    } label: { ArenaDeckTile(deck: deck, width: width) }
                                        .buttonStyle(BrandPressStyle())
                                        .accessibilityIdentifier("tables.pick.\(deck.id)")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, compact ? 16 : 24).padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
                .mask(ArenaScrollFade(depth: 24))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tables.pick")
    }
}

/// The five brackets a host takes: tap one for only that, another to stretch the range, none for any deck.
struct ArenaBracketRow: View {
    @Binding var brackets: TableBrackets?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(CommanderBracket.allCases) { bracket in
                    let on = brackets?.allows(bracket.rawValue) ?? false
                    Button {
                        GameAudio.shared.play(.uiTap)
                        brackets = TableBrackets.tapped(bracket.rawValue, in: brackets)
                    } label: {
                        Text("\(bracket.rawValue)").font(ArenaMenuStyle.font(16, .bold)).monospacedDigit()
                            .foregroundStyle(on ? Color(red: 0.11, green: 0.06, blue: 0.03) : ArenaMenuStyle.text)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule().fill(on ? AnyShapeStyle(ArenaMenuStyle.goldFill) : AnyShapeStyle(Color.white.opacity(0.07))))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(BrandPressStyle())
                    .accessibilityLabel(bracket.title)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                    .accessibilityIdentifier("tables.bracket.\(bracket.rawValue)")
                }
            }
            Text(brackets?.title ?? String(localized: "Any bracket")).font(ArenaMenuStyle.font(12.5, .semibold))
                .foregroundStyle(brackets == nil ? ArenaMenuStyle.dim : ArenaMenuStyle.gold)
                .accessibilityIdentifier("tables.brackets.title")
        }
        .padding(.top, 2)
    }
}

/// Over an AI game played while a hosted table waits: every seat is taken, so go and play it.
struct TableReadyBanner: View {
    let names: [String]
    let go: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "Your table is full")).font(ArenaMenuStyle.font(15, .bold)).foregroundStyle(ArenaMenuStyle.text)
                Text(names.joined(separator: ", ")).font(ArenaMenuStyle.font(12.5, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button(String(localized: "Go to table"), action: go)
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 14))
                .frame(width: 124, height: 40)
                .accessibilityIdentifier("tables.ready.go")
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .modifier(ArenaGlassPanel(cornerRadius: 16))
        .frame(maxWidth: 420)
        .padding(.horizontal, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tables.ready")
    }
}
