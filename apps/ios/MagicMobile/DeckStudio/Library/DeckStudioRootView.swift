import SwiftUI

/// The Decks page: every deck as its commander's art, and the way into the editor.
@MainActor
struct DeckStudioRootView: View {
    @ObservedObject var library: DeckLibraryStore
    @Binding var selectedDeckID: String
    /// True while a game or match room is open: the playing deck cannot change then.
    var isGameLive: () -> Bool = { false }
    /// Opens straight into this deck (the setup screen's "Fix in Deck Studio").
    var focus: DeckStudioPlaySelection.FixRequest? = nil
    var preparePlay: () -> Void = {}
    /// Closes the book (the closing film); without it the screen dismisses itself.
    var close: (() -> Void)? = nil
    /// The season pass, for each deck's own sleeve and table (DeckLookSheet); nil hides Sleeve & Table.
    var seasonPass: SeasonPass.Progress? = nil
    @State private var looking: Entry?
    @State private var lookRevision = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var query = DeckStudioLibraryQuery()
    @State private var tags: [String: [String]] = [:]
    @State private var tagLoadToken = UUID()
    @State private var favorites: Set<String> = []
    @State private var favoritesReadable = true
    @State private var metadata: NativeDeckMetadataCatalogue?
    @State private var resolver: OnDeviceDeckResolver?
    @State private var loadError: String?
    @State private var error: String?
    @State private var route: Route?
    @State private var pendingDelete: DeckLibraryRecord?
    @State private var showPreferences = false
    @FocusState private var searchFocused: Bool
    @StateObject private var play = DeckStudioPlaySelection()
    /// Each deck's check key; nil when the resolver cannot read the deck.
    @State private var checkKeys: [String: DeckStudioCheckKey?] = [:]
    @State private var openAfterImport: DeckLibraryRecord?
    @State private var focusHandled = false
    /// Each deck's Scryfall estimate in cents (CardPrices), and the prices' date; empty when the file didn't load.
    @State private var priceByID: [String: Int] = [:]
    @State private var pricesAsOf: String?
    private let favoritesKey = "deckStudio.library.favorites.v1"

    private enum Route: Identifiable {
        case deck(DeckLibraryRecord?, Bool), importer
        var id: String {
            switch self { case .deck(let record, _): return record?.id ?? "new"; case .importer: return "import" }
        }
    }
    private struct Entry: Identifiable {
        let record: DeckLibraryRecord
        let included: Bool
        /// An official Wizards precon (OfficialPrecons), read-only like the included decks.
        var official: AIDeck? = nil
        var id: String { included ? record.id : "local:\(record.id)" }
        var year: String? { official.map { String($0.subtitle.suffix(4)) } }
    }
    /// The official precons as shelf entries, made once.
    private static let officialEntries: [Entry] = OfficialPrecons.all.map { deck in
        var record = DeckLibraryRecord(deck: deck.deckList, id: OfficialPrecons.selectionID(deck))
        record.updatedAt = .distantPast
        return Entry(record: record, included: true, official: deck)
    }
    private var records: [Entry] {
        library.decks.map { Entry(record: $0, included: false) } + PreconCatalog.all.map {
            var record = DeckLibraryRecord(deck: $0.deckList, id: "precon:\($0.id)", sourceURL: $0.sourceURL.absoluteString)
            record.updatedAt = .distantPast
            return Entry(record: record, included: true)
        } + Self.officialEntries
    }
    private func bracket(of entry: Entry) -> CommanderBracket {
        if let official = entry.official { return official.bracket }
        return entry.included ? .battlecruiser : DeckBracketPreference.effective(minimum: BracketRules.bundled.evaluate(entry.record.deckList).minimum,
                                                                        declared: DeckBracketPreference.declared(entry.id, in: MagicMobilePreferences.current))
    }
    private func colors(of entry: Entry) -> [String] {
        if let official = entry.official { return official.colors.map(String.init) }
        if entry.included, let precon = PreconCatalog.all.first(where: { "precon:\($0.id)" == entry.record.id }) { return precon.colors.map(String.init) }
        return DeckStudioDraftPresentation.colors(NativeDeckDraft(deck: entry.record.deckList), metadata: metadata) ?? (metadata == nil ? DeckStudioDeckColors.unknown : [])
    }
    private func selectionID(_ record: DeckLibraryRecord, included: Bool) -> String { included ? record.id : "local:\(record.id)" }
    private var visible: [Entry] {
        let all = records
        let items = all.map { value in
            DeckStudioShelfItem(id: selectionID(value.record, included: value.included), name: value.record.name,
                commanders: value.official.map { [$0.commander] } ?? DeckStudioDraftPresentation.commanders(NativeDeckDraft(deck: value.record.deckList)),
                tags: tags[value.record.id] ?? [], origin: value.included ? .included : .local, updatedAt: value.included ? nil : value.record.updatedAt,
                colors: query.colors.isEmpty ? [] : colors(of: value), bracket: query.bracket == nil ? nil : bracket(of: value).name,
                official: value.official != nil, year: value.year, priceCents: priceByID[value.id])
        }
        let indices = Dictionary(uniqueKeysWithValues: all.enumerated().map { (selectionID($0.element.record, included: $0.element.included), $0.offset) })
        return query.apply(to: items, favorites: favorites).compactMap { item in indices[item.id].map { all[$0] } }
    }

