import SwiftUI

/// Tables, a page of its own (Caleb, 2026-12-30: "I see a full screen and I see the available tables, and if there is no table,
/// I can just make a table"): who is online, the deck you'd sit down with, every public table and draft room with a seat
/// open on its host's commander art, and Host at the foot. When your deck doesn't fit a table, Join offers the ones that do.
/// Draft rooms show only when Draft is available.
struct TablesPage: View {
    let model: ArenaPlayPanelModel
    let compact: Bool
    let changeDeck: () -> Void
    let enterCode: () -> Void
    @State private var filter = TableFilter()
    /// The table a deck is being picked for.
    @State private var picking: PublicTable?

    private var open: [PublicTable] {
        (model.lobby?.tables ?? []).filter { model.draftReady || $0.listing.kind != .draft }
    }
    private var tables: [PublicTable] { open.filter { filter.shows($0, deck: model.tableDeck) } }

    var body: some View {
        ZStack {
            // A look's ground already stands behind the whole page, its head included.
            if LookSkin.look == .today { PageGround(page: .tables) }
            if let picking {
                ArenaTableDeckPicker(model: model, table: picking, compact: compact) { self.picking = nil }
            } else {
                lobby
            }
        }
        .foregroundStyle(ArenaMenuStyle.text)
    }

