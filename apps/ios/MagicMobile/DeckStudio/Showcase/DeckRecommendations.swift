import SwiftUI

/// Recommended (Caleb, 2026-12-30: "go through all the recommended lands, all the recommended creatures"): what to add to
/// this deck, best first, by kind, each with why. The picks are DeckRecommender's, worked out on the phone; cards that would
/// push the deck past its bracket are left out. No boxes (Caleb, 2026-12-30): only cards, art and buttons have edges.
struct DeckRecommendations: View {
    let draft: NativeDeckDraft
    let metadata: NativeDeckMetadataCatalogue
    let near: [NearCombo]
    let bracket: CommanderBracket
    let count: (String) -> Int
    /// nil while the deck can't be edited.
    let add: ((String) -> Void)?
    let remove: (String) -> Void
    /// Trades a card in the deck for a better one; nil while the deck can't be edited.
    let swap: ((String, String) -> Void)?
    /// Several swaps as one edit, which one Undo takes back.
    var swapMany: (([(String, String)]) -> Void)? = nil
    let inspect: (String) -> Void
    @State private var kind = Kind.all
    /// The bracket the swaps aim for; the deck's own until another is tapped.
    @State private var aim: CommanderBracket?
    @State private var peek: Peek?
    @State private var plan: [String] = []
    @State private var board = Board()
    @State private var loaded = false
    @State private var filter = DeckRecommender.Filter()
    @State private var filtersOpen = false
    @State private var allWants = false
    @FocusState private var searching: Bool

