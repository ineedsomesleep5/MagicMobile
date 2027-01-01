import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct DeckStudioWorkspaceScreen: View {
    @StateObject private var model: DeckStudioEditorModel
    @StateObject private var browser = DeckStudioEDHRECModel()
    @StateObject private var combos = DeckStudioComboModel()
    @StateObject private var validation = DeckStudioValidationState()
    @StateObject private var deckData = DeckStudioDeckData()
    /// The deck's combos and price estimate, worked out again when the draft or the data changes.
    @State private var facts = DeckStudioDeckFacts()
    let metadata: NativeDeckMetadataCatalogue?
    let resolver: OnDeviceDeckResolver?
    @ObservedObject private var play: DeckStudioPlaySelection
    @Environment(\.dismiss) private var dismiss
    @Environment(\.grimoireClose) private var grimoireClose
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var compactLandscape: Bool { verticalSizeClass == .compact && !dynamicType.isAccessibilitySize }
    /// Sideways the book lies open as a spread: two pages, each with its own content.
    @State private var wide = UIScreen.main.bounds.width > UIScreen.main.bounds.height
    private var spread: Bool { wide && !dynamicType.isAccessibilitySize }   // Grimoire.isSpread
    @State private var tab = "Cards"
    /// The sideways title plate's quick check, folded into a chip until tapped.
    @State private var spreadQuickCheck = false
    /// An upright chapter change waiting to land on the chapter's top.
    @State private var landingTab: String?
    @State private var pageViewport: CGFloat = 0
    @State private var ideas = "Suggested"
    @State private var query = ""
    @State private var grouping = "Type"
    /// The kind of card the make-up chips show; nil shows every card.
    @State private var makeup: DeckMakeup?
    @State private var heroScroll = DeckHeroScroll()
    @State private var sorting = "Mana value"
    @State private var sectionFilter = ""
    @State private var colorFilter = ""
    @State private var listFilter: DeckStudioListFilter?
    @State private var showCommanderFirst = false
    @State private var offeredCommanderFirst = false
    @State private var showTextEditor = false
    @State private var listCopied = false
    @State private var selecting = false
    @State private var selection: Set<UUID> = []
    @State private var showBulkQuantity = false
    @State private var bulkQuantity = ""
    @State private var confirmBulkRemove = false
    @State private var rolePreferences = DeckStudioRolePreferences()
    /// The book shows a deck as its cards' full art (Caleb, 2026-10-05); the list is one tap away.
    @AppStorage("deckStudio.cards.layout.v1") private var cardLayout = "Grid"
    @State private var showSearch = false
    @State private var showValidation = false
    @State private var showCommander = false
    @State private var showBasics = false
    @State private var showBracket = false
    /// The player's own call for this deck, kept with the setup screen's (DeckBracketPreference) once the deck is saved.
    @State private var declaredBracket: CommanderBracket?
    @State private var replacement: NativeDeckRow?
    /// The row whose artwork is being chosen.
    @State private var artworkRow: NativeDeckRow?
    @State private var inspection: InspectedCard?
    @State private var confirmClose = false
    @State private var showRename = false
    @State private var showArtworkPreferences = false
    @FocusState private var deckSearchFocused: Bool
    /// The binder's two shelves: the deck's own cards, or every card there is to add (Caleb, 2026-10-06).
    @State private var shelf: BinderShelf = .deck
    /// The rail's mana value coins, for both shelves; none lit shows every card.
    @State private var manaFilter: Set<Int> = []
    @State private var catalogueQuery = ""
    @State private var catalogueType = ""
    @State private var withinIdentity = true
    init(library: DeckLibraryStore, record: DeckLibraryRecord?, included: Bool,
         metadata: NativeDeckMetadataCatalogue?, resolver: OnDeviceDeckResolver?, play: DeckStudioPlaySelection) {
        _model = StateObject(wrappedValue: DeckStudioEditorModel(library: library, record: record, included: included, defaults: MagicMobilePreferences.current))
        self.metadata = metadata; self.resolver = resolver; self.play = play
    }
    private struct InspectedCard: Identifiable { let name: String; var art: CardArtSelection = .active; var row: UUID? = nil; var id: String { name } }
    /// Inside the book, leaving turns the page back to the library.
    private func leave() { if let grimoireClose { grimoireClose() } else { dismiss() } }
    /// The deck's chapters. There is no Playtest chapter (Caleb, 2026-10-06): a game against the AI is the
    /// playtest, and the game history lives in the player's profile.
    private static let chapters = ["Cards", "Ideas", "Analysis"]
    /// A chapter change turns the page: forward for a later chapter, back for an earlier one.
    private func chooseTab(_ destination: String) {
        guard destination != tab else { return }
        let forward = (Self.chapters.firstIndex(of: destination) ?? 0) > (Self.chapters.firstIndex(of: tab) ?? 0)
        GrimoireStage.shared.turnPage(forward: forward) { tab = destination }
    }
    /// A swipe turns to the next chapter or the one before; back past the first chapter is the
    /// library's page again (asking about unsaved changes first, like Done).
    private func turnChapter(by step: Int) {
        guard let index = Self.chapters.firstIndex(of: tab) else { return }
        if Self.chapters.indices.contains(index + step) { chooseTab(Self.chapters[index + step]) }
        else if step < 0, grimoireClose != nil { if model.isDirty { confirmClose = true } else { leave() } }
    }
    private var deck: DeckList? { try? model.draft.deck() }
    private var signature: DeckStudioDeckSignature? {
        guard let deck, let resolver else { return nil }
        return try? DeckStudioPlayProjection(deck).signature(resolver)
    }
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
            let split = geometry.size.width >= 700 && !dynamicType.isAccessibilitySize && !model.readOnly
            if spread {
                spreadWorkspace(size: geometry.size)
            } else {
                // Upright: the commander's art behind the top of the page, the head on it as glass, and the chapters.
                if verticalSizeClass != .compact && !split {
                    VStack(spacing: 0) {
                        heroBar.zIndex(1)
                        portraitScrollingWorkspace(height: geometry.size.height - 70)
                            .overlay(alignment: .top) { DeckPinnedChapters(scroll: heroScroll, showsSection: tab == "Cards") { chapterStrip } }
                    }
                    .background { heroArt.ignoresSafeArea() }
                } else {
                    BinderPage(gutter: .leading) {
                        VStack(spacing: 0) {
                            binderBar()
                            chapterStrip
                            compactWorkspace(split: split, size: geometry.size)
                        }
                    }
                    .padding(.horizontal, 4).padding(.vertical, 2)
                }
            }
            }
            .binderScreen()
            .toolbar(.hidden, for: .navigationBar)
            .deckStudioPlayFeedback(play, deckID: model.playDeckID, validation: validation, fix: fixDeck)
            .sheet(isPresented: $showSearch) {
                cardSearch(embedded: false)
            }
            .sheet(item: $inspection) { item in
                DeckStudioCardInspector(name: item.name, metadata: metadata?.card(named: item.name), art: item.art,
                                        makeCommander: model.commanderOffer(metadata?.card(named: item.name)),
                                        copies: model.readOnly ? nil : item.row.map { id in model.draft.rows.first { $0.id == id }?.quantity ?? 0 },
                                        change: item.row.map { id in { model.quantity(id: id, delta: $0) } })
            }
            .sheet(item: $artworkRow) { row in
                DeckStudioArtworkPicker(name: row.cardName, current: row.printing) { model.setPrinting(id: row.id, $0) }
            }
            .sheet(isPresented: $showCommanderFirst) {
                DeckStudioCommanderFirstPicker(metadata: metadata) { name in
                    model.change { try DeckStudioEditorOperations.startWithCommander(in: &$0, name: name) }
                }
            }
            .sheet(isPresented: $showTextEditor) {
                DeckStudioTextEditorSheet(draft: model.draft) { expected, next in
                    guard expected == model.draft else { return false }
                    return model.change { $0 = next }
                }
            }
            .binderConfirm(DeckStudioPlayText.setQuantity, isPresented: $showBulkQuantity, message: DeckStudioPlayText.quantityMessage) {
                TextField("Quantity", text: $bulkQuantity).keyboardType(.numberPad)
                    .font(ArenaMenuStyle.title(17, .semibold)).multilineTextAlignment(.center)
                    .padding(.vertical, 10).background(DeckStudioPalette.surfaceElevated, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Binder.brass, lineWidth: 1))
                Button("Apply") { applyBulkQuantity() }
            }
            .binderConfirm(DeckStudioPlayText.removeSelectedTitle, isPresented: $confirmBulkRemove, message: DeckStudioPlayText.removeSelectedMessage) {
                Button(DeckStudioPlayText.remove, role: .destructive) { removeSelection() }
            }
            .overlay(alignment: .top) {
                if listCopied {
                    BinderTag(text: DeckStudioPlayText.listCopied, material: .leather, accent: Color(red: 0.42, green: 0.85, blue: 0.40))
                        .padding(.top, 8).transition(.opacity).accessibilityAddTraits(.isStaticText)
                }
            }
            .task { await offerCommanderFirst() }
            .task(id: roleKey) { loadRolePreferences() }
            .task { await deckData.load() }
            .task(id: FactsInput(draft: model.draft, combos: deckData.combos != nil, prices: deckData.prices != nil)) {
                facts = DeckStudioDeckFacts.make(model.draft, metadata: metadata, data: deckData)
            }
            .onChange(of: tab) { _, value in if value == "Cards" { loadRolePreferences() } else { selecting = false; selection = [] } }
            // A fixed issue clears its filter, so the list never stays filtered to nothing.
            .onChange(of: model.draft) { _, _ in if let listFilter, listRows(listFilter).isEmpty { self.listFilter = nil } }
            .sheet(isPresented: $showCommander) { DeckStudioReplacementPicker(metadata: metadata, commander: true) { model.commander($0, keepOld: $1) } }
            .sheet(item: $replacement) { row in
                DeckStudioReplacementPicker(metadata: metadata, commander: false, colors: DeckStudioDraftPresentation.colors(model.draft, metadata: metadata)) { name, _ in model.replace(rowID: row.id, name: name) }
            }
            .fullScreenCover(isPresented: $showBracket) {
                DeckBracketSheet(deckName: model.draft.name.isEmpty ? "Untitled draft" : model.draft.name, report: report,
                                 declared: model.readOnly ? nil : Binding(get: { declaredBracket }, set: { declaredBracket = $0; keepBracket() }),
                                 fixedBracket: model.readOnly ? bracket : nil, commanders: Set(DeckStudioDraftPresentation.commanders(model.draft)),
                                 card: { metadata?.card(named: $0) }, takeOut: model.readOnly ? nil : { names in
                                     model.change { draft in draft.rows.removeAll { names.contains($0.cardName) && DeckStudioDraftPresentation.section($0) == "deck" } }
                                 })
                    // Over the deck, blurred: no sheet and no box.
                    .presentationBackground { PageVeil(haze: 0.5).ignoresSafeArea() }
            }
            .onAppear { declaredBracket = model.playDeckID.flatMap { DeckBracketPreference.declared($0, in: MagicMobilePreferences.current) } }
            .onChange(of: model.record?.id) { _, _ in keepBracket() }
            .sheet(isPresented: $showBasics) { DeckStudioBasicLandsSheet(draft: model.draft) { model.basics($0, expected: $1) } }
            .sheet(isPresented: $showValidation) {
                NavigationStack {
                    ScrollView { DeckStudioValidationPanel(state: validation, deck: deck, resolver: resolver, play: preparePlay).padding(20) }
                        .background(GrimoirePaper())
                        .binderLeaf("Validate deck", trailing: BinderLeafAction(title: "Done") { showValidation = false })
                }.preferredColorScheme(ArenaMenuStyle.scheme).grimoirePage(.loose)
            }
            .sheet(isPresented: $showRename) {
                NavigationStack {
                    GrimoireForm { TextField("Deck name", text: Binding(get: { model.draft.name }, set: { name in model.change { $0.name = name } })) }
                        .binderLeaf("Rename deck", trailing: BinderLeafAction(title: "Done", identifier: "deckStudio.rename.done") { showRename = false })
                }.presentationDetents([.medium]).preferredColorScheme(ArenaMenuStyle.scheme).grimoirePage(.loose)
            }
            .sheet(isPresented: $showArtworkPreferences) {
                NavigationStack {
                    GrimoireForm { NativeArtworkPreferenceView() }
                        .binderLeaf("Artwork & privacy", trailing: BinderLeafAction(title: "Done") { showArtworkPreferences = false })
                }.preferredColorScheme(ArenaMenuStyle.scheme).grimoirePage(.loose)
            }
            .binderConfirm("Save your changes?", isPresented: $confirmClose,
                           message: model.recoveryBlocked ? "Recovery is paused to preserve unreadable data. Save this deck before closing to keep your edits, or cancel to continue editing." : "Your existing saved deck is unchanged until you save. An incomplete deck can remain a local draft.") {
                Button("Save and close") { if model.save() != nil { leave() } }.disabled(!model.canSave)
                Button("Keep recovery draft and close") { if model.persistRecovery() { leave() } }.disabled(model.recoveryBlocked)
                Button("Discard unsaved changes and close", role: .destructive) { model.discardUnsavedChanges(); leave() }
            }
            .interactiveDismissDisabled(model.isDirty)
            .onChange(of: scenePhase) { _, phase in if phase != .active { model.persistRecovery(); browser.pause(); combos.cancel(); validation.cancelPending() } }
            .onChange(of: tab) { _, value in if value != "Ideas" { browser.pause() } }
            .onChange(of: ideas) { _, value in if value != "EDHREC", !spread { browser.pause() } }
            .onDisappear { model.persistRecovery(); browser.pause(); combos.cancel(); validation.cancelPending() }
            // The workspace's confirmations sit outside binderScreen(), so they get a host of their own.
            .binderOverlayHost()
        }.foregroundStyle(DeckStudioPalette.ink).tint(DeckStudioPalette.accent).preferredColorScheme(ArenaMenuStyle.scheme)
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { wide = $0 }
        .grimoireSwipe(next: { turnChapter(by: 1) }, previous: { turnChapter(by: -1) })
    }
    /// The binder's head on the leather: Done as a leather strap with a buckle, Save as a brass plaque,
    /// then the deck's tags and everything else.
    /// `done` false: sideways Done stands at the foot of the deck column instead, as in Arena's builder.
    private func binderBar(done: Bool = true) -> some View {
        HStack(spacing: 6) {
            if done { doneButton }
            Spacer(minLength: 2)
            if model.readOnly {
                Button("Edit a copy") { model.makeEditableCopy() }.buttonStyle(BinderPlaqueButtonStyle())
            } else {
                Button { model.save() } label: { Label("Save", sign: "square.and.arrow.down") }
                    .buttonStyle(BinderPlaqueButtonStyle()).disabled(!model.canSave)
                    .accessibilityIdentifier("deckStudio.save")
                if let room = fillRoom {
                    Button(room == 1 ? "Fill 1 card" : "Fill \(room) cards") { fill() }
                        .buttonStyle(BinderPlaqueButtonStyle()).accessibilityIdentifier("deckStudio.fill")
                }
            }
            DeckStudioOrganizationButton(recordID: model.record?.id, title: model.draft.name, binder: true).id(model.record?.id ?? "new")
            moreMenu()
        }
        // Written at the top of the page, like BinderHead.
        .padding(.horizontal, 6).padding(.top, 8).padding(.bottom, 4)
    }
    private var heroArt: some View {
        DeckHeroArt(commander: DeckStudioDraftPresentation.commanders(model.draft).first ?? "",
                    colors: DeckStudioDraftPresentation.colors(model.draft, metadata: metadata) ?? [],
                    art: .exact(DeckStudioDraftPresentation.commanderPrinting(model.draft)), scroll: heroScroll)
    }
    /// The upright head: back, Save while there is something to save, undo, and everything else.
    private var heroBar: some View {
        HStack(spacing: 8) {
            Button { if model.isDirty { confirmClose = true } else { leave() } } label: { Label("Done", sign: "chevron.left") }
                .buttonStyle(GlassRoundButtonStyle()).accessibilityIdentifier("deckStudio.close")
            Spacer(minLength: 0)
            if model.readOnly {
                Button("Edit a copy") { model.makeEditableCopy() }.buttonStyle(BinderPlaqueButtonStyle())
            } else {
                if model.canSave {
                    Button("Save") { model.save() }.buttonStyle(BinderPlaqueButtonStyle()).accessibilityIdentifier("deckStudio.save")
                }
                Button { model.undo() } label: { Label("Undo deck edit", sign: "arrow.uturn.backward") }
                    .buttonStyle(GlassRoundButtonStyle()).disabled(!model.history.canUndo)
            }
            DeckStudioOrganizationButton(recordID: model.record?.id, title: model.draft.name, glass: true).id(model.record?.id ?? "new")
            moreMenu(glass: true)
        }
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 2)
    }
    /// Fill to 100: shown while the deck has a commander and fewer than 100 cards.
    private var fillRoom: Int? {
        let room = DeckFill.room(model.draft)
        guard !model.readOnly, metadata != nil, room > 0, !DeckStudioDraftPresentation.commanders(model.draft).isEmpty else { return nil }
        return room
    }
    private func fill() {
        guard let metadata else { return }
        let bracket = bracket
        Task {
            guard let recommender = await DeckDataStore.shared.recommender(metadata), model.fill(metadata: metadata, recommender: recommender, bracket: bracket) else { return }
            shelf = .deck
            GameAudio.shared.play(.shuffle)
        }
    }
    private var doneButton: some View {
        Button("Done") { if model.isDirty { confirmClose = true } else { leave() } }
            .buttonStyle(BinderStrapButtonStyle())
            .accessibilityIdentifier("deckStudio.close")
    }
    /// The deck's chapters as Arena's tab strip under its head (the judge, 2026-10-22: no side rail of tiles). At the
    /// accessibility text sizes they are a menu instead (`workspaceTabs`).
    @ViewBuilder private var chapterStrip: some View {
        if !dynamicType.isAccessibilitySize {
            ArenaSegmented(options: Self.chapters.map { ($0, $0) }, selection: Binding(get: { tab }, set: chooseTab), stretch: true)
                .padding(.horizontal, 10)
        }
    }
    private func moreMenu(glass: Bool = false) -> some View {
        BinderMenu(accessibilityLabel: "More", identifier: "deckStudio.more") {
            let action = DeckStudioPlayAction(selection: play, model: model)
            BinderMenuButton(action.title, systemImage: "play.circle") {
                DeckStudioPlayAction.perform(play, model: model)
            }.disabled(!action.enabled)
            BinderMenuButton("Validate deck", systemImage: "checkmark.shield") { showValidation = true }
            BinderMenuButton("Change primary commander", systemImage: "crown") { showCommander = true }.disabled(model.readOnly || metadata == nil)
            BinderMenuButton("Basic lands", systemImage: "leaf") { showBasics = true }.disabled(model.readOnly)
            BinderMenuButton("Rename deck", systemImage: "pencil") { showRename = true }.disabled(model.readOnly)
            if glass && !model.readOnly { BinderMenuButton("Redo deck edit", systemImage: "arrow.uturn.forward") { model.redo() }.disabled(!model.history.canRedo) }
            BinderMenuButton("Artwork & privacy", systemImage: "photo") { showArtworkPreferences = true }
            BinderMenuDivider()
            if let deck, let text = try? DeckStudioTextExport.text(deck) { BinderMenuShare(title: "Export plain text", systemImage: "doc.plaintext", item: text) }
            else { BinderMenuNote("Plain text unavailable · use JSON to preserve this draft") }
            if let data = try? model.draft.exportJSON(), let json = String(data: data, encoding: .utf8) { BinderMenuShare(title: "Export native JSON", systemImage: "square.and.arrow.up", item: json) }
            BinderMenuButton(DeckStudioPlayText.editAsText, systemImage: "text.alignleft") { showTextEditor = true }.disabled(model.readOnly)
            if let deck, let list = try? DeckStudioTextExport.text(deck) {
                BinderMenuButton(DeckStudioPlayText.copyList, systemImage: "doc.on.doc") { copyList(list) }
            }
        } label: {
            if glass { GlassRound { Image(sign: "ellipsis") } } else { BinderPlaque(square: true) { Image(sign: "ellipsis") } }
        }
    }
    @ViewBuilder private var workspaceTabs: some View {
        if dynamicType.isAccessibilitySize {
            BinderMenuPicker(title: "Deck workspace", selection: Binding(get: { tab }, set: chooseTab), options: Self.chapters.map { ($0, $0) })
        }
    }
    /// The upright page's title on the commander's art: the name, how full it is, its bracket and combos, what it is made of.
    /// `artRoom` leaves the commander's face clear above the name.
    private func heroHeader(artRoom: CGFloat = 176) -> some View {
        let check = preflight
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Group {
                    if LookSkin.look != .today { LookDeckName(text: model.draft.name.isEmpty ? String(localized: "Untitled draft") : model.draft.name) } else {
                        Text(model.draft.name.isEmpty ? "Untitled draft" : model.draft.name)
                            .font(ArenaMenuStyle.title(31)).lineLimit(2).minimumScaleFactor(0.7)
                            .shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 5, y: 1)
                    }
                }
                .accessibilityAddTraits(.isHeader)
                ViewThatFits(in: .horizontal) { heroFacts(gauge: true); heroFacts(gauge: false) }
                .shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 3, y: 1)
            }
            if let room = fillRoom {
                Button(room == 1 ? "Fill the last card" : "Fill the other \(room) cards") { fill() }
                    .buttonStyle(ArenaButtonStyle(kind: .primary, fullWidth: true)).accessibilityIdentifier("deckStudio.fill")
            }
            if check.issueCount > 0 && !model.draft.rows.isEmpty { preflightBar }
        }
        .padding(.horizontal, 16)
        .padding(.top, artRoom)
    }
    /// "100 cards · 2 Battlecruiser · ✦ 3 combos"; the gauge gives way on a narrow phone.
    private func heroFacts(gauge: Bool) -> some View {
        HStack(spacing: 14) {
            if LookSkin.look == .ember { EmberCount(count: DeckStudioDraftPresentation.gameCount(model.draft)) } else {
                Text(CardCountText.label(DeckStudioDraftPresentation.gameCount(model.draft))).font(ArenaMenuStyle.font(15)).monospacedDigit().fixedSize()
                    .contentTransition(.numericText())
            }
            if !DeckStudioDraftPresentation.commanders(model.draft).isEmpty { bracketButton(gauge: gauge) }
            Spacer(minLength: 0)
            if !facts.complete.isEmpty {
                Button { chooseTab("Analysis") } label: {
                    Text("✦ \(facts.complete.count) \(facts.complete.count == 1 ? "combo" : "combos")").font(ArenaMenuStyle.font(14)).foregroundStyle(ArenaMenuStyle.gold)
                        .fixedSize().frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityIdentifier("deckStudio.combos")
            }
        }
    }
    private func bracketButton(gauge: Bool = true) -> some View {
        Button { GameAudio.shared.play(.uiOpen); showBracket = true } label: {
            HStack(spacing: 9) {
                Text("\(bracket.rawValue) \(bracket.name)").font(ArenaMenuStyle.font(15)).foregroundStyle(SwellStyle.bracket(Double(bracket.rawValue)))
            }
            .fixedSize().frame(minHeight: 30).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(bracket.title).accessibilityHint("Opens the bracket")
        .accessibilityIdentifier("deckStudio.bracket")
    }
    /// The upright Cards chapter's tools: the make-up, the search with its filter menu, and grid or list.
    private var heroTools: some View {
        VStack(alignment: .leading, spacing: 14) {
            if LookSkin.look == .ember, metadata != nil, !model.draft.rows.isEmpty { EmberCurve(bins: curveBins, chosen: $manaFilter) }
            if !model.draft.rows.isEmpty { DeckMakeupBar(kinds: DeckMakeup.count(makeupRows), shown: $makeup) }
            HStack(spacing: 8) {
                BinderSearchField(placeholder: "Search this deck", text: $query, identifier: "deckStudio.cards.search",
                                  clearLabel: "Clear deck search", focus: $deckSearchFocused)
                filterMenu(compact: true) { on in GlassRound { Image(sign: on ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease") } }
                Button { toggleLayout() } label: { Image(sign: cardLayout == "Grid" ? "list.bullet" : "square.grid.2x2") }
                    .buttonStyle(GlassRoundButtonStyle())
                    .accessibilityLabel(cardLayout == "Grid" ? DeckStudioPlayText.showAsList : DeckStudioPlayText.showAsGrid)
                    .accessibilityIdentifier("deckStudio.cards.layout")
            }
            if let listFilter {
                HStack {
                    Label(listFilter.title, sign: "exclamationmark.triangle").font(ArenaMenuStyle.font(13)).foregroundStyle(DeckStudioPalette.warning)
                    Spacer()
                    Button(DeckStudioPlayText.showAll) { self.listFilter = nil }.font(ArenaMenuStyle.font(13, .bold)).foregroundStyle(ArenaMenuStyle.gold)
                        .frame(minHeight: 44).accessibilityIdentifier("deckStudio.cards.showAll")
                }.accessibilityElement(children: .contain)
            }
        }
        .padding(.horizontal, 16)
    }
    private func kind(_ row: NativeDeckRow) -> DeckMakeup {
        let card = metadata?.card(named: row.cardName)
        return DeckMakeup.of(types: card?.types, roles: card?.roles ?? [])
    }
    private var makeupRows: [(kind: DeckMakeup, quantity: Int)] {
        model.draft.rows.filter { ["deck", "commanders"].contains(DeckStudioBoard.of($0)) }.map { (kind($0), $0.quantity) }
    }
    private var preflightBar: some View {
        DeckStudioPreflightBar(preflight: preflight, filter: Binding(get: { listFilter?.issue }, set: { value in
            listFilter = value.map(DeckStudioListFilter.quickCheck)
            if value != nil { tab = "Cards" }
        }), chooseCommander: { if !model.readOnly { showCommanderFirst = true } })
    }

    /// Sideways the binder lies open as a spread and each page has its own content: nothing runs across
    /// the fold (Caleb, 2026-10-05). Both pages run the binder's full height (Caleb, 2026-10-06: the head
    /// above the left page made the two pages look mismatched), so the head — Done, Save, tags, ⋯ — is
    /// written at the top of the left page. The left page carries the chapter's companion, the right page
    /// its main list, with the index tabs on its outer edge.
    ///
    ///     Cards     the compact title plate and the rail (shelf, search, tools, mana coins) | the cards
    ///     Ideas     combos                                                                | EDHREC
    ///     Analysis  the deck at a glance                                                  | roles
    @ViewBuilder private func spreadWorkspace(size: CGSize) -> some View {
        if tab == "Cards" {
            arenaBuilder
        } else {
            bookSpread
        }
    }

    /// Arena's deck builder held sideways (Caleb, 2026-10-22): the cards there are to add fill the left with their search
    /// and filters, and the deck stands on the right as a list under its name, count, curve and Play, with Done and Save
    /// at its head. A deck that cannot be edited shows its own cards on the left. The chapters stay down the edge.
    private var arenaBuilder: some View {
        HStack(alignment: .top, spacing: 6) {
            BinderPage {
                VStack(spacing: 0) {
                    binderRail(compact: true).padding(.top, 8)
                    ScrollView {
                        Group {
                            if model.readOnly { readOnlyCards } else { shelfContent }
                        }
                        .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 22)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .mask(ArenaScrollFade())
                    .accessibilityIdentifier(model.readOnly ? "deckStudio.cards.list" : "deckStudio.catalogue.list")
                }
            }
            BinderPage {
                VStack(spacing: 0) {
                    binderBar(done: false)
                    chapterStrip
                    if let error = model.error {
                        DeckStudioNotice(title: "Check this draft", message: error, icon: "exclamationmark.triangle")
                            .padding(.horizontal, 12).padding(.bottom, 6)
                    }
                    deckColumn
                }
            }
            .frame(width: 330)
        }
        .padding(.top, 4).padding(.bottom, 2)
        // Sideways the deck is always on the right, so the left is the collection; upright the page opens on the deck.
        .onAppear { if !model.readOnly { shelf = .all } }
        .onDisappear { shelf = .deck }
    }

    /// The deck as Arena's list: its name, commander art and count, the cards by type (count, name, cost; a tap shows
    /// the card, holding it opens its actions), the mana curve, and Play.
    private var deckColumn: some View {
        let check = preflight
        let rows = filteredRows(check)
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                DeckStudioArtwork(name: DeckStudioDraftPresentation.commanders(model.draft).first ?? "", hero: true,
                                  colors: DeckStudioDraftPresentation.colors(model.draft, metadata: metadata),
                                  art: .exact(DeckStudioDraftPresentation.commanderPrinting(model.draft)))
                    .frame(width: 44, height: 44).clipShape(Circle())
                    .overlay(Circle().strokeBorder(ArenaGlass.hairline, lineWidth: 1))
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.draft.name.isEmpty ? "Untitled draft" : model.draft.name)
                        .font(ArenaMenuStyle.font(16, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(DeckStudioDraftPresentation.commanders(model.draft).joined(separator: " • "))
                        .font(ArenaMenuStyle.font(11, .regular)).foregroundStyle(DeckStudioPalette.secondaryInk)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    factsLine
                }
                Spacer(minLength: 0)
                quickCheckChip
            }
            .padding(.horizontal, 12).padding(.bottom, 6)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("deckStudio.deckHeader")
            if spreadQuickCheck { preflightBar.padding(.horizontal, 12).padding(.bottom, 6) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if model.draft.rows.isEmpty {
                        BinderEmptyLeaf(title: "A deck of possibilities", icon: "plus.rectangle.on.rectangle",
                                        message: "Add your commander and cards from the left.")
                    }
                    ForEach(cardGroups(rows)) { group in
                        HStack {
                            ArenaCaps(text: group.title, size: 9.5)
                            Spacer()
                            Text("\(group.count)").font(ArenaMenuStyle.font(11, .bold)).monospacedDigit()
                                .foregroundStyle(DeckStudioPalette.secondaryInk)
                        }
                        .padding(.top, 10).padding(.bottom, 3)
                        ForEach(group.rows) { deckListRow($0) }
                    }
                    // The curve closes the list, so the list has the column's whole height (the judge, 2026-10-22).
                    if !model.draft.rows.isEmpty {
                        ArenaCaps(text: "Mana curve", size: 9.5).padding(.top, 14)
                        deckCurve.padding(.horizontal, 4).padding(.top, 4)
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 20)
            }
            .mask(ArenaScrollFade())
            .accessibilityIdentifier(model.readOnly ? "deckStudio.deckList" : "deckStudio.cards.list")
            // Done at the foot of the deck column with Play, as in Arena's builder (the judge, 2026-10-22, deckbuilder-1.png).
            HStack(spacing: 10) {
                doneButton
                DeckStudioPlayDeckButton(selection: play, model: model, compact: true)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .overlay(alignment: .top) { Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.35) }
        }
    }

    /// A deck that can't be edited, sideways: every card in one flowing grid, as Arena's collection fills its side (the
    /// list on the right already groups them by type).
    private var readOnlyCards: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96, maximum: 124), spacing: 10, alignment: .top)], alignment: .leading, spacing: 12) {
            ForEach(model.draft.rows) { row in gridTile(row, issues: []) }
        }
    }

    /// The deck as Arena's list of name bars under each type's heading, upright.
    private var readOnlyList: some View {
        LazyVStack(alignment: .leading, spacing: 2) {
            ForEach(cardGroups(filteredRows(preflight))) { group in
                HStack {
                    ArenaCaps(text: group.title, size: 9.5)
                    Spacer()
                    Text("\(group.count)").font(ArenaMenuStyle.font(11, .bold)).monospacedDigit()
                        .foregroundStyle(DeckStudioPalette.secondaryInk)
                }
                .padding(.top, 10).padding(.bottom, 3)
                ForEach(group.rows) { deckListRow($0) }
            }
        }
    }

    /// The main deck's nonland cards by mana value, 0 to 7 and more.
    private var curveBins: [Int] {
        var bins = Array(repeating: 0, count: 8)
        for row in model.draft.rows where DeckStudioDraftPresentation.section(row) == "deck" {
            guard let card = metadata?.card(named: row.cardName), let types = card.types, !types.contains("LAND"),
                  let value = card.manaValue else { continue }
            bins[min(7, max(0, Int(value)))] += row.quantity
        }
        return bins
    }
    /// Arena's small mana curve under the list: the main deck's nonland cards by mana value, 0 to 7+.
    private var deckCurve: some View {
        let bins = curveBins
        let top = max(1, bins.max() ?? 1)
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(0..<8, id: \.self) { bin in
                VStack(spacing: 2) {
                    Text("\(bins[bin])").font(ArenaMenuStyle.label(8.5, .bold)).monospacedDigit()
                        .foregroundStyle(ArenaMenuStyle.dim).opacity(bins[bin] == 0 ? 0 : 1)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(LinearGradient(colors: [ArenaMenuStyle.gold, ArenaMenuStyle.gold.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                        .frame(height: max(2, 30 * CGFloat(bins[bin]) / CGFloat(top)))
                    Text(bin == 7 ? "7+" : "\(bin)").font(ArenaMenuStyle.label(9, .heavy)).foregroundStyle(ArenaMenuStyle.text.opacity(0.8))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 58, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mana curve")
        .accessibilityValue((0..<8).map { "\($0 == 7 ? "7 or more" : "\($0)"): \(bins[$0])" }.joined(separator: ", "))
    }

    /// One line of the deck list: how many, the name and the cost on a pane that fades to the right, with a minus and a
    /// plus at its end while the deck can be edited. A tap on the line shows the card; holding it opens its actions.
    private func deckListRow(_ row: NativeDeckRow) -> some View {
        HStack(spacing: 0) {
            BinderGuardedButton { inspect(row.cardName, art: .exact(row.printing)) } label: {
                HStack(spacing: 6) {
                    Text("\(row.quantity)").font(ArenaMenuStyle.font(12, .bold)).monospacedDigit()
                        .foregroundStyle(ArenaMenuStyle.gold).frame(width: 18, alignment: .trailing)
                    Text(row.cardName).font(ArenaMenuStyle.font(12.5, .semibold)).lineLimit(1)
                        .foregroundStyle(ArenaMenuStyle.text)
                    Spacer(minLength: 4)
                    if let cost = metadata?.card(named: row.cardName)?.manaCost, !cost.isEmpty {
                        NativeDeckManaCost(cost: cost).scaleEffect(0.8, anchor: .trailing)
                    }
                }
                .padding(.leading, 8).padding(.trailing, model.readOnly ? 8 : 2).frame(height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Inspect \(row.cardName), quantity \(row.quantity)")
            .binderContextMenu { cardActions(row) }
            if !model.readOnly {
                deckListStep("minus", label: "Remove one \(row.cardName)") { model.quantity(id: row.id, delta: -1) }
                deckListStep("plus", label: "Add one \(row.cardName)") { model.quantity(id: row.id, delta: 1) }
            }
        }
        .background(LinearGradient(colors: [ArenaMenuStyle.veil(0.09), ArenaMenuStyle.veil(0.02)], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 5))
    }
    private func deckListStep(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(sign: symbol).font(.system(size: 10, weight: .heavy)).foregroundStyle(ArenaMenuStyle.gold)
                .frame(width: 28, height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var bookSpread: some View {
        HStack(alignment: .top, spacing: 6) {
            BinderPage(gutter: .trailing) {
                VStack(spacing: 0) {
                    binderBar()
                    chapterStrip
                    if let error = model.error {
                        DeckStudioNotice(title: "Check this draft", message: error, icon: "exclamationmark.triangle")
                            .padding(.horizontal, 12).padding(.bottom, 6)
                    }
                    Group {
                        switch tab {
                        case "Cards":
                            ScrollView {
                                VStack(spacing: 10) {
                                    spreadHeader.padding(.horizontal, 12)
                                    binderRail(compact: true)
                                }.padding(.top, 2).padding(.bottom, 12)
                            }
                        case "Ideas":
                            VStack(spacing: 10) {
                                GrimoireChoice(title: "Ideas source", options: [("Suggested", "Suggested"), ("Combos", "Combos")],
                                               selection: Binding(get: { ideas == "Combos" ? "Combos" : "Suggested" }, set: { ideas = $0 }))
                                    .padding(.horizontal, 16)
                                if ideas == "Combos" { combosPanel(embedded: false) }
                                else { ScrollView { offlineIdeas.padding(16) }.accessibilityIdentifier("deckStudio.ideas.list") }
                            }
                        default:
                            ScrollView {
                                DeckStudioAnalysisContent(draft: model.draft, metadata: metadata, curveOnly: false, inspect: inspect, facts: facts).padding(16)
                            }
                        }
                    }
                    // Each chapter starts at the top of both pages.
                    .id(tab)
                }
            }
            BinderPage(gutter: .leading) {
                Group {
                    switch tab {
                    case "Cards":
                        cardsTab(showAddButton: true, rail: false)
                    case "Ideas":
                        DeckStudioEDHRECPanel(model: browser, commanders: DeckStudioDraftPresentation.commanders(model.draft))
                    default:
                        ScrollView {
                            DeckStudioRoleInsightsView(draft: model.draft, metadata: metadata, contextID: model.record?.id, inspect: inspect).padding(16)
                        }.accessibilityIdentifier("deckStudio.analysis.list")
                    }
                }
                .id(tab)
            }
        }
        .padding(.top, 4).padding(.bottom, 2)
    }

    /// The title plate for a sideways page, where height is short: the commander's art beside the name,
    /// colours, the gauge and the save state, then Play beside the quick check, which opens on a tap.
    /// Everything shows whole (Caleb, 2026-10-06: no cut-off text or commander art on the left page).
    private var spreadHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                DeckStudioArtwork(name: DeckStudioDraftPresentation.commanders(model.draft).first ?? "", art: .exact(DeckStudioDraftPresentation.commanderPrinting(model.draft)))
                    .frame(width: 54, height: 75).clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Binder.brass, lineWidth: 2))
                    .overlay { BinderCorners(size: 11, style: .card).allowsHitTesting(false) }
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.draft.name.isEmpty ? "Untitled draft" : model.draft.name)
                        .font(ArenaMenuStyle.title(20)).lineLimit(1).minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                    HStack(spacing: 6) {
                        DeckStudioColorIdentity(colors: DeckStudioDraftPresentation.colors(model.draft, metadata: metadata))
                        Text(DeckStudioDraftPresentation.commanders(model.draft).joined(separator: " • "))
                            .font(ArenaMenuStyle.font(12, .regular)).lineLimit(1).minimumScaleFactor(0.8)
                            .foregroundStyle(DeckStudioPalette.secondaryInk)
                    }
                    BinderGauge(count: DeckStudioDraftPresentation.gameCount(model.draft))
                    factsLine
                    // "Edit a copy" already says an included deck is read-only.
                    if !model.readOnly {
                        Text(model.saveLabel).font(ArenaMenuStyle.font(11, .regular)).foregroundStyle(DeckStudioPalette.secondaryInk).lineLimit(1)
                    }
                }
            }
            HStack(spacing: 8) {
                DeckStudioPlayDeckButton(selection: play, model: model, compact: true)
                quickCheckChip
            }
            if spreadQuickCheck {
                preflightBar.transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(10)
        .binderPlate()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deckStudio.deckHeader")
    }

    /// The quick check folded into one chip: the count and what it found. A tap opens the details.
    private var quickCheckChip: some View {
        let check = preflight
        return Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { spreadQuickCheck.toggle() }
        } label: {
            BinderChip(title: check.issueCount == 0 ? "No issues" : "\(check.issueCount) to check",
                       icon: check.issueCount == 0 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill", chosen: spreadQuickCheck)
                .fixedSize()
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Quick check: \(check.summary)")
        .accessibilityValue(spreadQuickCheck ? "Expanded" : "Collapsed")
    }

    /// One page that is not the upright scroll: an iPad held upright (the card search beside the deck's
    /// cards) or the accessibility text sizes held sideways.
    private func compactWorkspace(split: Bool, size: CGSize) -> some View {
        VStack(spacing: 0) {
            workspaceTabs.padding(.horizontal, 16).padding(.top, 8)
            if size.height > 500 {
                HStack(alignment: .bottom) { heroHeader(artRoom: 8); DeckStudioPlayDeckButton(selection: play, model: model).frame(width: 220).padding(.trailing, 16) }.padding(.vertical, 8)
            }
            if let error = model.error { DeckStudioNotice(title: "Check this draft", message: error, icon: "exclamationmark.triangle").padding(.horizontal, 16).padding(.bottom, 10) }
            if tab == "Cards" {
                HStack(spacing: 0) {
                    if split {
                        cardSearch(embedded: true).frame(width: size.width * 0.46)
                        Divider()
                    }
                    cardsTab(showAddButton: !split, rail: true)
                }
            }
            else if tab == "Ideas" { ideasTab() }
            else {
                ScrollView {
                    VStack(spacing: 16) {
                        DeckStudioAnalysisContent(draft: model.draft, metadata: metadata, curveOnly: false, inspect: inspect, facts: facts)
                        DeckStudioRoleInsightsView(draft: model.draft, metadata: metadata, contextID: model.record?.id, inspect: inspect)
                    }.padding(16)
                }
                // Each chapter starts at its top, as upright.
                .id(tab)
                .accessibilityIdentifier("deckStudio.analysis.list")
            }
        }
    }
    private func cardSearch(embedded: Bool) -> some View {
        DeckStudioCardSearch(metadata: metadata, colors: DeckStudioDraftPresentation.colors(model.draft, metadata: metadata), add: { model.add($0, section: $1, card: metadata?.card(named: $0)) }, resolver: resolver, model: model, embedded: embedded)
    }
    /// The Cards chapter on a page of its own: the rail (unless it is on the facing page), the shelf, and
    /// Quick Add floating over the foot of the page, with the cards running under it.
    private func cardsTab(showAddButton: Bool, rail: Bool) -> some View {
        VStack(spacing: 0) {
            if rail { binderRail().padding(.top, 10) }
            ScrollView {
                shelfContent.padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 16)
            }.scrollDismissesKeyboard(.interactively).accessibilityIdentifier("deckStudio.cards.list")
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !model.readOnly { cardsBottomBar(showAdd: showAddButton).padding(.top, 18).background(pageFade) }
            }
        }
    }

    /// The deck's own cards, or every card to add.
    @ViewBuilder private var shelfContent: some View {
        if shelf == .all && !model.readOnly {
            DeckStudioBinderCatalogue(metadata: metadata, model: model, filters: catalogueFilters, inspect: inspect)
        } else if model.readOnly && listFilter == nil && query.isEmpty {
            // Upright, a deck that can't be edited is Arena's deck list: name bars by type (the judge, 2026-10-22).
            readOnlyList
        } else {
            LazyVStack(alignment: .leading, spacing: 8) { cardSections }
        }
    }
    private var catalogueFilters: DeckStudioBinderCatalogue.Filters {
        .init(query: catalogueQuery, type: catalogueType, color: colorFilter, mana: manaFilter,
              identity: withinIdentity ? DeckStudioDraftPresentation.colors(model.draft, metadata: metadata) : nil)
    }

    /// Under the floating Quick Add: the page's own paper, fading in from clear so the cards slip under it
    /// (Caleb, 2026-10-06: no leather foot; the page runs from top to bottom).
    private var pageFade: some View {
        GrimoirePaper()
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.85), location: 0.35),
                                         .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Quick Add with Add cards, or the bulk actions while selecting. A narrow sideways page keeps the
    /// single Add cards button so the cards keep their height.
    @ViewBuilder private func cardsBottomBar(showAdd: Bool) -> some View {
        if selecting {
            DeckStudioBulkBar(count: liveSelection.count, move: moveSelection(to:),
                              setQuantity: { bulkQuantity = ""; showBulkQuantity = true },
                              remove: { confirmBulkRemove = true },
                              selectAll: { selection = Set(filteredRows(preflight).map(\.id)) })
                .padding(.horizontal, 12).padding(.bottom, 8)
                .background { GrimoirePaper(tone: .plate).clipShape(RoundedRectangle(cornerRadius: 10)) }
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Binder.brass, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
                .padding(.horizontal, 8).padding(.bottom, 6)
        } else if showAdd {
            if compactLandscape { addCardsButton }
            else {
                DeckStudioQuickAddBar(metadata: metadata, model: model, openSearch: { showSearch = true }, binder: true)
                    .padding(.horizontal, 12).padding(.bottom, 10)
            }
        }
    }

    /// Every upright chapter shares one scroll down the page: the title plate leaves the page as it
    /// scrolls, and the chapters stay on the index tabs at the binder's edge. A chapter change lands
    /// on the chapter's own top, with the title plate scrolled away.
    private func portraitScrollingWorkspace(height: CGFloat) -> some View {
        // Ideas and Analysis fill at least the page, so the plate can always scroll away and a chapter
        // change always lands in the same place.
        // The visible page above the Done and Play bar, plus a little room for the landing scroll, so a
        // short chapter scrolls the plate away but never its own first row (the Ideas source).
        let content = max(0, pageViewport > 0 ? pageViewport + 24 : height)
        return ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // A container keeps the header's own identifiers (deckStudio.play, the quick
                // check); an identifier on a plain stack would replace every child's.
                heroHeader().padding(.bottom, 8)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("deckStudio.deckHeader")
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { [heroScroll] in heroScroll.titleHeight = $0 }
                if let error = model.error {
                    DeckStudioNotice(title: "Check this draft", message: error, icon: "exclamationmark.triangle")
                        .padding(.horizontal, 12).padding(.bottom, 10)
                }
                workspaceTabs.padding(.horizontal, 16).padding(.bottom, 8)
                DeckStudioTabsLanding(tab: tab, landing: $landingTab, proxy: proxy)
                chapterStrip.padding(.horizontal, 6).padding(.bottom, 16)
                switch tab {
                case "Cards":
                    heroTools.padding(.bottom, 14)
                    LazyVStack(alignment: .leading, spacing: 8) { cardSections }.padding(.horizontal, 16).padding(.bottom, 16)
                        .onChange(of: cardGroups(filteredRows(preflight)).map { "\($0.title)|\($0.count)" }, initial: true) { [heroScroll] _, parts in
                            heroScroll.holds(parts.map { part in let cut = part.split(separator: "|"); return (String(cut[0]), Int(cut[1]) ?? 0) })
                        }
                case "Ideas":
                    // The combo results keep their own lazy stack inside this plain one.
                    ideasTab(embedded: true, viewport: content).padding(.top, 4)
                        .frame(minHeight: content, alignment: .top)
                default:
                    VStack(spacing: 36) {
                        DeckStudioAnalysisContent(draft: model.draft, metadata: metadata, curveOnly: false, inspect: inspect, facts: facts)
                        DeckStudioRoleInsightsView(draft: model.draft, metadata: metadata, contextID: model.record?.id, inspect: inspect)
                    }.padding(16).padding(.top, 6).frame(minHeight: content, alignment: .top)
                }
            }
            // The page itself is measured: the lazy stack lets the title go once it is off the screen.
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .scrollView).minY } action: { [heroScroll] in heroScroll.moved($0) }
        }
        .scrollDismissesKeyboard(.interactively)
        // The page fades at its foot rather than cutting a row of cards (the judge, 2026-10-22).
        .mask(ArenaScrollFade(depth: model.readOnly ? 36 : 0))
        .accessibilityIdentifier(Self.listIdentifiers[tab] ?? "deckStudio.analysis.list")
        // Measured inside the Done and Play bar's inset, so this is already the visible page.
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageViewport = $0 }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if tab == "Cards" && selecting { cardsBottomBar(showAdd: false) }
                // While you type, the cards have the room above the keyboard.
                if !deckSearchFocused { heroFoot }
            }
        }
        }
        // The chapter's lazy stack is rebuilt when the chapter changes, so the previous chapter's rows
        // never linger; the reader is rebuilt with it, so a landing scrolls only this chapter's view.
        .id(tab)
        .onChange(of: tab) { _, value in landingTab = value; heroScroll.forgetHeadings() }
    }
    /// Add, Combos and Play along the foot.
    private var heroFoot: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous)
        return HStack(spacing: 9) {
            if !model.readOnly {
                Button { showSearch = true } label: { Label("Add", sign: "plus").frame(maxWidth: .infinity) }
                    .buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 16, fullWidth: true))
                    .accessibilityLabel(DeckStudioPlayText.addCards).accessibilityIdentifier("deckStudio.addCards")
            }
            Button { ideas = "Combos"; chooseTab("Ideas") } label: { Text("Combos").frame(maxWidth: .infinity) }
                .buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 16, fullWidth: true))
                .accessibilityIdentifier("deckStudio.foot.combos")
            DeckStudioPlayDeckButton(selection: play, model: model, short: true)
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 6)
        .background {
            if LookSkin.look == .today {
                shape.fill(LookSkin.current.glassTop).shadow(color: .black.opacity(0.6), radius: 16, y: -6).ignoresSafeArea(edges: .bottom)
            } else {
                LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0), location: 0), .init(color: ArenaGlass.ground.opacity(0.95), location: 0.34)], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -26).ignoresSafeArea(edges: .bottom).allowsHitTesting(false)
            }
        }
    }
    private static let listIdentifiers = ["Cards": "deckStudio.cards.list", "Ideas": "deckStudio.ideas.list",
                                          "Analysis": "deckStudio.analysis.list"]

    private var addCardsButton: some View {
        Button { showSearch = true } label: { Label(DeckStudioPlayText.addCards, sign: "plus").frame(maxWidth: .infinity) }
            .buttonStyle(BinderPlaqueButtonStyle()).padding(.horizontal, 12).padding(.bottom, 8)
            .accessibilityIdentifier("deckStudio.addCards")
    }

    /// The binder's brass rail (Caleb, 2026-10-06: keep the mana filter and the other filters, and choose
    /// between the deck's cards and cards to add): which shelf, the search, the tools, and the mana
    /// value coins. It is a plain row of the page, never a pinned header (flexible things laid out in a
    /// lazy list's pinned header kept that list re-measuring; see GRIMOIRE.md).
    /// `compact` (a sideways page) puts the shelf switch, as symbols, beside the search.
    private func binderRail(compact: Bool = false) -> some View {
        // Sideways the field is narrow: a one-word placeholder, never cut short (the judge, 2026-10-22).
        let search = BinderSearchField(placeholder: compact ? "Search" : (shelf == .all ? "Search all cards" : "Search this deck"),
                                       text: shelf == .all ? $catalogueQuery : $query,
                                       identifier: shelf == .all ? "deckStudio.catalogue.search" : "deckStudio.cards.search",
                                       clearLabel: shelf == .all ? "Clear card search" : "Clear deck search",
                                       focus: $deckSearchFocused)
        return BinderRail {
            VStack(spacing: compact ? 6 : 8) {
                if compact {
                    // Sideways, Arena's one filter line: the shelf, the search, then the tools and mana values running on
                    // to the right (the judge, 2026-10-22, deckbuilder-1.png), so the cards keep the pane.
                    HStack(spacing: 8) {
                        if !model.readOnly { BinderShelfSwitch(shelf: $shelf, compact: true) }
                        search.frame(minWidth: 130, maxWidth: 150)
                        // Mana values first, so 0 to 7+ all show; the tools run on after them.
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                BinderManaFilter(selection: $manaFilter).fixedSize()
                                railTools(compact: true)
                            }
                        }
                        .scrollIndicators(.hidden)
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                                             startPoint: .leading, endPoint: .trailing))
                    }
                } else {
                    // Upright: the search, then the tools and mana values in one strip that runs on to the right.
                    if !model.readOnly { BinderShelfSwitch(shelf: $shelf) }
                    search
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            railTools(compact: true)
                            BinderManaFilter(selection: $manaFilter).fixedSize()
                        }
                        .padding(.horizontal, 2)
                    }
                    .scrollIndicators(.hidden)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                                         startPoint: .leading, endPoint: .trailing))
                }
                if let listFilter, shelf == .deck {
                    HStack {
                        Label(listFilter.title, sign: "exclamationmark.triangle").font(.caption.weight(.semibold))
                            .foregroundStyle(LookSkin.current.light ? DeckStudioPalette.warning : Color(red: 1, green: 0.78, blue: 0.45))
                        Spacer()
                        Button(DeckStudioPlayText.showAll) { self.listFilter = nil }.font(.caption.weight(.bold)).frame(minHeight: 44)
                            .foregroundStyle(LookSkin.current.light ? ArenaMenuStyle.text : TavernPalette.parchment)
                            .accessibilityIdentifier("deckStudio.cards.showAll")
                    }.accessibilityElement(children: .contain)
                }
            }
        }
        .padding(.horizontal, 10)
    }

    private func filterMenu<Face: View>(compact: Bool, @ViewBuilder face: @escaping (Bool) -> Face) -> some View {
        let deckShelf = shelf == .deck || model.readOnly
        let on = !colorFilter.isEmpty || !manaFilter.isEmpty || (deckShelf ? !sectionFilter.isEmpty : !catalogueType.isEmpty || !withinIdentity)
        return BinderMenu(accessibilityLabel: compact ? "Filters, grouping and layout" : "Filter", identifier: "deckStudio.cards.filter") {
            if deckShelf { deckFilterOptions } else { catalogueFilterOptions }
            if compact && deckShelf {
                BinderMenuDivider()
                BinderMenuPick("Group cards", selection: $grouping, options: Self.groupings.map { ($0, $0) })
                BinderMenuPick("Sort cards", selection: $sorting, options: Self.sortings.map { ($0, $0) })
                BinderMenuDivider()
                BinderMenuButton(cardLayout == "Grid" ? DeckStudioPlayText.showAsList : DeckStudioPlayText.showAsGrid, systemImage: cardLayout == "Grid" ? "list.bullet" : "square.grid.3x2") { toggleLayout() }
                if !model.readOnly { BinderMenuButton(selecting ? DeckStudioPlayText.doneSelecting : DeckStudioPlayText.selectCards, systemImage: "checkmark.circle") { toggleSelecting() } }
            }
        } label: { face(on) }
    }

    /// The rail's brass tools. Narrow, Group, Sort, the layout and Select move into Filter's menu.
    private func railTools(compact: Bool) -> some View {
        let deckShelf = shelf == .deck || model.readOnly
        return HStack(spacing: 0) {
            filterMenu(compact: compact) { on in
                BinderPlaque(square: true, on: on) { Image(sign: on ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease") }
            }
            .frame(maxWidth: .infinity)
            if !compact {
                BinderMenu(accessibilityLabel: "Group") { BinderMenuPick("Group cards", selection: $grouping, options: Self.groupings.map { ($0, $0) }) }
                    label: { BinderPlaque(square: true) { Image(sign: "square.stack.3d.up.fill") } }
                    .disabled(!deckShelf).frame(maxWidth: .infinity)
                BinderMenu(accessibilityLabel: "Sort") { BinderMenuPick("Sort cards", selection: $sorting, options: Self.sortings.map { ($0, $0) }) }
                    label: { BinderPlaque(square: true) { Image(sign: "arrow.up.arrow.down") } }
                    .disabled(!deckShelf).frame(maxWidth: .infinity)
                Button { toggleLayout() } label: { Image(sign: cardLayout == "Grid" ? "list.bullet" : "square.grid.3x2") }
                    .buttonStyle(BinderPlaqueButtonStyle(square: true)).disabled(!deckShelf)
                    .accessibilityLabel(cardLayout == "Grid" ? DeckStudioPlayText.showAsList : DeckStudioPlayText.showAsGrid)
                    .accessibilityIdentifier("deckStudio.cards.layout").frame(maxWidth: .infinity)
                if !model.readOnly {
                    Button { toggleSelecting() } label: { Image(sign: "checkmark.circle") }
                        .buttonStyle(BinderPlaqueButtonStyle(square: true, on: selecting)).disabled(!deckShelf)
                        .accessibilityLabel(selecting ? DeckStudioPlayText.doneSelecting : DeckStudioPlayText.selectCards)
                        .accessibilityIdentifier("deckStudio.cards.select").frame(maxWidth: .infinity)
                }
            }
            Button { model.undo() } label: { Image(sign: "arrow.uturn.backward") }
                .buttonStyle(BinderPlaqueButtonStyle(square: true)).disabled(!model.history.canUndo || model.readOnly)
                .accessibilityLabel("Undo deck edit").frame(maxWidth: .infinity)
            Button { model.redo() } label: { Image(sign: "arrow.uturn.forward") }
                .buttonStyle(BinderPlaqueButtonStyle(square: true)).disabled(!model.history.canRedo || model.readOnly)
                .accessibilityLabel("Redo deck edit").frame(maxWidth: .infinity)
        }
    }
    @ViewBuilder private var catalogueFilterOptions: some View {
        BinderMenuPick("Card type", selection: $catalogueType,
                       options: [("", "All types")] + ["Creature", "Artifact", "Enchantment", "Instant", "Sorcery", "Land", "Planeswalker", "Battle"].map { ($0, $0) })
        BinderMenuColorPick(selection: $colorFilter)
        if DeckStudioDraftPresentation.colors(model.draft, metadata: metadata) != nil {
            BinderMenuDivider()
            BinderMenuToggle(DeckStudioPlayText.withinIdentity, isOn: $withinIdentity)
        }
        BinderMenuDivider()
        BinderMenuButton("Clear filters", systemImage: "xmark.circle") { catalogueType = ""; colorFilter = ""; manaFilter = []; withinIdentity = true }
    }
    private static let groupings = ["Type", "Role", "Section", "Mana value", "Color", "Name"]
    private static let sortings = ["Name", "Quantity", "Mana value"]
    private func toggleLayout() { cardLayout = cardLayout == "Grid" ? "List" : "Grid" }
    private func toggleSelecting() {
        selecting.toggle(); selection = []
        if selecting { deckSearchFocused = false }
    }

    @ViewBuilder private var cardSections: some View {
                    let check = preflight
                    let rows = filteredRows(check)
                    if model.draft.rows.isEmpty { BinderEmptyLeaf(title: "A deck of possibilities", icon: "plus.rectangle.on.rectangle", message: "Add your commander and cards. Incomplete drafts are welcome.") }
                    else if rows.isEmpty {
                        BinderEmptyLeaf(title: "No matching cards", icon: "line.3.horizontal.decrease", message: "Clear the search or filters to see the full draft.")
                        Button("Clear search and filters") { query = ""; sectionFilter = ""; colorFilter = ""; manaFilter = []; listFilter = nil; makeup = nil }
                            .buttonStyle(DeckStudioButtonStyle(primary: false))
                    }
                    let groups = cardGroups(rows)
                    ForEach(groups) { group in
                        Section {
                            // The commander is one line, not a card beside a hole.
                            if cardLayout == "Grid", group.title != "Commander", LookSkin.look == .ember {
                                LazyVGrid(columns: EmberCardPlate.columns, alignment: .leading, spacing: 8) { ForEach(group.rows) { plateTile($0, issues: check.issues(for: $0.id)) } }
                            } else if cardLayout == "Grid", group.title != "Commander" {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 11, alignment: .top)], alignment: .leading, spacing: 11) {
                                    ForEach(group.rows) { gridTile($0, issues: check.issues(for: $0.id)) }
                                }
                            } else {
                                ForEach(group.rows) { cardRow($0, issues: check.issues(for: $0.id)) }
                            }
                        } header: {
                            DeckPartTitle(title: group.title, count: group.count, scroll: heroScroll)
                        }
                    }
    }
    @ViewBuilder private var deckFilterOptions: some View {
        BinderMenuPick("Section", selection: $sectionFilter,
                       options: [("", "All sections")] + Set(model.draft.rows.map(DeckStudioBoard.of)).sorted().map { ($0, $0.capitalized) })
        BinderMenuColorPick(selection: $colorFilter)
        BinderMenuPick("Mana value", selection: Binding(get: { manaFilter.count == 1 ? manaFilter.first : nil }, set: { manaFilter = $0.map { [$0] } ?? [] }),
                       options: [(Int?.none, "Any mana value")] + BinderManaFilter.values.map { (Optional($0), $0 == 7 ? "7 or more" : "\($0)") })
        BinderMenuDivider()
        BinderMenuButton("Clear filters", systemImage: "xmark.circle") { sectionFilter = ""; colorFilter = ""; manaFilter = []; listFilter = nil }
    }
    /// A card as a line of its art: a tap shows it (or chooses it while selecting), minus and plus at its end.
    private func cardRow(_ row: NativeDeckRow, issues: [DeckStudioPreflight.Issue]) -> some View {
        let card = metadata?.card(named: row.cardName), chosen = selection.contains(row.id)
        let note = issues.isEmpty ? (card == nil && metadata != nil ? "Unknown card" : nil) : issues.map(\.badge).joined(separator: ", ")
        return ZStack(alignment: .trailing) {
            BinderGuardedButton { if selecting { toggleSelection(row.id) } else { inspect(row) } } label: {
                ShowcaseRow(name: row.cardName, card: card, quantity: row.quantity, note: note, art: .exact(row.printing)) {
                    if selecting {
                        Image(sign: chosen ? "checkmark.circle.fill" : "circle").font(.system(size: 20)).foregroundStyle(chosen ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                            .frame(width: 34)
                    } else if !model.readOnly { Color.clear.frame(width: 72, height: 1) }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(selecting ? "\(row.cardName), quantity \(row.quantity)" : "Inspect \(row.cardName), quantity \(row.quantity)")
            .accessibilityAddTraits(chosen ? [.isSelected] : [])
            .binderContextMenu(enabled: !selecting) { cardActions(row) }
            if !selecting && !model.readOnly {
                HStack(spacing: 0) {
                    rowStep("minus", label: "Remove one \(row.cardName)") { model.quantity(id: row.id, delta: -1) }
                    rowStep("plus", label: "Add one \(row.cardName)") { model.quantity(id: row.id, delta: 1) }
                }
                .padding(.trailing, 6)
            }
        }
    }
    private func rowStep(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(sign: symbol).font(.system(size: 14, weight: .bold)).foregroundStyle(ArenaMenuStyle.text).shadow(color: ArenaMenuStyle.shade, radius: 2)
                .frame(width: 38, height: 50).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
    /// One card of the deck: a tap shows it, with taking it out there; a long press has everything else.
    private func gridTile(_ row: NativeDeckRow, issues: [DeckStudioPreflight.Issue]) -> some View {
        BinderSleeve(name: row.cardName, quantity: row.quantity, card: metadata?.card(named: row.cardName),
                     notes: issues.map(\.badge), selected: selecting ? selection.contains(row.id) : nil,
                     canEdit: !model.readOnly,
                     tapLabel: selecting ? "\(row.cardName), quantity \(row.quantity)" : "Inspect \(row.cardName), quantity \(row.quantity)",
                     art: .exact(row.printing),
                     add: { model.quantity(id: row.id, delta: 1) },
                     remove: { model.quantity(id: row.id, delta: -1) },
                     tap: { if selecting { toggleSelection(row.id) } else { inspect(row) } })
            .binderContextMenu(enabled: !selecting) { cardActions(row) }
    }
    /// The same card where a deck's cards are plates (Ember).
    private func plateTile(_ row: NativeDeckRow, issues: [DeckStudioPreflight.Issue]) -> some View {
        let card = metadata?.card(named: row.cardName)
        return BinderGuardedButton { if selecting { toggleSelection(row.id) } else { inspect(row) } } label: {
            EmberCardPlate(card: .init(name: row.cardName, colors: card?.colors ?? card?.colorIdentity ?? [], cost: card?.manaCost, creature: card?.types?.contains("CREATURE") == true,
                                       legendary: card?.typeLine?.contains("Legendary") == true),
                           quantity: row.quantity, noted: !issues.isEmpty, chosen: selecting ? selection.contains(row.id) : nil, art: .exact(row.printing))
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(selecting ? "\(row.cardName), quantity \(row.quantity)" : "Inspect \(row.cardName), quantity \(row.quantity)")
        .accessibilityValue(issues.map(\.badge).joined(separator: ", "))
        .accessibilityAddTraits(selecting && selection.contains(row.id) ? [.isSelected] : [])
        .binderContextMenu(enabled: !selecting) { cardActions(row) }
    }
    /// Long-press actions shared by list rows and grid tiles.
    @ViewBuilder private func cardActions(_ row: NativeDeckRow) -> some View {
        BinderMenuHeading(row.cardName)
        BinderMenuButton(DeckStudioPlayText.cardDetails, systemImage: "info.circle") { inspect(row.cardName, art: .exact(row.printing)) }
        if !model.readOnly {
            BinderMenuButton(DeckStudioPlayText.addOne, systemImage: "plus") { model.quantity(id: row.id, delta: 1) }
            BinderMenuButton(DeckStudioPlayText.removeOne, systemImage: "minus") { model.quantity(id: row.id, delta: -1) }
            BinderMenuButton(DeckStudioPlayText.chooseArtwork, systemImage: "photo.on.rectangle") { artworkRow = row }
            BinderMenuButton(DeckStudioPlayText.replaceCard, systemImage: "arrow.triangle.2.circlepath") { replacement = row }
            BinderMenuSubmenu(DeckStudioPlayText.moveTo, systemImage: "arrow.right.doc.on.clipboard") {
                ForEach(DeckStudioBulkBar.destinations, id: \.section) { destination in BinderMenuButton(destination.title) { model.move(id: row.id, to: destination.section) } }
            }
            BinderMenuDivider()
            BinderMenuButton(DeckStudioPlayText.removeRow, systemImage: "trash", role: .destructive) { model.remove(id: row.id) }
        }
    }
    private var preflight: DeckStudioPreflight { DeckStudioPreflight(draft: model.draft, metadata: metadata, resolver: resolver) }
    private func listRows(_ filter: DeckStudioListFilter, _ check: DeckStudioPreflight? = nil) -> Set<UUID> {
        filter.rows(check ?? preflight, draft: model.draft) { resolver?.canonicalCardName($0) }
    }
    private func filteredRows(_ check: DeckStudioPreflight) -> [NativeDeckRow] {
        let flagged = listFilter.map { listRows($0, check) }
        return model.draft.rows.filter { row in
            let card = metadata?.card(named: row.cardName)
            return (query.isEmpty || row.cardName.localizedCaseInsensitiveContains(query) || (card?.oracleText?.localizedCaseInsensitiveContains(query) ?? false)) &&
                (sectionFilter.isEmpty || DeckStudioBoard.of(row) == sectionFilter) &&
                (colorFilter.isEmpty || (colorFilter == "C" ? card?.colors?.isEmpty == true : card?.colors?.contains(colorFilter) == true)) &&
                BinderManaFilter.matches(card?.manaValue, manaFilter) &&
                (makeup == nil || makeup == kind(row)) &&
                (flagged == nil || flagged!.contains(row.id))
        }.sorted { a, b in
            // Lands after the spells, as a decklist reads.
            if sorting == "Mana value" { let left = kind(a) == .lands, right = kind(b) == .lands; if left != right { return right } }
            if sorting == "Quantity", a.quantity != b.quantity { return a.quantity > b.quantity }
            if sorting == "Mana value" { let left = metadata?.card(named: a.cardName)?.manaValue ?? .infinity, right = metadata?.card(named: b.cardName)?.manaValue ?? .infinity; if left != right { return left < right } }
            return a.cardName == b.cardName ? a.id.uuidString < b.id.uuidString : a.cardName < b.cardName
        }
    }
    private struct CardGroup: Identifiable {
        let title: String
        let order: Double
        var rows: [NativeDeckRow]
        /// Quantities, or unique cards for Role groups where one card can sit in several.
        var count: Int
        var id: String { title }
    }
    /// Commanders first, then main-deck groups, then the other boards. A Role group
    /// lists a card under every role it has.
    private func cardGroups(_ rows: [NativeDeckRow]) -> [CardGroup] {
        let roles = grouping == "Role"
            ? DeckStudioRoleGroups.membership(rows: rows.filter { DeckStudioBoard.of($0) == "deck" }, metadata: metadata, overrides: rolePreferences.overrides)
            : [:]
        var groups: [String: CardGroup] = [:]
        for row in rows {
            for (title, order) in groupKeys(row, roles: roles) {
                groups[title, default: CardGroup(title: title, order: order, rows: [], count: 0)].rows.append(row)
            }
        }
        return groups.values.map { group in
            var group = group
            let byRole = grouping == "Role" && DeckStudioRoleGroups.order.contains(group.title)
            group.count = byRole ? DeckStudioRoleGroups.uniqueCards(group.rows) : group.rows.reduce(0) { $0 + $1.quantity }
            return group
        }.sorted { $0.order == $1.order ? $0.title < $1.title : $0.order < $1.order }
    }
    private func groupKeys(_ row: NativeDeckRow, roles: [UUID: [String]]) -> [(String, Double)] {
        let section = DeckStudioBoard.of(row)
        if section == "commanders" { return [("Commander", -1)] }
        guard section == "deck" else { return [(section.capitalized, 2_000_000)] }
        let card = metadata?.card(named: row.cardName)
        switch grouping {
        case "Role":
            return (roles[row.id] ?? [DeckStudioRoleGroups.other]).map { title in
                (title, Double(DeckStudioRoleGroups.order.firstIndex(of: title) ?? DeckStudioRoleGroups.order.count))
            }
        case "Name", "Section": return [("Main deck", 1_000_001)]
        case "Mana value":
            guard let value = card?.manaValue else { return [("Unknown mana value", 1_000_001)] }
            return [("Mana value \(String(format: "%g", value))", min(value, 1_000_000))]
        case "Color": return [(card?.colors.map { colors in colors.isEmpty ? "Colorless" : ["W", "U", "B", "R", "G"].filter(colors.contains).joined(separator: " / ") } ?? "Unknown color", 1_000_001)]
        default:
            guard let types = card?.types else { return [("Unclassified", 1_000_001)] }
            // The order a deck list reads in; a card of two types stands with the first that fits.
            let kinds = [("LAND", "Lands", 7.0), ("CREATURE", "Creatures", 0), ("PLANESWALKER", "Planeswalkers", 1), ("ARTIFACT", "Artifacts", 2), ("ENCHANTMENT", "Enchantments", 3),
                         ("INSTANT", "Instants", 4), ("SORCERY", "Sorceries", 5), ("BATTLE", "Battles", 6)]
            return [kinds.first { types.contains($0.0) }.map { ($0.1, $0.2) } ?? ("Other cards", 1_000_001)]
        }
    }
    private var roleKey: String { "deckStudio.roles.v1." + (model.record?.id ?? "new") }
    /// Your own role reviews live with the Analysis tab's role insights.
    private func loadRolePreferences() { rolePreferences = (try? DeckStudioRolePreferences.load(key: roleKey)) ?? DeckStudioRolePreferences() }
    private func offerCommanderFirst() async {
        guard !offeredCommanderFirst, model.record == nil, !model.readOnly, !model.recovered, model.draft.rows.isEmpty else { return }
        offeredCommanderFirst = true
        // Let the workspace finish presenting before the picker slides over it.
        try? await Task.sleep(for: .milliseconds(350))
        guard model.draft.rows.isEmpty else { return }
        showCommanderFirst = true
    }
    private var liveSelection: Set<UUID> { selection.intersection(model.draft.rows.map(\.id)) }
    private func toggleSelection(_ id: UUID) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }
    private func moveSelection(to section: String) {
        let ids = liveSelection
        guard !ids.isEmpty else { return }
        model.change { try DeckStudioEditorOperations.moveRows(in: &$0, ids: ids, to: section) }
    }
    private func applyBulkQuantity() {
        let ids = liveSelection
        guard let value = Int(bulkQuantity.trimmingCharacters(in: .whitespaces)), (1...2000).contains(value) else {
            model.error = DeckStudioPlayText.quantityError; return
        }
        guard !ids.isEmpty else { return }
        model.change { try DeckStudioEditorOperations.setQuantity(in: &$0, ids: ids, quantity: value) }
    }
    private func removeSelection() {
        let ids = liveSelection
        guard !ids.isEmpty else { return }
        if model.change({ try DeckStudioEditorOperations.removeRows(in: &$0, ids: ids) }) { selection = [] }
    }
    private func copyList(_ text: String) {
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: text]], options: [.localOnly: true])
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { listCopied = true }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { listCopied = false }
        }
    }
    /// Combos or EDHREC. Embedded in the portrait scroll, neither panel has a ScrollView of its
    /// own, and the page keeps a bounded height: the viewport below the tabs, less the source
    /// picker and the browser controls above it.
    private func ideasTab(embedded: Bool = false, viewport: CGFloat = 0) -> some View {
        VStack(spacing: 12) {
            GrimoireChoice(title: "Ideas source", options: [("Suggested", "Suggested"), ("Combos", "Combos"), ("EDHREC", "EDHREC")],
                           selection: $ideas).padding(.horizontal, 20)
            if ideas == "Suggested" {
                if embedded { offlineIdeas.padding(.horizontal, 20) }
                else { ScrollView { offlineIdeas.padding(.horizontal, 20).padding(.bottom, 20) } }
            }
            else if ideas == "EDHREC" {
                DeckStudioEDHRECPanel(model: browser, commanders: DeckStudioDraftPresentation.commanders(model.draft),
                                      embedded: embedded, webHeight: max(320, viewport - 176))
                    .padding(.horizontal, embedded ? 16 : 0)
            }
            else if ideas == "Combos" { combosPanel(embedded: embedded).padding(.horizontal, embedded ? 20 : 0).padding(.top, 6) }
        }
    }
    private struct FactsInput: Equatable { let draft: NativeDeckDraft; let combos: Bool; let prices: Bool }
    /// "About $X" and "✦ N combos" under the deck's name; the chip opens Analysis, where the combos are listed.
    private var factsLine: some View {
        VStack(alignment: .leading, spacing: 6) {
            DeckStudioDeckFactsLine(facts: facts) { chooseTab("Analysis") }
            if !DeckStudioDraftPresentation.commanders(model.draft).isEmpty { bracketButton() }
        }
    }
    private var report: BracketReport {
        BracketRules.bundled.evaluate(cardNames: model.draft.rows.filter { ["deck", "commanders"].contains(DeckStudioDraftPresentation.section($0)) }.map(\.cardName))
    }
    /// The deck's bracket: its list's, or the player's own call for it.
    private var bracket: CommanderBracket { DeckBracketPreference.effective(minimum: report.minimum, declared: declaredBracket) }
    /// The offline ideas (web DeckStudio Ideas): without a commander, the commanders to start from; with one, the cards
    /// suggested for it by need, and the combos one card away.
    private var offlineIdeas: some View {
        VStack(alignment: .leading, spacing: 20) {
            if DeckStudioDraftPresentation.commanders(model.draft).isEmpty {
                if !model.readOnly {
                    DeckStudioCommanderPicker(metadata: metadata, choose: { name in
                        model.change { try DeckStudioEditorOperations.startWithCommander(in: &$0, name: name) }
                    }, inspect: inspect)
                }
            } else if let metadata {
                DeckRecommendations(draft: model.draft, metadata: metadata, near: facts.near, bracket: bracket,
                                    count: { model.cardCount($0, section: "deck") },
                                    add: model.readOnly ? nil : { model.add($0) }, remove: { model.removeOne($0, section: "deck") },
                                    swap: model.readOnly ? nil : { model.swap($0, for: $1) },
                                    swapMany: model.readOnly ? nil : { model.swap($0.map { (old: $0.0, new: $0.1) }) }, inspect: inspect)
            } else if !facts.near.isEmpty {
                DeckStudioComboList(title: "One card away", rows: facts.near.map { ($0.combo, $0.missing) },
                                    add: model.readOnly ? nil : { model.add($0) }, inspect: inspect)
                    .accessibilityElement(children: .contain).accessibilityIdentifier("deckStudio.nearCombos")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func combosPanel(embedded: Bool) -> some View {
        DeckStudioComboPanel(model: combos, draft: model.draft, metadata: metadata, resolver: resolver, readOnly: model.readOnly, add: { name, section, approved in
            guard approved == DeckStudioSpellbookInput.make(model.draft, resolver: resolver), resolver?.canonicalCardName(name) == name else { return false }
            return model.add(name, section: section)
        }, inspect: inspect, embedded: embedded, facts: facts, addMissing: { model.add($0) })
    }
    private func keepBracket() {
        guard let id = model.playDeckID, !model.readOnly else { return }
        DeckBracketPreference.setDeclared(declaredBracket, for: id, in: MagicMobilePreferences.current)
    }
    /// The validation panel's Play runs the same flow as the header button. Its sheet
    /// closes first, so the flow's own sheet can present.
    private func preparePlay(_ playing: DeckList) {
        guard showValidation else { DeckStudioPlayAction.perform(play, model: model); return }
        showValidation = false
        Task { try? await Task.sleep(for: .milliseconds(450)); DeckStudioPlayAction.perform(play, model: model) }
    }
    /// Fix deck: back to the Cards tab, showing only the rows XMage named ("Showing only:
    /// Needs fixes" with Show all). A card the list cannot find leaves the list whole.
    private func fixDeck(_ deckID: String?, _ cards: [String]) {
        showValidation = false; tab = "Cards"; shelf = .deck; makeup = nil; query = ""; sectionFilter = ""; colorFilter = ""; manaFilter = []
        let filter = DeckStudioListFilter.needsFixes(cards)
        listFilter = cards.isEmpty || listRows(filter).isEmpty ? nil : filter
    }
    private func inspect(_ name: String) { inspect(name, art: .active) }
    private func inspect(_ row: NativeDeckRow) { inspection = InspectedCard(name: row.cardName, art: .exact(row.printing), row: row.id) }
    /// A deck row passes its own chosen printing; other lists show the card with the art it has everywhere else.
    private func inspect(_ name: String, art: CardArtSelection) { inspection = InspectedCard(name: name, art: art) }
}

/// The point a portrait tab change scrolls to: just above the pinned workspace tabs, so the
/// header is scrolled away and the new tab starts at its top. iOS 17 has no scroll position
/// API that can target the pinned tabs, so this uses ScrollViewReader.
private struct DeckStudioTabsLanding: View {
    let tab: String
    @Binding var landing: String?
    let proxy: ScrollViewProxy
    @State private var id = UUID()
    var body: some View {
        // One point tall: scrolling to a zero-height anchor here landed hundreds of points
        // past the tabs.
        Color.clear.frame(height: 1).id(id)
            // The tab change and this anchor's first layout come in either order.
            .onAppear(perform: land)
            .onChange(of: landing) { _, _ in land() }
    }
    private func land() {
        guard landing == tab else { return }
        landing = nil
        // The first scroll can stop short, or not move at all, while the rebuilt lazy stack
        // is still sizing its content (iOS 27 simulator), so repeat it briefly. Once it has
        // landed, a repeat does nothing.
        for delay in [0, 0.1, 0.3, 0.6] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { proxy.scrollTo(id, anchor: .top) }
        }
    }
}