    /// The deck that stands open (the playing deck until another is chosen).
    @State private var focused: String?
    @State private var played: [String: String] = [:]

    /// Anything to tell the player: the library's notices and the artwork invitation.
    @ViewBuilder private var notices: some View {
        if let error = error ?? library.notice {
            DeckStudioNotice(title: "Your library is preserved", message: error, icon: "exclamationmark.triangle")
        }
        if let loadError {
            DeckStudioNotice(title: "Card catalogue unavailable", message: loadError)
            Button("Retry local catalogue", action: { Task { await loadCatalogue() } })
                .buttonStyle(ArenaPillButtonStyle())
        }
        DeckStudioArtworkInvitation()
    }

    var body: some View {
        // No NavigationStack: it painted an opaque page over the room (the judge, 2026-10-22), and nothing here pushes.
        Group {
            GeometryReader { proxy in
                let wide = proxy.size.width > proxy.size.height && !dynamicType.isAccessibilitySize
                // A new look lays out the whole page itself (Looks/LookPages.swift).
                if LookSkin.look != .today && !wide {
                    LookDecksPage(model: lookDecks, size: proxy.size).accessibilityElement(children: .contain).accessibilityIdentifier("deckStudio.library.grid")
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        libraryBar(wide: wide)
                        shelf(wide: wide)
                    }
                    .padding(.top, 8)
                }
            }
            .binderScreen()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showPreferences) {
                NavigationStack { GrimoireForm { NativeArtworkPreferenceView() }
                    .binderLeaf("Artwork & privacy", trailing: BinderLeafAction(title: "Done") { showPreferences = false }) }
                    .preferredColorScheme(ArenaMenuStyle.scheme).grimoirePage(.loose)
            }
            .fullScreenCover(item: $route, onDismiss: {
                Task { await reloadTags() }
                // A reviewed import opens in its workspace, where Play is one tap away.
                if let saved = openAfterImport { openAfterImport = nil; turn(to: .deck(saved, false)) }
            }) { route in
                Group {
                    switch route {
                    case .deck(let record, let included):
                        DeckStudioWorkspaceScreen(library: library, record: record, included: included,
                            metadata: metadata, resolver: resolver, play: play)
                    case .importer:
                        DeckStudioImportScreen(library: library, resolver: resolver) { saved in openAfterImport = saved }
                    }
                }
                .environment(\.grimoireClose, { turn(to: nil) })
                // A full-screen cover is outside the menu shell: it draws its own dimmed room (the judge, 2026-10-22).
                .environment(\.arenaMenuBackdrop, false)
            }
            .binderConfirm("Delete this local deck?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                           message: pendingDelete.map { record in "local:\(record.id)" == selectedDeckID
                               ? DeckStudioPlayText.deletePlaying(PreconCatalog.all.first { "precon:\($0.id)" == OnDeviceSetupPreferences.defaultDeckID }?.name ?? "The default deck")
                               : "Included decks and source websites are never changed." }) {
                if let record = pendingDelete {
                    Button("Delete \(record.name)", role: .destructive) { delete(record) }
                }
            }
            .deckStudioPlayFeedback(play, active: route == nil) { deckID, cards in
                guard let deckID else { return }
                play.requestFix(deckID: deckID, cards: cards); open(deckID)
            }
            .binderOverlayHost()
            .overlay {
                if let entry = looking, let pass = seasonPass {
                    ZStack {
                        ArenaDim.color.opacity(0.62).ignoresSafeArea().onTapGesture { looking = nil; lookRevision += 1 }
                        DeckLookSheet(deckID: entry.id, deckName: entry.record.name, commander: entry.record.commander?.cardName, progress: pass,
                                      close: { looking = nil; lookRevision += 1 })
                    }
                    .transition(.opacity)
                }
            }
        }
        .tint(DeckStudioPalette.accent).foregroundStyle(DeckStudioPalette.ink).preferredColorScheme(ArenaMenuStyle.scheme)
        .task { connectPlay(); loadFavorites(); await loadCatalogue(); refreshCheckKeys(); openFocus(); await reloadTags() }
        .onChange(of: library.decks.map(\.id)) { _, _ in Task { await reloadTags() } }
        .onChange(of: library.decks) { _, _ in refreshCheckKeys() }
        .task(id: library.decks) { await loadPrices() }
        .onAppear { played = Self.played(PlayerRecordStore.shared.matches) }
        .onChange(of: selectedDeckID) { _, value in play.selectedDeckID = value }
    }

    /// The page's head: its name with Import and New deck, the search with everything that narrows it, and which decks.
    private func libraryBar(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("Decks").font(ArenaMenuStyle.title(32)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
                if wide { search.frame(maxWidth: 320) }
                Spacer(minLength: 0)
                if wide { narrowMenu }
                Button { turn(to: .importer) } label: { Label("Import", sign: "square.and.arrow.down") }
                    .buttonStyle(GlassRoundButtonStyle()).accessibilityIdentifier("deckStudio.import").disabled(resolver == nil)
                Button { turn(to: .deck(nil, false)) } label: { Label("New deck", sign: "plus") }
                    .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true, fontSize: 16))
                    .accessibilityLabel("Create deck").accessibilityIdentifier("deckStudio.create")
            }
            if !wide { HStack(spacing: 8) { search; narrowMenu } }
            HStack(spacing: 10) {
                ScrollView(.horizontal) {
                    HStack(spacing: 22) { ForEach(DeckStudioLibraryQuery.Filter.allCases) { tab($0) } }
                }
                .scrollIndicators(.hidden)
                if query.isRefined { clearButton }
            }
            notices
        }
        .padding(.horizontal, 16)
    }

    private var lookDecks: LookDecksModel {
        let decks = visible, chosen = decks.contains { $0.id == focused } ? focused : decks.contains { $0.id == selectedDeckID } ? selectedDeckID : decks.first?.id
        let entries = Dictionary(uniqueKeysWithValues: decks.map { ($0.id, $0) }), open = chosen.flatMap { entries[$0] }
        return LookDecksModel(
            place: .library, title: String(localized: "Decks"),
            groups: sections(decks).map { shelf in LookDecksModel.Group(title: shelf.title, decks: shelf.decks.map { lookDeck($0, chosen: $0.id == chosen) }) },
            touch: { deck, face in
                guard let entry = entries[deck.id] else { return face }
                return AnyView(touch(entry, chosen: deck.tile.chosen) { face.accessibilityElement(children: .ignore)
                    .accessibilityLabel(deck.tile.commander.map { "\(deck.tile.name), \($0)" } ?? deck.tile.name)
                    .accessibilityValue([deck.tile.tag, deck.tile.bracket?.name, deck.tile.detail].compactMap(\.self).joined(separator: ", ")) })
            },
            turn: { focus($0.id) },
            edit: open.map { AnyView(editButton($0)) }, play: open.map { AnyView(playButton($0)) },
            tools: open.map { entry in AnyView(HStack(spacing: 6) { tools(entry) }.accessibilityElement(children: .contain).accessibilityIdentifier("deckStudio.detail")) },
            search: AnyView(search), narrow: AnyView(narrowMenu),
            importDeck: AnyView(Button { turn(to: .importer) } label: { Label("Import", sign: "square.and.arrow.down") }
                .buttonStyle(GlassRoundButtonStyle()).accessibilityIdentifier("deckStudio.import").disabled(resolver == nil)),
            newDeck: AnyView(Button { turn(to: .deck(nil, false)) } label: { Label("New deck", sign: "plus") }
                .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true, fontSize: 16)).accessibilityLabel("Create deck").accessibilityIdentifier("deckStudio.create")),
            filters: DeckStudioLibraryQuery.Filter.allCases.map { filter in
                LookOption(id: "\(filter)", title: filter.rawValue, on: query.filter == filter, identifier: "deckStudio.filter.\(filter)") {
                    query.filter = filter
                    if filter != .official && filter != .all { query.year = nil }
                }
            },
            notice: AnyView(VStack(alignment: .leading, spacing: 8) {
                notices
                if query.isRefined { clearButton }
                if decks.isEmpty { emptyLeaf }
            }))
    }

    private func lookDeck(_ entry: Entry, chosen: Bool) -> LookDeck {
        LookDeck(id: entry.id, tile: LookDeckTileModel(name: entry.record.name, commander: commander(of: entry), colors: colors(of: entry), detail: detail(of: entry),
                                                        tag: tag(of: entry), bracket: bracket(of: entry), chosen: chosen, art: art(of: entry)),
                 playing: entry.id == selectedDeckID, open: chosen)
    }

    private var clearButton: some View {
        Button("Clear") { GameAudio.shared.play(.uiBack); query.colors = []; query.bracket = nil; query.year = nil; query.budget = nil }
            .font(ArenaMenuStyle.font(14)).foregroundStyle(ArenaMenuStyle.gold).frame(minHeight: 44)
    }

    private var emptyLeaf: some View {
        BinderEmptyLeaf(title: query.text.isEmpty ? "Your next deck starts here" : "No matching decks",
                        icon: "rectangle.stack", message: "Create a deck, import a list, or change your filters.")
    }

    private var search: some View {
        BinderSearchField(placeholder: "Search decks", text: $query.text, identifier: "deckStudio.library.search", focus: $searchFocused)
    }

    private func tab(_ filter: DeckStudioLibraryQuery.Filter) -> some View {
        let on = query.filter == filter
        return Button {
            GameAudio.shared.play(.uiTap)
            query.filter = filter
            if filter != .official && filter != .all { query.year = nil }
        } label: {
            Text(filter.rawValue).font(ArenaMenuStyle.font(16)).foregroundStyle(on ? ArenaMenuStyle.gold : ArenaMenuStyle.dim)
                .frame(height: 40)
                .overlay(alignment: .bottom) { Rectangle().fill(ArenaMenuStyle.gold).frame(height: 3).opacity(on ? 1 : 0) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("deckStudio.filter.\(filter)")
    }

    /// Order, colours, bracket, an official deck's year, a budget, and the artwork settings, in one menu.
    private var narrowMenu: some View {
        BinderMenu(accessibilityLabel: "Sort and filter decks", identifier: "deckStudio.library.filter") {
            BinderMenuPick("Sort decks", selection: $query.sort, options: DeckStudioLibraryQuery.Sort.allCases.map { ($0, $0.rawValue) })
            BinderMenuHeading("Colors")
            ForEach(DeckStudioLibraryQuery.colorOrder, id: \.self) { color in
                BinderMenuButton(PlayerStats.colorName(color), mana: color, checked: query.colors.contains(color)) {
                    if query.colors.contains(color) { query.colors.remove(color) } else { query.colors.insert(color) }
                }
            }
            BinderMenuPick("Bracket", selection: $query.bracket,
                           options: [(String?.none, "Any bracket")] + CommanderBracket.allCases.map { (Optional($0.name), $0.name) })
            if !OfficialPrecons.years.isEmpty && (query.filter == .official || query.filter == .all) {
                BinderMenuPick("Year", selection: $query.year, options: [(String?.none, "Any year")] + OfficialPrecons.years.map { (Optional($0), $0) })
            }
            if let pricesAsOf {
                BinderMenuPick("Prices from \(DeckDataFormat.priceDate(pricesAsOf))", selection: $query.budget,
                               options: [(Int?.none, "Any budget")] + DeckDataFormat.budgets.map { (Optional($0), "Under \(DeckDataFormat.dollars($0))") })
            }
            BinderMenuDivider()
            BinderMenuButton("Artwork & privacy", systemImage: "photo.on.rectangle.angled") { showPreferences = true }
        } label: {
            GlassRound { Image(sign: query.isRefined ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease") }
        }
    }

    private struct Shelf: Identifiable { let title: String?; let decks: [Entry]; var id: String { title ?? "all" } }
    /// All decks in order of whose they are; one kind alone needs no heading.
    private func sections(_ decks: [Entry]) -> [Shelf] {
        guard query.filter == .all || query.filter == .favorites else { return [Shelf(title: nil, decks: decks)] }
        let kinds = [Shelf(title: "My decks", decks: decks.filter { !$0.included }), Shelf(title: "Included", decks: decks.filter { $0.included && $0.official == nil }),
                     Shelf(title: "Official", decks: decks.filter { $0.official != nil })].filter { !$0.decks.isEmpty }
        return kinds.count > 1 ? kinds : [Shelf(title: nil, decks: decks)]
    }

    /// Every deck as its commander's art; the chosen one stands taller with Edit and Play under it.
    private func shelf(wide: Bool) -> some View {
        let painted = LookSkin.look != .today, chosen = focused ?? selectedDeckID
        // Two beside each other, the deck you play leads its kind: last of five, it stood alone on half an empty page.
        let shelves = sections(visible).map { wide && painted ? Shelf(title: $0.title, decks: $0.decks.filter { $0.id == selectedDeckID } + $0.decks.filter { $0.id != selectedDeckID }) : $0 }
        let decks = shelves.flatMap(\.decks)
        return ScrollViewReader { reader in
            ScrollView {
                if decks.isEmpty { emptyLeaf }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: wide ? 2 : 1), spacing: 12, pinnedViews: wide ? [] : .sectionHeaders) {
                    ForEach(shelves) { section in
                        Section {
                            ForEach(section.decks) { entry in
                                VStack(spacing: 10) {
                                    banner(entry, chosen: entry.id == chosen)
                                    if entry.id == chosen { detail(entry) }
                                }
                                .id(entry.id)
                            }
                        } header: {
                            // It stays at the top until the next kind of deck takes its place (Caleb, 2026-12-30). Not on a phone on its side: a deck
                            // with its buttons is nearly as high as the list there, and the heading lay over its picture.
                            if let title = section.title {
                                SectionTitle(title: title, count: section.decks.count).padding(.vertical, 9)
                                    // Ground for what scrolls under it; on a look's painted page it would be a box.
                                    .background { if !painted { ArenaGlass.ground.padding(.horizontal, -16).mask(LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)) } }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .accessibilityIdentifier("deckStudio.library.grid")
            .task {
                // The playing deck comes into view when it stands below the first screen.
                guard let index = decks.firstIndex(where: { $0.id == chosen }), index >= (wide ? 4 : 3) else { return }
                try? await Task.sleep(for: .milliseconds(300))
                reader.scrollTo(chosen, anchor: .center)
            }
        }
    }

    private func commander(of entry: Entry) -> String? { entry.official?.commander ?? entry.record.commander?.cardName }
    /// The newest year's official precons say so (web DecksPage).
    private func tag(of entry: Entry) -> String? {
        resolver != nil && status(entry.id) == .needsFixes ? String(localized: "Needs fixes") : entry.id == selectedDeckID ? String(localized: "Playing")
            : entry.year != nil && entry.year == OfficialPrecons.years.first ? String(localized: "New") : nil
    }
    private func detail(of entry: Entry) -> String? {
        let commander = commander(of: entry)
        return played[entry.id] ?? entry.year.map { String(localized: "Official \($0)") } ?? (commander == entry.record.name ? nil : commander)
    }
    private func art(of entry: Entry) -> CardArtSelection { .exact(DeckStudioDraftPresentation.commanderPrinting(NativeDeckDraft(deck: entry.record.deckList))) }

    private func banner(_ entry: Entry, chosen: Bool) -> some View {
        touch(entry, chosen: chosen) {
            DeckBanner(name: entry.record.name, commander: commander(of: entry), colors: colors(of: entry), bracket: bracket(of: entry), detail: detail(of: entry),
                       tag: tag(of: entry), chosen: chosen, art: art(of: entry))
        }
    }

    private func focus(_ id: String) {
        guard focused != id else { return }
        GameAudio.shared.play(.uiTap)
        withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86)) { focused = id }
    }

    /// The first tap chooses the deck; a second opens it.
    private func touch<Face: View>(_ entry: Entry, chosen: Bool, @ViewBuilder face: @escaping () -> Face) -> some View {
        BinderGuardedButton {
            if chosen { turn(to: .deck(entry.record, entry.included)) }
            else { focus(entry.id) }
        } label: { face() }
        .buttonStyle(BrandPressStyle())
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
        .accessibilityIdentifier("deckStudio.deck.\(entry.id)")
        .binderContextMenu { deckActions(entry.record, included: entry.included) }
    }

    /// Under the chosen deck, on the page itself: favourite, more, its sleeve and table, Edit and Play.
    private func detail(_ entry: Entry) -> some View {
        HStack(spacing: 6) {
            tools(entry)
            editButton(entry)
            playButton(entry)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deckStudio.detail")
        .transition(.opacity)
    }

    private func editButton(_ entry: Entry) -> some View {
        // Ember's stands beside its tall slab.
        Button { turn(to: .deck(entry.record, entry.included)) } label: { Text("Edit").frame(maxWidth: .infinity) }
            .buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: LookSkin.look == .ember ? 26 : 16, fullWidth: true, height: LookSkin.look == .ember ? 62 : 44))
            .accessibilityLabel("Edit Deck").accessibilityIdentifier("deckStudio.edit")
    }

    private func playButton(_ entry: Entry) -> some View {
        Button { playFromLibrary(entry) } label: { Text("Play").frame(maxWidth: .infinity) }
            .buttonStyle(ArenaPlayButtonStyle(fontSize: LookSkin.look == .ember ? 26 : 18))
            .frame(height: LookSkin.look == .ember ? 68 : 46)
            .disabled(resolver == nil || play.isChecking)
            .accessibilityIdentifier("deckStudio.library.play")
    }

    /// Favourite, more, and the deck's own sleeve and table.
    @ViewBuilder private func tools(_ entry: Entry) -> some View {
        let record = entry.record, id = entry.id
            Button { toggleFavorite(id) } label: { Image(sign: favorites.contains(id) ? "star.fill" : "star") }
                .buttonStyle(BinderCoinButtonStyle(lit: favorites.contains(id)))
                .accessibilityLabel(favorites.contains(id) ? "Unfavorite \(record.name)" : "Favorite \(record.name)")
            BinderMenu { deckActions(record, included: entry.included) } label: { BinderCoin { Image(sign: "ellipsis") } }
                .accessibilityLabel("Options for \(record.name)")
            if seasonPass != nil {
                // The deck's own sleeve and table (web DecksPage "Sleeve & Table").
                Button { GameAudio.shared.play(.uiOpen); looking = entry } label: {
                    let _ = lookRevision
                    SleeveCard(season: DeckLooks().sleeve(deckID: id, earned: SeasonPass.sleeves(), collectionChoice: SeasonPass.sleeveChoice()),
                               width: 22, moving: false)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(BrandPressStyle())
                .accessibilityLabel("Sleeve and table for \(record.name)")
                .accessibilityIdentifier("deckStudio.look")
            }
    }

    /// "12 wins, 5 losses" for each deck you have played, from the games kept on this phone.
    private static func played(_ matches: [MatchRecord]) -> [String: String] {
        var tally: [String: (wins: Int, losses: Int)] = [:]
        for match in matches {
            if match.outcome == .win { tally[match.deckID, default: (0, 0)].wins += 1 }
            if match.outcome == .loss { tally[match.deckID, default: (0, 0)].losses += 1 }
        }
        return tally.mapValues { record in
            [record.wins > 0 ? (record.wins == 1 ? String(localized: "1 win") : String(localized: "\(record.wins) wins")) : nil,
             record.losses > 0 ? (record.losses == 1 ? String(localized: "1 loss") : String(localized: "\(record.losses) losses")) : nil]
                .compactMap(\.self).joined(separator: ", ")
        }
    }

    // MARK: Playing deck

    private func connectPlay() {
        play.selectedDeckID = selectedDeckID
        play.onSelect = { selectedDeckID = $0 }
        play.isGameLive = isGameLive
        play.setUpGame = { route = nil; dismiss(); preparePlay() }
        DeckStudioValidationService.shared.isGameLive = isGameLive
    }
    /// Check keys depend only on a deck's playing cards and this install, so they are
    /// computed when decks or the catalogue change, not on every render.
    private func refreshCheckKeys() {
        guard let resolver else { return }
        play.resolver = resolver
        var keys: [String: DeckStudioCheckKey?] = [:]
        for entry in records where entry.official == nil {
            keys.updateValue(try? DeckStudioPlaySelection.key(deckID: entry.id, deck: entry.record.deckList, resolver: resolver, appBuild: play.appBuild),
                             forKey: entry.id)
            DeckStudioDeckColors.remember(commanders: DeckStudioDraftPresentation.commanders(NativeDeckDraft(deck: entry.record.deckList)), metadata: metadata)
        }
        checkKeys = keys
    }
    /// A deck the resolver cannot read needs fixes, as on the setup screen and Android.
    private func status(_ id: String) -> DeckStudioPlayStatus {
        switch checkKeys[id] {
        case .some(.some(let key)): return play.store.status(for: key)
        case .some(.none): return .needsFixes
        case .none: return .notChecked
        }
    }
    private func open(_ id: String) {
        guard let entry = records.first(where: { $0.id == id }) else { return }
        turn(to: .deck(entry.record, entry.included))
    }
    /// Moving between this page and a deck or the importer turns the page of the book.
    private func turn(to next: Route?) {
        GrimoireStage.shared.turnPage(forward: next != nil) { route = next }
    }
    private func openFocus() {
        #if DEBUG
        // Development fixture (MAGICMOBILE_UI_TEST_OPEN=deck): the playing deck's workspace; `deck:new` and `deck:import` the two ways to another.
        if !focusHandled, let parts = SocialFixtures.openScreen?.split(separator: ":"), parts.first == "deck" {
            focusHandled = true
            switch parts.dropFirst().first {
            case "new": turn(to: .deck(nil, false))
            case "import": turn(to: .importer)
            default: open(selectedDeckID)
            }
            return
        }
        #endif
        guard !focusHandled, let focus else { return }
        focusHandled = true
        play.requestFix(deckID: focus.deckID, cards: focus.cards); open(focus.deckID)
    }
    private func playFromLibrary(_ entry: Entry) {
        play.play(name: entry.record.name) { .init(deckID: entry.id, deck: entry.record.deckList) }
    }

    @ViewBuilder private func deckActions(_ record: DeckLibraryRecord, included: Bool) -> some View {
            BinderMenuHeading(record.name)
            BinderMenuButton(DeckStudioPlayText.play, systemImage: "play.fill") { playFromLibrary(Entry(record: record, included: included)) }
                .disabled(resolver == nil || play.isChecking)
            BinderMenuButton("Open deck", systemImage: "pencil") { turn(to: .deck(record, included)) }
            BinderMenuButton("Duplicate locally", systemImage: "doc.on.doc") {
                Task {
                    do {
                        let copy = try library.duplicateLocalDurably(record, name: record.name + " — Copy")
                        do { try await DeckStudioOrganizationStore.shared.duplicate(from: record.id, to: copy.id) }
                        catch { self.error = "Cards were copied, but their optional details could not be copied: \(error.localizedDescription)" }
                        await reloadTags(); turn(to: .deck(copy, false))
                    } catch { self.error = error.localizedDescription }
                }
            }
            BinderMenuDivider()
            if let data = try? OnDeviceDeckEditing(record.deckList).exportJSON(), let text = String(data: data, encoding: .utf8) {
                BinderMenuShare(title: "Export native JSON", systemImage: "square.and.arrow.up", item: text)
            }
            if let text = try? DeckStudioTextExport.text(record.deckList) {
                BinderMenuShare(title: "Export plain text", systemImage: "doc.plaintext", item: text)
            } else { BinderMenuNote("Plain text unavailable · use JSON to preserve this draft") }
            if !included && !record.isCloudBacked {
                BinderMenuDivider()
                BinderMenuButton("Delete local deck", systemImage: "trash", role: .destructive) { pendingDelete = record }
            }
    }
    private func delete(_ record: DeckLibraryRecord) {
        do {
            try library.deleteLocalDurably(id: record.id, expectedRevision: record.revision)
            NativeDeckDraftRecovery.clear(recordID: record.id)
            tags.removeValue(forKey: record.id)
            Task {
                do { try await DeckStudioOrganizationStore.shared.delete(recordID: record.id) }
                catch { self.error = "Deck cards were deleted, but optional local details could not be removed: \(error.localizedDescription)" }
            }
            favorites.remove("local:\(record.id)"); saveFavorites()
            play.store.forget(deckID: "local:\(record.id)")
            if selectedDeckID == "local:\(record.id)" { selectedDeckID = OnDeviceSetupPreferences.defaultDeckID }
        } catch { self.error = error.localizedDescription }
        pendingDelete = nil
    }
    private func loadFavorites() {
        guard let data = UserDefaults.standard.data(forKey: favoritesKey) else { return }
        do {
            guard data.count <= 256 * 1024 else { throw CocoaError(.coderReadCorrupt) }
            let value = try JSONDecoder().decode([String].self, from: data)
            guard value.count <= 4000, value.allSatisfy({ $0.utf8.count <= 256 }) else { throw CocoaError(.coderReadCorrupt) }
            favorites = Set(value)
        } catch { favoritesReadable = false; self.error = "Favorite preferences could not load. They have been preserved; your decks are unchanged." }
    }
    private func saveFavorites() {
        guard favoritesReadable else { return }
        do { UserDefaults.standard.set(try JSONEncoder().encode(favorites.sorted()), forKey: favoritesKey) }
        catch { self.error = error.localizedDescription }
    }
    private func toggleFavorite(_ id: String) {
        guard favoritesReadable else { error = "Unreadable favorite preferences are preserved; no changes were written."; return }
        if favorites.contains(id) { favorites.remove(id) } else if favorites.count < 4000 { favorites.insert(id) }
        saveFavorites()
    }
    private func reloadTags() async {
        let token = UUID(); tagLoadToken = token
        let ids = records.map { $0.record.id }
        let result = await DeckStudioOrganizationStore.shared.tagIndex(recordIDs: ids)
        guard tagLoadToken == token, !Task.isCancelled else { return }
        tags = result
    }
    private func loadPrices() async {
        guard let prices = await DeckDataStore.shared.cardPrices() else { return }
        let lists = records.map { ($0.id, $0.record.deckList) }
        let found = await Task.detached(priority: .utility) {
            Dictionary(lists.map { ($0.0, prices.deck($0.1)) }, uniquingKeysWith: { first, _ in first })
        }.value
        guard !Task.isCancelled else { return }
        priceByID = found; pricesAsOf = prices.asOf
    }
    private func loadCatalogue() async {
        guard metadata == nil else { return }
        do {
            let loaded = try await Task.detached(priority: .userInitiated) {
                (try NativeDeckMetadataCatalogue.bundled(), try OnDeviceDeckResolver.bundled())
            }.value
            try Task.checkCancellation()
            metadata = loaded.0; resolver = loaded.1; loadError = nil
        } catch is CancellationError { } catch { loadError = error.localizedDescription }
    }
}

/// Each metadata slot reserves the same number of lines; Dynamic Type determines
/// their height instead of a fixed tile height that could clip larger text.
struct DeckStudioTileDetails: View {
    let name: String
    let commanders: String
    let colors: [String]?
    let tags: [String]
    let showTags: Bool
    let summary: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.headline).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
            Text(commanders.isEmpty ? " " : commanders).font(.caption).foregroundStyle(DeckStudioPalette.secondaryInk).lineLimit(2, reservesSpace: true)
                .accessibilityHidden(commanders.isEmpty)
            DeckStudioColorIdentity(colors: colors)
            if showTags {
                Text(tags.isEmpty ? " " : tags.joined(separator: " · ")).font(.caption2).foregroundStyle(DeckStudioPalette.accent).lineLimit(2, reservesSpace: true)
                    .accessibilityHidden(tags.isEmpty)
            }
            Text(summary).font(.caption).foregroundStyle(DeckStudioPalette.secondaryInk).lineLimit(2, reservesSpace: true)
        }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}

/// The grid owns the width, not the intrinsic aspect ratio of the loaded illustration.
struct DeckStudioTileCover<Artwork: View>: View {
    let height: CGFloat
    @ViewBuilder var artwork: () -> Artwork
    var body: some View {
        GeometryReader { geometry in
            artwork().frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }.frame(height: height)
    }
}

struct DeckStudioArtwork: View {
    let name: String
    var hero = false
    /// Color identity for the cover drawn when the commander's art is not on this iPhone.
    var colors: [String]? = nil
    /// A deck's own row passes its chosen printing here; anywhere else the player's choice for the name shows.
    var art: CardArtSelection = .active
    var body: some View {
        if hero {
            NativeCardArtworkView(name: name, variant: .board, contentMode: .fill, artOnly: true, art: art) { _, _ in
                DeckCoverPlaceholder(commander: name, colors: colors)
            }.accessibilityHidden(true)
        } else {
            // A row's small picture is the art alone; from a readable size it is the showcase card.
            GeometryReader { proxy in
                let card = (try? NativeDeckMetadataCatalogue.bundled())?.card(named: name)
                ShowcaseCard(name: name, card: card, width: proxy.size.width, style: proxy.size.width < 78 ? .art : .compact, art: art)
                    .frame(width: proxy.size.width, height: proxy.size.height).clipped()
            }.accessibilityHidden(true)
        }
    }
}

/// A deck cover without artwork: the deck's colors as light through glass, its
/// commander's name and mana pips. Downloaded art replaces it.
struct DeckCoverPlaceholder: View {
    let commander: String
    let colors: [String]?

    private static let tints: [String: Color] = [
        "W": Color(red: 0.93, green: 0.86, blue: 0.66), "U": Color(red: 0.2, green: 0.46, blue: 0.78),
        "B": Color(red: 0.3, green: 0.22, blue: 0.34), "R": Color(red: 0.8, green: 0.28, blue: 0.18),
        "G": Color(red: 0.22, green: 0.55, blue: 0.32)
    ]

    private var palette: [Color] {
        let chosen = ["W", "U", "B", "R", "G"].filter { colors?.contains($0) == true }.compactMap { Self.tints[$0] }
        switch chosen.count {
        case 0: return [Color(red: 0.42, green: 0.44, blue: 0.47), Color(red: 0.2, green: 0.21, blue: 0.23)]
        case 1: return [chosen[0], chosen[0].opacity(0.55)]
        default: return chosen
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [.white.opacity(0.35), .clear], center: UnitPoint(x: 0.3, y: 0.2), startRadius: 4, endRadius: 180)
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Spacer()
                    if let colors {
                        HStack(spacing: 3) {
                            ForEach(["W", "U", "B", "R", "G"].filter { colors.contains($0) }, id: \.self) {
                                ManaSymbolView(symbol: $0, size: 18)
                            }
                            if colors.isEmpty { ManaSymbolView(symbol: "C", size: 18) }
                        }
                        .padding(5)
                        .background(.black.opacity(0.35), in: Capsule())
                    }
                }
                Spacer(minLength: 0)
                Text(commander.isEmpty ? String(localized: "Choose a commander") : commander)
                    .font(ArenaMenuStyle.title(19))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                    .lineLimit(2).minimumScaleFactor(0.75)
            }
            .padding(12)
        }
    }
}