    enum Kind: String, CaseIterable, Identifiable {
        case all, picks, upgrades, combos, creatures, instants, sorceries, enchantments, artifacts, planeswalkers, lands, ramp, cardFlow, interaction, boardWipe
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: String(localized: "All")
            case .picks: String(localized: "Top picks")
            case .upgrades: String(localized: "Upgrades")
            case .combos: String(localized: "Combos")
            case .creatures: String(localized: "Creatures")
            case .instants: String(localized: "Instants")
            case .sorceries: String(localized: "Sorceries")
            case .enchantments: String(localized: "Enchantments")
            case .artifacts: String(localized: "Artifacts")
            case .planeswalkers: String(localized: "Planeswalkers")
            case .lands: String(localized: "Lands")
            case .ramp: String(localized: "Ramp")
            case .cardFlow: String(localized: "Card draw")
            case .interaction: String(localized: "Removal")
            case .boardWipe: String(localized: "Wipes")
            }
        }
        /// The deck's count against the template, on the chips that have one.
        var need: DeckFill.Need? { self == .lands ? .lands : DeckFill.Need(rawValue: rawValue) }
        func holds(_ card: NativeDeckMetadataCatalogue.Card) -> Bool {
            let types = card.types ?? [], land = types.contains("LAND")
            switch self {
            case .all, .picks: return !land
            case .upgrades, .combos: return false
            case .lands: return land
            case .creatures: return types.contains("CREATURE") && !land
            case .instants: return types.contains("INSTANT")
            case .sorceries: return types.contains("SORCERY")
            case .enchantments: return types.contains("ENCHANTMENT") && !types.contains("CREATURE") && !land
            case .artifacts: return types.contains("ARTIFACT") && !types.contains("CREATURE") && !land
            case .planeswalkers: return types.contains("PLANESWALKER")
            case .ramp, .cardFlow, .interaction, .boardWipe: return !land && card.roles.contains(rawValue)
            }
        }
    }
    struct Entry: Identifiable { let card: NativeDeckMetadataCatalogue.Card; let reason: String; var id: String { card.name } }
    /// Upgrades need a deck to read: before this many cards every card is still an open question.
    private static let upgradesFrom = 20
    struct Better: Identifiable { let old: NativeDeckMetadataCatalogue.Card; let picks: [Entry]; var id: String { old.name } }
    private var goal: CommanderBracket { aim ?? bracket }
    struct Board { var shelves: [Kind: [Entry]] = [:]; var upgrades: [Better] = []; /** How many of the first upgrades are what the bracket aimed for needs. */ var steps = 0; var wants: [DeckRecommender.Theme] = []; var themes: [(theme: DeckRecommender.Theme, cover: [String])] = [] }
    private struct Input: Equatable { let draft: NativeDeckDraft; let plan: [String]; let bracket: CommanderBracket; let goal: CommanderBracket; let filter: DeckRecommender.Filter }
    private var commanders: [String] { DeckStudioDraftPresentation.commanders(draft) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if swap != nil, deckSize >= Self.upgradesFrom { goals }
            if !board.themes.isEmpty { plans }
            filters
            chips
            if kind == .combos, shows(.combos) { combos(all: true) }
            else if kind == .upgrades { upgrades(all: true) }
            else if kind != .all, shows(kind) { grid(kind) }
            else {
                shelf(.picks)
                if shows(.combos) { combos(all: false) }
                ForEach([Kind.creatures, .instants, .sorceries, .enchantments, .artifacts, .planeswalkers, .lands]) { shelf($0) }
            }
            if loaded, Kind.allCases.allSatisfy({ $0 == .all || !shows($0) }) {
                Text("No cards match").font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
            Text("Card tags from [Scryfall Tagger](https://tagger.scryfall.com) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)), combos from [Commander Spellbook](https://commanderspellbook.com)")
                .font(ArenaMenuStyle.font(13)).foregroundStyle(ArenaMenuStyle.text.opacity(0.7)).tint(ArenaMenuStyle.gold)
        }
        .task(id: Input(draft: draft, plan: plan, bracket: bracket, goal: goal, filter: filter)) { await work() }
        .onAppear { plan = DeckPlanPreference.plan(commanders) }
        .fullScreenCover(item: $peek) { item in
            PlanPeek(title: item.title, names: item.names, metadata: metadata, chosen: plan.contains(item.id), choose: { build(item.id) },
                     inspect: { name in peek = nil; Task { try? await Task.sleep(for: .milliseconds(420)); inspect(name) } }, close: { GameAudio.shared.play(.uiBack); peek = nil })
                .presentationBackground { Rectangle().fill(.ultraThinMaterial).overlay(ArenaMenuStyle.haze(0.55)).ignoresSafeArea() }
                .preferredColorScheme(ArenaMenuStyle.scheme)
        }
    }

    // MARK: The plan

    private var plans: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 22) {
                ForEach(board.themes, id: \.theme.id) { item in
                    let lit = plan.contains(item.theme.id)
                    VStack(spacing: 8) {
                        ShowcaseFan(names: item.cover, metadata: metadata, width: 84)
                            .overlay(alignment: .topTrailing) { if lit { corner("checkmark", held: true).offset(x: 6, y: -10).transition(.scale) } }
                        Text(item.theme.label).font(ArenaMenuStyle.title(17)).foregroundStyle(lit ? ArenaMenuStyle.gold : ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .opacity(lit || plan.isEmpty ? 1 : 0.55)
                    .contentShape(Rectangle())
                    // A tap builds around it; held, its cards come up to read.
                    .onTapGesture { build(item.theme.id) }
                    .onLongPressGesture(minimumDuration: 0.35) { GameHaptics.selection(); GameAudio.shared.play(.uiOpen); peek = Peek(id: item.theme.id, title: item.theme.label, names: item.cover) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(item.theme.label).accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
                    .accessibilityHint("Ranks the picks around it")
                    .accessibilityAction { build(item.theme.id) }
                    .accessibilityAction(named: "Read its cards") { peek = Peek(id: item.theme.id, title: item.theme.label, names: item.cover) }
                    .accessibilityIdentifier("deckStudio.plan.\(item.theme.id)")
                }
            }
            .padding(2)
        }
        .scrollIndicators(.hidden).scrollClipDisabled()
    }

    private struct Peek: Identifiable { let id: String, title: String, names: [String] }
    private func build(_ theme: String) {
        GameAudio.shared.play(.uiConfirm); GameHaptics.selection()
        withAnimation(.easeOut(duration: 0.2)) {
            plan = plan.contains(theme) ? plan.filter { $0 != theme } : (plan + [theme]).suffix(2)
        }
        DeckPlanPreference.set(plan, for: commanders)
    }
    /// The picks' heading says what they follow: "Best for Grows with counters".
    private var picksTitle: String {
        let labels = plan.compactMap { id in board.themes.first { $0.theme.id == id }?.theme.label }
        return labels.isEmpty ? Kind.picks.title : String(localized: "Best for \(labels.joined(separator: " and "))")
    }

    private func shows(_ kind: Kind) -> Bool {
        switch kind {
        case .all: true
        case .combos: !near.isEmpty && filter.isEmpty
        case .upgrades: !board.upgrades.isEmpty
        default: board.shelves[kind]?.isEmpty == false
        }
    }

    // MARK: What the player wants to see (Caleb, 2026-12-30: "recommend certain things we choose or want")

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                BinderSearchField(placeholder: "What do you want?", text: $filter.text, identifier: "deckStudio.recommended.search", focus: $searching).frame(maxWidth: 340)
                word(filter.count > 0 ? "Filters \(filter.count)" : "Filters", lit: filtersOpen || filter.count > 0, icon: "line.3.horizontal.decrease") {
                    withAnimation(.easeOut(duration: 0.2)) { filtersOpen.toggle() }
                }
                .accessibilityIdentifier("deckStudio.recommended.filters")
                if !filter.isEmpty { word("Clear", lit: false) { filter = .init() } }
            }
            if filtersOpen {
                ScrollView(.horizontal) {
                    HStack(spacing: 2) {
                        ForEach(0..<8) { cost in
                            mana(String(cost), more: cost == 7, lit: filter.costs.contains(cost), label: cost == 7 ? "7 or more mana" : "\(cost) mana") { filter.costs.formSymmetricDifference([cost]) }
                        }
                        if !colours.isEmpty {
                            Color.clear.frame(width: 10, height: 1)
                            ForEach(colours + ["C"], id: \.self) { colour in
                                mana(colour, lit: filter.colours.contains(colour), label: "Color \(colour)") { filter.colours.formSymmetricDifference([colour]) }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden).scrollClipDisabled()
                ScrollView(.horizontal) {
                    HStack(spacing: 18) {
                        word("New cards", lit: filter.fresh) { filter.fresh.toggle() }
                        word("Hidden gems", lit: filter.gems) { filter.gems.toggle() }
                        ForEach(allWants ? board.wants : board.wants.enumerated().filter { $0.offset < 12 || filter.wants.contains($0.element.id) }.map(\.element)) { want in
                            let lit = filter.wants.contains(want.id)
                            word(want.label, lit: lit) { filter.wants = lit ? filter.wants.filter { $0 != want.id } : filter.wants + [want.id] }
                        }
                        word(allWants ? "Fewer" : "More", lit: false) { allWants.toggle() }
                    }
                }
                .scrollIndicators(.hidden).scrollClipDisabled()
            }
        }
    }

    private var colours: [String] { ["W", "U", "B", "R", "G"].filter { colour in commanders.contains { metadata.card(named: $0)?.colorIdentity?.contains(colour) == true } } }

    private func word(_ title: String, lit: Bool, icon: String? = nil, press: @escaping () -> Void) -> some View {
        Button { GameAudio.shared.play(.uiTap); press() } label: {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 16, weight: .semibold)) }
                Text(title).font(ArenaMenuStyle.font(15, .semibold)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(lit ? ArenaMenuStyle.gold : ArenaMenuStyle.dim).shadow(color: lit ? ArenaMenuStyle.gold.opacity(0.5) : .clear, radius: 7)
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(lit ? .isSelected : [])
    }

    private func mana(_ symbol: String, more: Bool = false, lit: Bool, label: String, press: @escaping () -> Void) -> some View {
        Button { GameAudio.shared.play(.uiTap); press() } label: {
            ManaSymbolView(symbol: symbol, size: 27)
                .overlay(alignment: .topTrailing) { if more { Text("+").font(ArenaMenuStyle.font(14, .bold)).foregroundStyle(ArenaMenuStyle.text).offset(x: 10, y: -5) } }
                .opacity(lit ? 1 : 0.5).scaleEffect(lit ? 1.12 : 1).shadow(color: lit ? ArenaMenuStyle.gold.opacity(0.85) : .clear, radius: 7)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label).accessibilityAddTraits(lit ? .isSelected : [])
    }

    // MARK: The bracket to aim for and the swaps that get there (Caleb, 2026-12-30: "I couldn't find how to do that")

    private var deckSize: Int { draft.rows.filter { DeckStudioDraftPresentation.section($0) == "deck" }.reduce(0) { $0 + $1.quantity } }

    private var goals: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(goal == bracket ? String(localized: "Upgrade this deck") : String(localized: "Take it to Bracket \(goal.rawValue)"))
                .font(ArenaMenuStyle.title(24)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                ForEach(CommanderBracket.allCases) { item in
                    let lit = item == goal
                    if item != .exhibition { Spacer(minLength: 3) }
                    Button { GameAudio.shared.play(.uiTap); GameHaptics.selection(); withAnimation(.easeOut(duration: 0.2)) { aim = item == bracket ? nil : item } } label: {
                        VStack(spacing: 5) {
                            Text("\(item.rawValue)").font(ArenaMenuStyle.title(lit ? 32 : 24)).monospacedDigit()
                                .foregroundStyle(lit ? SwellStyle.bracket(item.rawValue) : ArenaMenuStyle.dim)
                                .shadow(color: lit ? SwellStyle.bracket(item.rawValue).opacity(0.6) : .clear, radius: 9).frame(height: 36)
                            Text(item == bracket ? String(localized: "Now") : item.name).font(ArenaMenuStyle.label(13, .semibold))
                                .foregroundStyle(lit ? ArenaMenuStyle.text : ArenaMenuStyle.dim).lineLimit(1).minimumScaleFactor(0.65)
                        }
                        .frame(minWidth: 40, minHeight: 60).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(item.title).accessibilityValue(item == bracket ? String(localized: "Your deck now") : "")
                    .accessibilityAddTraits(lit ? .isSelected : []).accessibilityIdentifier("deckStudio.goal.\(item.rawValue)")
                }
            }
            if board.upgrades.isEmpty || (goal != bracket && board.steps == 0) {
                if loaded { Text(goal == bracket ? String(localized: "Every card is pulling its weight") : String(localized: "It already plays at Bracket \(goal.rawValue)")).font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.dim) }
            } else {
                let shown = kind == .upgrades ? board.upgrades : Array(board.upgrades.prefix(goal == bracket ? 4 : board.steps))
                VStack(spacing: 14) { ForEach(shown) { swapRow($0) } }
                HStack(spacing: 18) {
                    Button(goal == bracket ? String(localized: "Swap these \(shown.count)") : String(localized: "Swap all \(board.steps)")) { swapAll(goal == bracket ? shown : Array(board.upgrades.prefix(board.steps))) }
                        .buttonStyle(ArenaButtonStyle(kind: .primary, fontSize: 16)).accessibilityIdentifier("deckStudio.swapAll")
                    if board.upgrades.count > shown.count || kind == .upgrades {
                        Button(kind == .upgrades ? String(localized: "Show fewer") : String(localized: "See all \(board.upgrades.count)")) { GameAudio.shared.play(.uiTap); kind = kind == .upgrades ? .all : .upgrades }
                            .font(ArenaMenuStyle.font(14)).foregroundStyle(ArenaMenuStyle.gold).frame(minHeight: 44).contentShape(Rectangle()).buttonStyle(.plain)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("deckStudio.goals")
    }

    /// The card that leaves, the one that takes its place, why, and the press that does it. Either card opens.
    private func swapRow(_ item: Better) -> some View {
        let entry = item.picks[0], width: CGFloat = 68
        return HStack(spacing: 8) {
            Button { inspect(item.old.name) } label: { ShowcaseCard(name: item.old.name, card: item.old, width: width, style: .named).saturation(0.35).opacity(0.75) }
                .buttonStyle(.plain).accessibilityLabel("\(item.old.name), in your deck")
            Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold).accessibilityHidden(true)
            Button { inspect(entry.card.name) } label: { ShowcaseCard(name: entry.card.name, card: entry.card, width: width, style: .named) }
                .buttonStyle(.plain).accessibilityLabel(entry.card.name)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.card.name).font(ArenaMenuStyle.title(16)).foregroundStyle(ArenaMenuStyle.text).lineLimit(2).minimumScaleFactor(0.85)
                Text(entry.reason).font(ArenaMenuStyle.label(13, .medium)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(2)
            }
            .padding(.leading, 6).frame(maxWidth: .infinity, alignment: .leading)
            Button("Swap") { GameAudio.shared.play(.uiConfirm); GameHaptics.selection(); swap?(item.old.name, entry.card.name) }
                .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true))
                .accessibilityLabel("Swap \(item.old.name) for \(entry.card.name)")
        }
    }

    private func swapAll(_ items: [Better]) {
        GameAudio.shared.play(.uiConfirm); GameHaptics.selection()
        swapMany?(items.map { ($0.old.name, $0.picks[0].card.name) })
    }

    /// Every swap, with up to three choices for each card, when the page shows upgrades alone.
    private func upgrades(all: Bool) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(board.upgrades.filter { $0.picks.count > 1 }) { item in ScrollView(.horizontal) { upgrade(item, 3) }.scrollIndicators(.hidden).scrollClipDisabled() }
        }
    }

    private func upgrade(_ item: Better, _ most: Int) -> some View {
        HStack(spacing: 10) {
            Button { inspect(item.old.name) } label: { ShowcaseCard(name: item.old.name, card: item.old, width: 100, style: .compact).opacity(0.75) }
                .buttonStyle(.plain).accessibilityHint("In your deck")
            Image(systemName: "arrow.right").font(.system(size: 18, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold).accessibilityHidden(true)
            ForEach(item.picks.prefix(most)) { entry in
                VStack(alignment: .leading, spacing: 7) {
                    Button { inspect(entry.card.name) } label: { ShowcaseCard(name: entry.card.name, card: entry.card, width: 150) }
                        .buttonStyle(.plain).accessibilityHint("Shows the card")
                    Button("Swap in") { GameAudio.shared.play(.uiConfirm); swap?(item.old.name, entry.card.name) }
                        .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true)).accessibilityLabel("Swap \(item.old.name) for \(entry.card.name)")
                }
                .frame(width: 150, alignment: .leading)
            }
        }
    }

    private func corner(_ symbol: String, held: Bool) -> some View {
        Image(systemName: symbol).font(.system(size: 17, weight: .heavy))
            .foregroundStyle(held ? Color(red: 0.03, green: 0.13, blue: 0.05) : Color(red: 0.17, green: 0.06, blue: 0.01))
            .frame(width: 38, height: 38)
            .background(held ? AnyShapeStyle(Color(red: 0.50, green: 0.88, blue: 0.55)) : AnyShapeStyle(ArenaMenuStyle.orange), in: Circle())
            .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
            .frame(width: 50, height: 50).contentShape(Rectangle())
    }

    // MARK: The kinds

    private var chips: some View {
        let needs = Dictionary(uniqueKeysWithValues: DeckFill.needs(draft, catalogue: metadata).map { ($0.need, $0) })
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Kind.allCases.filter { $0 == .all || shows($0) }) { item in
                    let need = item.need.flatMap { needs[$0] }
                    Button(need.map { "\(item.title) \($0.have)/\($0.target)" } ?? item.title) { GameAudio.shared.play(.uiTap); kind = item }
                        .buttonStyle(ArenaPillButtonStyle(lit: kind == item)).monospacedDigit()
                        .accessibilityAddTraits(kind == item ? .isSelected : [])
                        .accessibilityIdentifier("deckStudio.recommended.\(item.rawValue)")
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden).scrollClipDisabled()
    }

    private func heading(_ kind: Kind, all: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(kind == .picks ? picksTitle : kind.title).font(ArenaMenuStyle.title(21)).foregroundStyle(ArenaMenuStyle.text).lineLimit(2).minimumScaleFactor(0.8)
                .contentTransition(.opacity).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if self.kind != kind {
                Button("See all \(all)") { GameAudio.shared.play(.uiTap); self.kind = kind }
                    .font(ArenaMenuStyle.font(14)).foregroundStyle(ArenaMenuStyle.gold).frame(minHeight: 44).contentShape(Rectangle())
                    .buttonStyle(.plain).accessibilityLabel("See all \(kind.title)")
            }
        }
    }

    @ViewBuilder private func shelf(_ kind: Kind) -> some View {
        if let entries = board.shelves[kind], !entries.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                heading(kind, all: entries.count)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 11) { ForEach(entries.prefix(12)) { tile($0, width: 150) } }.padding(.vertical, 2)
                }
                .scrollIndicators(.hidden).scrollClipDisabled()
                .frame(height: 150 * ShowcaseCard.aspect + 44)
            }
        }
    }

    private func grid(_ kind: Kind) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            heading(kind, all: 0)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 11, alignment: .top)], spacing: 16) {
                ForEach(board.shelves[kind] ?? []) { tile($0, width: 150) }
            }
        }
    }

    private func tile(_ entry: Entry, width: CGFloat) -> some View {
        let held = count(entry.card.name)
        return VStack(alignment: .leading, spacing: 7) {
            Button { inspect(entry.card.name) } label: { ShowcaseCard(name: entry.card.name, card: entry.card, width: width) }
                .buttonStyle(.plain).accessibilityHint("Shows the card")
                .overlay(alignment: .topLeading) {
                    if let add {
                        Button { GameAudio.shared.play(.uiTap); held > 0 ? remove(entry.card.name) : add(entry.card.name) } label: {
                            corner(held > 0 ? "checkmark" : "plus", held: held > 0)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(held > 0 ? "Remove \(entry.card.name) from deck" : "Add \(entry.card.name) to deck")
                    }
                }
            Text(entry.reason).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(2)
        }
        .frame(width: width, alignment: .leading)
    }

    // MARK: Combos one card away

    private func combos(all: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            heading(.combos, all: near.count)
            if all {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: ComboTile.width(3)), spacing: 20, alignment: .leading)], alignment: .leading, spacing: 26) { ForEach(near) { combo($0) } }
            } else {
                ScrollView(.horizontal) { HStack(alignment: .top, spacing: 30) { ForEach(near.prefix(8)) { combo($0) } } }
                    .scrollIndicators(.hidden).scrollClipDisabled()
            }
        }
    }

    private func combo(_ item: NearCombo) -> some View {
        ComboTile(combo: item.combo, missing: item.missing, metadata: metadata,
                  note: item.combo.cards.count == 2 && bracket < .highPower ? String(localized: "Moves your deck to \(CommanderBracket.highPower.name)") : nil,
                  add: add.map { add in { add(item.missing) } }, inspect: inspect)
    }

    // MARK: Working it out

    private func work() async {
        guard !commanders.isEmpty, let recommender = await DeckDataStore.shared.recommender(metadata) else { return }
        // Several adds in a row ask once.
        if loaded { do { try await Task.sleep(for: .milliseconds(250)) } catch { return } }
        let (commanders, plan, bracket, goal, filter, first, swaps) = (self.commanders, self.plan, self.bracket, self.goal, self.filter, board.themes.isEmpty, swap != nil)
        let deck = draft.rows.filter { DeckStudioDraftPresentation.section($0) == "deck" }.map(\.cardName)
        let result = await Task.detached(priority: .userInitiated) { () -> Board in
            let rules = BracketRules.bundled, held = deck + commanders
            // Cards just added stay on their shelf, checked, until the page is opened again.
            var input = DeckRecommender.Input(commanders: commanders, deck: deck, plan: plan,
                                              excluded: rules.blocked(at: bracket, given: rules.evaluate(cardNames: held), deck: held).union(NativeDeckDraft.basicLandNames))
            func kept(_ picks: [DeckRecommender.Pick]) -> [DeckRecommender.Pick] { filter.isEmpty ? picks : picks.filter { recommender.allows($0.card, filter) } }
            let all = kept(recommender.recommend(input))
            func entries(_ picks: some Sequence<DeckRecommender.Pick>, _ limit: Int) -> [Entry] {
                picks.prefix(limit).map { Entry(card: $0.card, reason: recommender.reason($0.card, input)) }
            }
            var board = Board()
            for kind in Kind.allCases where ![.all, .picks, .upgrades, .combos].contains(kind) { board.shelves[kind] = entries(all.lazy.filter { kind.holds($0.card) }, 60) }
            if swaps, deck.count >= Self.upgradesFrom {
                // The swaps aim for the bracket tapped, so what it forbids is worked out for that one.
                var aimed = input
                aimed.excluded = rules.blocked(at: goal, given: rules.evaluate(cardNames: held), deck: held).union(NativeDeckDraft.basicLandNames)
                let down = recommender.stepDown(aimed, rules: rules, bracket: goal)
                let steps = down.isEmpty ? recommender.stepUp(aimed, rules: rules, bracket: goal) : down, taken = Set(steps.map(\.card.name))
                var stepped = Set<String>()
                board.upgrades = steps.compactMap { item in
                    let better = item.better.filter { !stepped.contains($0.name) && (filter.isEmpty || recommender.allows($0, filter)) }
                        .map { Entry(card: $0, reason: down.isEmpty ? String(localized: "Game Changer") : recommender.reason($0, aimed)) }
                    guard let first = better.first else { return nil }
                    stepped.insert(first.card.name)
                    return Better(old: item.card, picks: better)
                }
                board.steps = board.upgrades.count
                // A card can come in once, however many cards it would beat.
                var swappedIn = Set(board.upgrades.map { $0.picks[0].card.name })
                board.upgrades += recommender.upgrades(aimed).filter { !taken.contains($0.card.name) }.compactMap { item in
                    let better = item.better.filter { !swappedIn.contains($0.name) && (filter.isEmpty || recommender.allows($0, filter)) }.map { card in
                        let cheaper = Int(item.card.manaValue ?? 0) - Int(card.manaValue ?? 0)
                        return Entry(card: card, reason: cheaper > 0 ? String(localized: "\(cheaper) mana cheaper") : recommender.reason(card, input))
                    }
                    guard let first = better.first else { return nil }
                    swappedIn.insert(first.card.name)
                    return Better(old: item.card, picks: better)
                }
            }
            board.wants = recommender.wants(commanders)
            input.popular = 0.3
            board.shelves[.picks] = entries(kept(recommender.recommend(input)).lazy.filter { Kind.picks.holds($0.card) }, 60)
            if first { board.themes = recommender.covers(input) }
            return board
        }.value
        guard !Task.isCancelled else { return }
        board = Board(shelves: result.shelves, upgrades: result.upgrades, steps: result.steps, wants: result.wants, themes: first ? result.themes : board.themes)
        loaded = true
    }
}

/// The plan picked for a commander, kept on this phone.
enum DeckPlanPreference {
    private static let key = "magicmobile.deckStudio.plans"
    private static func id(_ commanders: [String]) -> String { commanders.sorted().joined(separator: "|") }
    static func plan(_ commanders: [String], in defaults: UserDefaults = .standard) -> [String] {
        (defaults.dictionary(forKey: key)?[id(commanders)] as? [String]) ?? []
    }
    static func set(_ plan: [String], for commanders: [String], in defaults: UserDefaults = .standard) {
        var all = defaults.dictionary(forKey: key) ?? [:]
        all[id(commanders)] = plan.isEmpty ? nil : plan
        defaults.set(all, forKey: key)
    }
}