    private var lobby: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                if tables.isEmpty { empty(height: proxy.size.height) }
                VStack(alignment: .leading, spacing: 0) {
                    header
                    if !open.isEmpty || filter != TableFilter() { filters }
                    if tables.isEmpty { Spacer(minLength: 0) } else { grid(width: proxy.size.width) }
                    foot
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tables.lobby")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                // A new look names the page in its own head, over this one.
                if LookSkin.look == .today {
                    Text(String(localized: "Tables")).font(ArenaMenuStyle.title(34)).foregroundStyle(ArenaMenuStyle.text).shadow(color: ArenaMenuStyle.shade, radius: 4)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 0)
                if let lobby = model.lobby {
                    HStack(spacing: 7) {
                        Circle().fill(Color(hex: 0x6FD27A)).frame(width: 8, height: 8).shadow(color: Color(hex: 0x6FD27A).opacity(0.8), radius: 4)
                        Text(String(localized: "\(lobby.online) online")).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.bright.opacity(0.85)).lineLimit(1).fixedSize()
                    }
                    .shadow(color: ArenaMenuStyle.shade, radius: 3)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("tables.online")
                }
            }
            if let deck = model.selectedDeck {
                Button { GameAudio.shared.play(.uiOpen); changeDeck() } label: {
                    HStack(spacing: 11) {
                        ArenaArt(name: deck.commander ?? "", colors: deck.colors, focus: 0.15).frame(width: 42, height: 42).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(deck.name).font(ArenaMenuStyle.title(17)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
                            if let bracket = model.deckBracket { Text(bracket.title).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(SwellStyle.bracket(bracket.rawValue)).lineLimit(1) }
                        }
                        Spacer(minLength: 6)
                        Text(String(localized: "Change")).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                    }
                    .shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 3)
                    .frame(minHeight: 50).contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .accessibilityElement(children: .combine).accessibilityHint(String(localized: "Changes the deck you sit down with"))
                .accessibilityIdentifier("tables.deck.change")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, compact ? 10 : 14)
    }

    private var foot: some View {
        HStack(spacing: 12) {
            Button(String(localized: "Enter a code"), action: enterCode)
                .buttonStyle(ArenaPlayButtonStyle(cancel: true, fontSize: 17)).frame(width: 148, height: 56)
                .accessibilityIdentifier("tables.code")
            Button(String(localized: "Host a table")) { model.tab.wrappedValue = .host }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 21)).frame(height: 56)
                .accessibilityIdentifier("tables.host.open")
        }
        .frame(maxWidth: 560).frame(maxWidth: .infinity)
        .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, compact ? 10 : 16)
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
            .padding(.horizontal, 20)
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
            Group {
                if LookSkin.look == .today {
                    Text(title).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(on ? ArenaMenuStyle.bright : ArenaMenuStyle.dim)
                        .lineLimit(1).fixedSize()
                        .padding(.bottom, 5)
                        .overlay(alignment: .bottom) { Capsule().fill(on ? ArenaMenuStyle.emberWord : .clear).frame(height: 2.5) }
                } else {
                    LookWord(title: title, on: on, size: 16)
                }
            }
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("tables.filter.\(identifier)")
    }

    // MARK: Tables

    private func grid(width: CGFloat) -> some View {
        let gap: CGFloat = compact ? 10 : 14
        let inset: CGFloat = 20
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

    /// Nobody waiting: the table's door, and the page's own Host button under it.
    private func empty(height: CGFloat) -> some View {
        let filtered = !open.isEmpty
        return ZStack(alignment: .bottom) {
            ArenaFocusedArt(art: ArenaHomeArt(asset: "home-art-krenko", focus: UnitPoint(x: 0.5, y: 0.34)))
                .overlay {
                    LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0.94), location: 0), .init(color: ArenaGlass.ground.opacity(0.25), location: 0.36),
                                           .init(color: ArenaGlass.ground.opacity(0.2), location: 0.55), .init(color: ArenaGlass.ground, location: 1)], startPoint: .top, endPoint: .bottom)
                }
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(filtered ? String(localized: "No tables like that") : String(localized: "No tables open yet"))
                    .font(ArenaMenuStyle.title(27)).foregroundStyle(ArenaMenuStyle.text)
                if !filtered {
                    // Nobody waits alone: a host plays the AI until someone sits down (RelayTablePanel).
                    Text(String(localized: "Host one and play the AI until someone sits down."))
                        .font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.text.opacity(0.8)).multilineTextAlignment(.center)
                }
            }
            .shadow(color: ArenaMenuStyle.shade, radius: 6)
            .padding(.horizontal, 30).padding(.bottom, 22)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("tables.empty")
        }
        .frame(height: max(120, height - (compact ? 84 : 78)))
        .ignoresSafeArea(edges: [.top, .horizontal])
        .allowsHitTesting(false)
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
        Group {
            if LookSkin.look == .today { today } else {
                LookTableTile(model: LookTableTileModel(
                    title: title, host: table.host, mood: listing.tags.map(\.title).filter { $0 != title }, leftOut: listing.rules.map(\.chip),
                    commander: listing.commander, draft: listing.kind == .draft, seats: (0..<listing.seats).map { $0 < taken ? ($0 < people.count ? people[$0] : "") : nil },
                    waited: table.since.map { TableLobby.waitedFor($0) }, join: AnyView(joinButton)))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "\(title), hosted by \(table.host), \(taken) of \(listing.seats) seats taken"))
        .accessibilityIdentifier("tables.\(listing.code)")
    }

    private var joinButton: some View {
        Button(fits ? String(localized: "Join") : String(localized: "Pick a deck"), action: join)
            .buttonStyle(ArenaPlayButtonStyle(cancel: !fits, fontSize: LookSkin.look == .today ? 15 : 17))
            .frame(width: fits ? 92 : LookSkin.look == .today ? 124 : 132, height: LookSkin.look == .today ? 40 : 42)
            .accessibilityIdentifier("tables.join.\(table.listing.code)")
    }

    private var today: some View {
        let listing = table.listing
        let taken = listing.seats - listing.openSeats
        let people = [table.host] + listing.players
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return ZStack(alignment: .bottomLeading) {
            // A draft room has no commander yet, and an older app doesn't send its host's.
            ArenaArt(name: listing.commander ?? "Command Tower", focus: 0.2)
            LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .black.opacity(0.1), location: 0.3),
                                   .init(color: Color(red: 0.03, green: 0.03, blue: 0.045).opacity(0.94), location: 0.82)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Spacer(minLength: 0)
                Text(title).font(ArenaMenuStyle.title(23, .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                // A tag that is already the title isn't said twice.
                Text(([table.host] + listing.tags.map(\.title).filter { $0 != title }).joined(separator: " · "))
                    .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(Color.white.opacity(0.88)).lineLimit(1).minimumScaleFactor(0.8)
                if !listing.rules.isEmpty {
                    Text(listing.rules.map(\.chip).joined(separator: ", "))
                        .font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.onArt.opacity(LookSkin.current.light ? 0.75 : LookSkin.current.dimming)).lineLimit(1).truncationMode(.tail)
                }
                HStack(spacing: 6) {
                    ForEach(0..<listing.seats, id: \.self) { seat in
                        ArenaSeatAvatar(name: seat < taken ? (seat < people.count ? people[seat] : "") : nil, seat: seat, size: 26)
                    }
                    .accessibilityHidden(true)
                    Spacer(minLength: 8)
                    joinButton
                }
                .padding(.top, 4)
            }
            .shadow(color: .black.opacity(0.8), radius: 2, y: 1)
            .padding(12)
        }
        .overlay(alignment: .topTrailing) {
            if let since = table.since {
                Text(TableLobby.waitedFor(since)).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(.white).monospacedDigit()
                    .shadow(color: .black, radius: 2).padding(12)
            }
        }
        .frame(height: 186)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.45), radius: 8, y: 5)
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
                    Text(String(localized: "Pick a deck")).font(ArenaMenuStyle.title(27)).foregroundStyle(ArenaMenuStyle.text)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(table.host) · \(table.listing.refusal(model.tableDeck) ?? "")")
                        .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1)
                }
                Spacer(minLength: 0)
                PlayBackButton(symbol: "xmark", identifier: "tables.pick.close", action: close)
            }
            .padding(.leading, 20).padding(.trailing, 10).padding(.top, compact ? 10 : 12)
            GeometryReader { proxy in
                let gap: CGFloat = 12
                let usable = proxy.size.width - 40
                let columns = max(2, Int((usable + gap) / (156 + gap)))
                let width = floor((usable - gap * CGFloat(columns - 1)) / CGFloat(columns))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(sections, id: \.0.id) { section, decks in
                            Text(section.title).font(ArenaMenuStyle.title(20)).foregroundStyle(ArenaMenuStyle.text).padding(.top, 6)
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
                    .padding(.horizontal, 20).padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
                .mask(ArenaScrollFade(depth: 24))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tables.pick")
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
                Text(names.joined(separator: ", ")).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1)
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