/// Remote card art is off until the player opts in; cached artwork remains available.
/// The setting otherwise lives behind a
/// toolbar button. Lists that are mostly artwork say so inline, so an empty-looking list
/// reads as a choice rather than a failure. Declining leaves everything else working.
struct DeckStudioArtworkInvitation: View {
    @AppStorage(NativeArtworkPreference.key) private var remoteArtwork = false
    @State private var expanded = false
    var body: some View {
        if !remoteArtwork {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Turn on artwork across the app to send displayed card names and your IP address to Scryfall. Saved images remain available offline. Change this anytime in Artwork & privacy.")
                        .font(ArenaMenuStyle.font(13, .regular)).foregroundStyle(DeckStudioPalette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Turn on") { remoteArtwork = true }
                        .buttonStyle(BinderPlaqueButtonStyle())
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityIdentifier("deckStudio.artwork.enable")
                }
            } label: {
                HStack(spacing: 10) {
                    BinderStamp(icon: "photo.on.rectangle.angled", size: 28)
                    Text("Online card images are off").font(ArenaMenuStyle.font(15, .bold))
                }
                .frame(minHeight: 32)
            }
            .disclosureGroupStyle(BinderDisclosureStyle())
            .foregroundStyle(DeckStudioPalette.ink)
            .padding(.horizontal, 12).padding(.vertical, 4)
            .binderPlate()
        }
    }
}
