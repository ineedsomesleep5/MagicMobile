import SwiftUI

struct DeckStudioCardSearch: View {
    let metadata: NativeDeckMetadataCatalogue?
    let colors: [String]?
    let add: (String, String) -> Bool
    var resolver: OnDeviceDeckResolver? = nil
    @ObservedObject var model: DeckStudioEditorModel
    var embedded = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var source = "Local"
    @State private var query = ""
    @State private var type = ""
    @State private var section = "deck"
    @State private var setCode = ""
    @State private var minMV = ""
    @State private var maxMV = ""
    @State private var constrainIdentity = true
    @State private var results: [NativeDeckMetadataCatalogue.Card] = []
    @State private var feedback: String?
    @State private var loading = false
    @State private var addError: String?
    @State private var inspection: NativeDeckMetadataCatalogue.Card?
    @State private var showEmbeddedFilters = false
    @FocusState private var searchFocused: Bool
    private struct Request: Equatable { let query: String; let type: String; let identity: [String]?; let set: String; let min: String; let max: String }
    private var requestKey: Request { Request(query: query, type: type, identity: constrainIdentity ? colors : nil, set: setCode, min: minMV, max: maxMV) }
    var body: some View {
        Group {
            if embedded { searchContent }
            else {
                NavigationStack {
                    searchContent
                        .binderLeaf("Add cards", trailing: BinderLeafAction(title: "Done", identifier: "deckStudio.search.close") { dismiss() })
                }
            }
        }
        .sheet(item: $inspection) { card in DeckStudioCardInspector(name: card.name, metadata: card, makeCommander: model.commanderOffer(card)) }
        .tint(DeckStudioPalette.accent).preferredColorScheme(ArenaMenuStyle.scheme).grimoirePage(.loose)
    }
    private var searchContent: some View {
        VStack(spacing: 8) {
            if embedded && source != "Local" {
                HStack {
                    sourceMenu
                    Spacer(minLength: 8)
                    destinationPicker
                }.padding(.horizontal, 12)
            } else if !embedded {
                Group {
                    if dynamicType.isAccessibilitySize {
                        sourceMenu
                    } else {
                        GrimoireChoice(title: "Search source", options: [("Local", "Local catalogue"), ("Online", "Scryfall — online")], selection: $source)
                    }
                }.padding(.horizontal, 20)
                destinationPicker
            }
            if source == "Online" { DeckStudioOnlineSearch(resolver: resolver, destination: section, add: add, model: model) }
            else { localSearch }
        }.frame(maxHeight: .infinity, alignment: .top)   // the page's own paper shows through (grimoirePage)
            .onChange(of: section) { _, _ in feedback = nil; addError = nil }
    }
    /// The source as a brass plaque naming it (the book's own menu button).
    private var sourceMenu: some View {
        BinderMenuPicker(title: "Search source", selection: $source, options: [("Local", "Local catalogue"), ("Online", "Scryfall — online")])
    }
    private var destinationPicker: some View {
        BinderMenuPicker(title: "Add to", selection: $section, options: [("deck", "Main deck"), ("commanders", "Commander(s)"),
            ("maybeboard", "Maybeboard"), ("sideboard", "Sideboard"), ("companions", "Companion")])
    }
    /// The deck's cards and the search results share one layout choice (the Cards toolbar's toggle).
    @AppStorage("deckStudio.cards.layout.v1") private var cardLayout = "Grid"
    /// The list's width, for how many cards fit in a row of the grid.
    @State private var listWidth: CGFloat = 360

    private func addOne(_ card: NativeDeckMetadataCatalogue.Card) {
        if add(card.name, section) { feedback = "Added \(card.name) to \(section)"; addError = nil }
        else { feedback = nil; addError = "Could not add this card. Check the draft quantity or section limits." }
    }
    private func removeOne(_ card: NativeDeckMetadataCatalogue.Card) {
        let before = model.cardCount(card.name, section: section)
        model.removeOne(card.name, section: section)
        if model.cardCount(card.name, section: section) < before { feedback = "Removed one \(card.name) from \(section)"; addError = nil }
        else { feedback = nil; addError = "Could not remove this card; check the draft." }
    }

    /// A search result as the deck's own cards show: a tap opens it, the corner adds it or takes it out.
    private func resultTile(_ card: NativeDeckMetadataCatalogue.Card) -> some View {
        let here = model.cardCount(card.name, section: section)
        let warning = model.needsSingletonReview(card.name, metadata: card, destination: section)
        return BinderSleeve(name: card.name, quantity: here, card: card,
                            notes: warning ? ["Already in playing deck, check the copy limit"] : [], picker: true,
                            addLabel: "Add \(card.name) to \(section)", removeLabel: "Remove one \(card.name) from \(section)",
                            tapLabel: "Inspect \(card.name)",
                            add: { addOne(card) }, remove: { removeOne(card) }, tap: { inspection = card })
                .binderContextMenu {
                    BinderMenuHeading(card.name)
                    BinderMenuButton(DeckStudioPlayText.cardDetails, systemImage: "info.circle") { inspection = card }
                }
    }

    private var localSearch: some View {
        List {
            VStack(spacing: 10) {
                HStack {
                    TextField("Card name or rules text", text: $query).textFieldStyle(GrimoireFieldStyle()).autocorrectionDisabled()
                        .focused($searchFocused).submitLabel(.search).onSubmit { searchFocused = false }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }
                            .accessibilityLabel("Clear collection search")
                    }
                    if embedded {
                        BinderMenu(accessibilityLabel: "Collection source, destination and filters") {
                            BinderMenuPick("Search source", selection: $source, options: [("Local", "Local catalogue"), ("Online", "Scryfall — online")])
                            BinderMenuPick("Add to", selection: $section, options: [("deck", "Main deck"), ("commanders", "Commander(s)"),
                                ("maybeboard", "Maybeboard"), ("sideboard", "Sideboard"), ("companions", "Companion")])
                            BinderMenuDivider()
                            BinderMenuButton(showEmbeddedFilters ? "Hide filters" : "Show filters", systemImage: "line.3.horizontal.decrease") { showEmbeddedFilters.toggle() }
                        } label: { BinderPlaque(square: true) { Image(systemName: "slider.horizontal.3") } }
                    }
                }
                if !embedded || showEmbeddedFilters {
                    Text(DeckStudioPlayText.searchHint)
                        .font(.caption2).foregroundStyle(DeckStudioPalette.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                // On by default once the deck has a commander, and visible so the limit is never a surprise.
                if colors != nil {
                    Toggle(DeckStudioPlayText.withinIdentity, isOn: $constrainIdentity).font(.caption)
                        .accessibilityIdentifier("deckStudio.search.identity")
                }
                if embedded {
                    if showEmbeddedFilters { filterFields }
                } else {
                    DisclosureGroup("Filters") { filterFields }.font(.caption)
                }
                if !embedded { DeckStudioArtworkInvitation() }
                if let addError { Text(addError).font(.caption).foregroundStyle(DeckStudioPalette.danger) }
                if let feedback { Text(feedback).font(.caption).foregroundStyle(DeckStudioPalette.success).accessibilityAddTraits(.updatesFrequently) }
            }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            if loading { ProgressView("Searching local cards") }
            if metadata == nil {
                DeckStudioNotice(title: "Local catalogue unavailable", message: "Close this editor and retry the catalogue from your library, or use online search for reference.")
            } else if !loading && results.isEmpty {
                BinderEmptyLeaf(title: "No matching cards", icon: "magnifyingglass", message: "Try another name or reset the filters.")
            }
            if cardLayout == "Grid" && !dynamicType.isAccessibilitySize {
                // The same full-art grid as the deck's own cards (Caleb, 2026-10-05). Each list row is one
                // row of cards: a lazy grid inside a single self-sizing list row sends the list into a
                // layout loop.
                let columns = max(2, Int((listWidth - 32 + 10) / 160))
                ForEach(Array(stride(from: 0, to: results.count, by: columns)), id: \.self) { start in
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(results[start..<min(start + columns, results.count)]) { resultTile($0).frame(maxWidth: .infinity) }
                        // A short last row keeps the tile width.
                        ForEach(0..<max(0, start + columns - results.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
            } else {
            ForEach(results) { card in
                HStack(spacing: 12) {
                    if !dynamicType.isAccessibilitySize {
                        DeckStudioArtwork(name: card.name).frame(width: embedded ? 36 : 52, height: embedded ? 50 : 73)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    Button { inspection = card } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(card.name).font(.subheadline.weight(.medium))
                            Text(card.typeLine ?? "Type unavailable").font(.caption).foregroundStyle(DeckStudioPalette.secondaryInk)
                            if let cost = card.manaCost { NativeDeckManaCost(cost: cost) }
                            if model.cardCount(card.name) > 0 {
                                Text("\(model.cardCount(card.name)) in deck · \(model.cardCount(card.name, section: section)) here").font(.caption2).foregroundStyle(DeckStudioPalette.success)
                            }
                            if model.needsSingletonReview(card.name, metadata: card, destination: section) {
                                Text("Already in playing deck · check copy limit").font(.caption2).foregroundStyle(DeckStudioPalette.warning)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Inspect \(card.name)")
                    VStack(spacing: 0) {
                    if model.cardCount(card.name, section: section) > 0 {
                        Button { removeOne(card) } label: { Image(systemName: "minus.circle").frame(width: 44, height: 44) }
                            .buttonStyle(.borderless).accessibilityLabel("Remove one \(card.name) from \(section)")
                    }
                    Button { addOne(card) } label: { Image(systemName: "plus.circle.fill").font(.title2).frame(width: 44, height: 44) }.buttonStyle(.borderless).accessibilityLabel("Add \(card.name) to \(section)")
                    }
                }.listRowBackground(DeckStudioPalette.surface)
            }
            }
            Text("\(results.count) matches\(results.count == 80 ? " · refine search for more" : "") · validate before playing")
                .font(.caption2).foregroundStyle(DeckStudioPalette.secondaryInk).listRowBackground(Color.clear).listRowSeparator(.hidden)
        }.listStyle(.plain).buttonStyle(.borderless).scrollContentBackground(.hidden).scrollDismissesKeyboard(.interactively)
            .contentMargins(.top, 0, for: .scrollContent)
            .accessibilityIdentifier("deckStudio.collection.list")
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
            .task(id: requestKey) { await search() }
    }
    private var filterFields: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Type")
                Spacer(minLength: 8)
                BinderMenuPicker(title: "Type", selection: $type, options: [("", "All types")]
                    + ["Creature", "Artifact", "Enchantment", "Instant", "Sorcery", "Land", "Planeswalker", "Battle"].map { ($0, $0) })
            }
            HStack { TextField("Min MV", text: $minMV).keyboardType(.decimalPad); TextField("Max MV", text: $maxMV).keyboardType(.decimalPad); TextField("Set code", text: $setCode).autocorrectionDisabled().textInputAutocapitalization(.characters) }.textFieldStyle(GrimoireFieldStyle())
            Button("Reset filters") { type = ""; minMV = ""; maxMV = ""; setCode = ""; constrainIdentity = true }
        }.padding(.vertical, 10)
    }
    private func search() async {
        guard let metadata else { return }
        loading = true; results = []; feedback = nil; addError = nil
        let captured = requestKey
        let lower = captured.min.isEmpty ? nil : Double(captured.min)
        let upper = captured.max.isEmpty ? nil : Double(captured.max)
        guard (captured.min.isEmpty || lower != nil) && (captured.max.isEmpty || upper != nil), lower.map({ $0.isFinite && $0 >= 0 }) ?? true,
              upper.map({ $0.isFinite && $0 >= 0 }) ?? true, lower == nil || upper == nil || lower! <= upper! else {
            results = []; addError = "Use a nonnegative mana-value range with the minimum no greater than the maximum."; loading = false; return
        }
        do {
            try await Task.sleep(for: .milliseconds(150))
            let loaded = await Task.detached(priority: .userInitiated) {
                DeckStudioCatalogueSearch.cards(in: metadata, query: captured.query, type: captured.type, allowedIdentity: captured.identity,
                    setCode: captured.set, minimumManaValue: lower, maximumManaValue: upper)
            }.value
            try Task.checkCancellation()
            results = loaded; loading = false; addError = nil
        } catch is CancellationError { } catch { loading = false }
    }
}

struct DeckStudioCardInspector: View {
    let name: String
    let metadata: NativeDeckMetadataCatalogue.Card?
    /// A deck row passes the printing it chose; elsewhere the player's choice for the name shows.
    var art: CardArtSelection = .active
    /// Set when the card could lead this deck and doesn't yet.
    var makeCommander: (() -> Void)? = nil
    /// From the deck's own page: how many copies it holds, and a step up or down.
    var copies: Int? = nil
    var change: ((Int) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    /// A double-faced card's other face, and whether it is the one showing.
    @State private var otherFace: DoubleFacedCards.Face?
    @State private var turned = false
    /// The art for the other face: the reverse of the row's chosen printing, or the card's default art.
    private var otherArt: CardArtSelection {
        switch art {
        case .exact(let printing?) where otherFace?.isBack == true: return .exactBack(printing)
        case .exact, .exactBack: return .exact(nil)
        case .active: return .active
        }
    }
    @ViewBuilder var body: some View {
        if LookSkin.look == .today { today } else { looked }
    }

    /// A new look: the card large on the page, then only what the print doesn't say or is too small to read.
    private var looked: some View {
        VStack(spacing: 0) {
            LookPanelHead(model: LookPanelHeadModel(title: turned ? otherFace?.name ?? name : name, close: { dismiss() }, closeIdentifier: "deckStudio.inspector.close"))
            ScrollView {
                VStack(spacing: 20) {
                    CardFlipView(flipped: turned && otherFace != nil) { artwork(name, art: art) } back: { if let otherFace { artwork(otherFace.name, art: otherArt) } }
                        .frame(maxWidth: 330, minHeight: 120, maxHeight: 460).contentShape(Rectangle())
                        .onTapGesture { if otherFace != nil { turned.toggle() } }
                    if otherFace != nil {
                        Button(String(localized: "Turn over")) { turned.toggle() }.buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 17)).accessibilityIdentifier("deckStudio.inspector.flip")
                    }
                    if let copies, let change {
                        HStack(spacing: 18) {
                            step("minus", "Remove one \(name)") { change(-1); if copies <= 1 { dismiss() } }.disabled(copies < 1)
                            Text("\(copies)").font(ArenaMenuStyle.title(34)).monospacedDigit().contentTransition(.numericText()).frame(minWidth: 44).accessibilityLabel("\(copies) in deck")
                            step("plus", "Add one \(name)") { change(1) }
                        }
                    }
                    if let makeCommander {
                        Button(String(localized: "Make commander")) { makeCommander(); dismiss() }.buttonStyle(ArenaButtonStyle(kind: .primary, fontSize: 18)).accessibilityIdentifier("deckStudio.makeCommander")
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack { Text(metadata?.typeLine ?? "").font(ArenaMenuStyle.font(17, .semibold)); Spacer(minLength: 8); ShowcaseCost(cost: metadata?.manaCost, size: 20) }
                        LookRule()
                        GameRulesText(source: metadata?.oracleText ?? "", cardName: name).font(ArenaMenuStyle.font(17, .regular)).textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden).mask(ArenaScrollFade(depth: 20))
        }
        .foregroundStyle(ArenaMenuStyle.text).tint(ArenaMenuStyle.gold)
        .background(PageGround(page: .settings)).presentationBackground { PageGround(page: .settings) }
        .preferredColorScheme(ArenaMenuStyle.scheme)
        .task(id: name) { otherFace = await DoubleFacedCards.shared.loadedOtherFace(of: name) }
    }

    private func step(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button { GameAudio.shared.play(.uiTap); action() } label: { LookIconFace(symbol: symbol).frame(width: 52, height: 52).background(LookWell(round: true)).contentShape(Circle()) }
            .buttonStyle(BrandPressStyle()).accessibilityLabel(label)
    }

    private var today: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    CardFlipView(flipped: turned && otherFace != nil) {
                        artwork(name, art: art)
                    } back: {
                        if let otherFace { artwork(otherFace.name, art: otherArt) }
                    }
                    .frame(maxWidth: 340, minHeight: 120, maxHeight: 420).frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { if otherFace != nil { turned.toggle() } }
                    if let otherFace {
                        Button(turned ? "Show front face" : (otherFace.isBack ? "Turn over to the back face" : "Turn over to the front face"),
                               systemImage: "arrow.triangle.2.circlepath") { turned.toggle() }
                            .buttonStyle(BinderPlaqueButtonStyle()).frame(maxWidth: .infinity)
                            .accessibilityIdentifier("deckStudio.inspector.flip")
                    }
                    Text(turned ? otherFace?.name ?? name : name).font(.title.weight(.bold))
                    if turned, let otherFace {
                        Text(otherFace.isBack ? "Back face of \(name). Its rules are printed on the card above." : "Front face of \(name).")
                            .font(.callout).foregroundStyle(DeckStudioPalette.secondaryInk)
                    }
                    if let copies, let change {
                        HStack(spacing: 10) {
                            Button(copies > 1 ? "Take one out" : "Take out", systemImage: "minus") { change(-1); if copies <= 1 { dismiss() } }
                                .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true)).disabled(copies < 1)
                                .accessibilityLabel("Remove one \(name)")
                            Text("\(copies) in deck").font(ArenaMenuStyle.font(14)).foregroundStyle(ArenaMenuStyle.dim).monospacedDigit()
                            Button("Add one", systemImage: "plus") { change(1) }
                                .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                                .accessibilityLabel("Add one \(name)")
                        }
                    }
                    DeckStudioArtworkInvitation()
                    Text(metadata?.typeLine ?? "Type not in the loaded catalogue").font(.headline)
                    if let cost = metadata?.manaCost { NativeDeckManaCost(cost: cost) }
                    GameRulesText(source: metadata?.oracleText ?? "Text unavailable in the bundled metadata.", cardName: name).textSelection(.enabled)
                    if let makeCommander {
                        Button("Make commander", systemImage: "crown") { makeCommander(); dismiss() }
                            .buttonStyle(BinderPlaqueButtonStyle()).frame(maxWidth: .infinity)
                            .accessibilityIdentifier("deckStudio.makeCommander")
                    }
                    Text("Bundled selected-printing metadata. Rules and legality follow the installed XMage version.").font(.caption).foregroundStyle(DeckStudioPalette.secondaryInk)
                    DeckStudioScryfallReference(name: name)
                }.padding(24)
            }
                .binderLeaf("Card details", trailing: BinderLeafAction(title: "Done", identifier: "deckStudio.inspector.close") { dismiss() })
        }.foregroundStyle(DeckStudioPalette.ink).preferredColorScheme(ArenaMenuStyle.scheme).grimoirePage(.loose)
        .task(id: name) { otherFace = await DoubleFacedCards.shared.loadedOtherFace(of: name) }
    }
    private func artwork(_ name: String, art: CardArtSelection) -> some View {
        NativeCardArtworkView(name: name, variant: .inspection, art: art) { _, _ in DeckStudioNotice(title: name, message: "Artwork is optional. Card text remains available offline.", icon: "rectangle.portrait") }
    }
}
