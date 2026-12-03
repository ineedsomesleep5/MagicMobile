import SwiftUI

/// The builder's offline combos and prices (DeckData.swift), loaded once off the main thread. Without the files the
/// builder works as before: no estimate, no combo chips.
@MainActor
final class DeckStudioDeckData: ObservableObject {
    @Published private(set) var combos: ComboIndex?
    @Published private(set) var prices: CardPrices?

    func load() async {
        if prices == nil { prices = await DeckDataStore.shared.cardPrices() }
        if combos == nil { combos = await DeckDataStore.shared.comboIndex() }
    }
}

/// What the data says about one draft: the combos its main deck and commanders hold, the ones one card away (a card the
/// commander's colours allow), and its price.
struct DeckStudioDeckFacts: Equatable {
    var complete: [DeckCombo] = []
    var near: [NearCombo] = []
    var cents = 0
    var asOf: String?

    @MainActor
    static func make(_ draft: NativeDeckDraft, metadata: NativeDeckMetadataCatalogue?, data: DeckStudioDeckData) -> Self {
        let playing = draft.rows.filter { ["deck", "commanders"].contains(DeckStudioDraftPresentation.section($0)) }
        var facts = Self()
        if let prices = data.prices {
            facts.cents = prices.deck(playing.map { (name: $0.cardName, quantity: $0.quantity) }).cents
            facts.asOf = prices.asOf
        }
        if let combos = data.combos {
            let colors = DeckStudioDraftPresentation.colors(draft, metadata: metadata)
            let identity = Set(colors ?? [])
            let found = combos.find(playing.map(\.cardName), allowed: { name in
                guard colors != nil else { return true }
                return metadata?.card(named: name)?.colorIdentity?.allSatisfy(identity.contains) == true
            })
            facts.complete = found.complete; facts.near = found.near
        }
        return facts
    }
}

/// Under the deck's name: "About $412" and "✦ 3 combos", which opens Analysis.
struct DeckStudioDeckFactsLine: View {
    let facts: DeckStudioDeckFacts
    let openCombos: () -> Void

    var body: some View {
        if facts.cents > 0 || !facts.complete.isEmpty {
            HStack(spacing: 8) {
                if facts.cents > 0 {
                    Text("About \(DeckDataFormat.dollars(facts.cents))")
                        .font(ArenaMenuStyle.font(11.5, .semibold)).foregroundStyle(ArenaMenuStyle.dim).monospacedDigit()
                        .accessibilityIdentifier("deckStudio.price")
                }
                if !facts.complete.isEmpty {
                    Button(action: openCombos) {
                        BinderChip(title: "✦ \(facts.complete.count) \(facts.complete.count == 1 ? "combo" : "combos")")
                            .fixedSize().frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("deckStudio.combos")
                }
            }
        }
    }
}

/// A combo as one panel: its cards as round art (the missing one dimmed in a dashed ring), what it does, its page with
/// the steps, and Add for the missing card.
struct DeckStudioComboRow: View {
    let combo: DeckCombo
    var missing: String? = nil
    var add: (() -> Void)? = nil
    let inspect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                HStack(spacing: -8) { ForEach(combo.cards, id: \.self, content: chip) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(combo.results.first ?? "").font(ArenaMenuStyle.font(13.5, .bold)).foregroundStyle(ArenaMenuStyle.text)
                        .fixedSize(horizontal: false, vertical: true)
                    if combo.results.count > 1 {
                        Text(combo.results.dropFirst().joined(separator: " · ")).font(ArenaMenuStyle.font(11, .regular))
                            .foregroundStyle(ArenaMenuStyle.dim).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(combo.cards.joined(separator: " + ")).font(ArenaMenuStyle.font(11, .medium)).italic()
                        .foregroundStyle(ArenaMenuStyle.dim).lineLimit(2)
                }
                Spacer(minLength: 0)
                if let link = combo.link {
                    Link(destination: link) {
                        Text("How").font(ArenaMenuStyle.font(12, .bold)).foregroundStyle(ArenaMenuStyle.gold)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("How it works, on Commander Spellbook")
                }
            }
            if let missing, let add {
                Button("Add \(missing)", action: add)
                    .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ArenaGlassPanel(cornerRadius: 12, opacity: 0.8))
    }

    private func chip(_ name: String) -> some View {
        let absent = name == missing
        return Button { inspect(name) } label: {
            ArenaArt(name: name)
                .frame(width: 42, height: 42).clipShape(Circle())
                .opacity(absent ? 0.45 : 1)
                .overlay(Circle().strokeBorder(absent ? ArenaMenuStyle.dim : ArenaMenuStyle.gold.opacity(0.8),
                                               style: StrokeStyle(lineWidth: 1.5, dash: absent ? [3, 3] : [])))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Inspect \(name)")
    }
}

/// A list of combos under a heading, with the source's credit.
struct DeckStudioComboList: View {
    let title: String
    let rows: [(combo: DeckCombo, missing: String?)]
    var add: ((String) -> Void)? = nil
    let inspect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ArenaCaps(text: title)
            ForEach(rows, id: \.combo.id) { row in
                DeckStudioComboRow(combo: row.combo, missing: row.missing, add: adding(row.missing), inspect: inspect)
            }
            Link(destination: URL(string: "https://commanderspellbook.com")!) {
                Text("From Commander Spellbook").font(ArenaMenuStyle.font(11, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                    .frame(minHeight: 44)
            }
        }
    }

    private func adding(_ missing: String?) -> (() -> Void)? {
        guard let missing, let add else { return nil }
        return { add(missing) }
    }
}

/// Suggested for the commander (DeckFill.suggest: what the app's decks play, on the commander's plan): the needs with the
/// deck's count against the template, then the cards for the chosen one, each added with one tap.
struct DeckStudioSuggestions: View {
    let draft: NativeDeckDraft
    let metadata: NativeDeckMetadataCatalogue
    let count: (String) -> Int
    /// nil while the deck can't be edited.
    let add: ((String) -> Void)?
    let remove: (String) -> Void
    let inspect: (String) -> Void
    @State private var need: DeckFill.Need?
    @State private var cards: [NativeDeckMetadataCatalogue.Card] = []
    @Environment(\.dynamicTypeSize) private var dynamicType

    private struct Input: Equatable { let draft: NativeDeckDraft; let need: DeckFill.Need? }
    private static let labels: [DeckFill.Need: String] = [.lands: "Lands", .ramp: "Ramp", .cardFlow: "Card draw",
                                                          .interaction: "Removal", .boardWipe: "Wipes"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ArenaCaps(text: "Suggested").accessibilityIdentifier("deckStudio.suggestions")
            needChips
            if cards.isEmpty {
                Text("Nothing more to suggest here").font(ArenaMenuStyle.font(12, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicType.isAccessibilitySize ? 150 : 100), spacing: 10, alignment: .top)],
                          alignment: .leading, spacing: 12) {
                    ForEach(cards) { card in sleeve(card) }
                }
            }
        }
        .task(id: Input(draft: draft, need: need)) { await suggest() }
    }

    private var needChips: some View {
        let needs = DeckFill.needs(draft, catalogue: metadata)
        return ScrollView(.horizontal) {
            HStack(spacing: 6) {
                chip("Best", lit: need == nil) { need = nil }
                ForEach(needs, id: \.need) { item in
                    chip("\(Self.labels[item.need] ?? "") \(item.have)/\(item.target)", lit: need == item.need) { need = item.need }
                        .opacity(item.have >= item.target && need != item.need ? 0.6 : 1)
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ title: String, lit: Bool, action: @escaping () -> Void) -> some View {
        Button(title) { GameAudio.shared.play(.uiTap); action() }
            .buttonStyle(ArenaPillButtonStyle(lit: lit))
            .monospacedDigit()
            .accessibilityAddTraits(lit ? [.isSelected] : [])
    }

    private func sleeve(_ card: NativeDeckMetadataCatalogue.Card) -> some View {
        BinderSleeve(name: card.name, quantity: count(card.name), card: card, canEdit: add != nil,
                     addLabel: "Add \(card.name) to deck", removeLabel: "Remove one \(card.name) from deck", tapLabel: "Inspect \(card.name)",
                     add: { add?(card.name) }, remove: { remove(card.name) }, tap: { inspect(card.name) })
    }

    private func suggest() async {
        let (draft, need, metadata) = (self.draft, self.need, self.metadata)
        let found = await Task.detached(priority: .userInitiated) {
            DeckFill.suggest(draft, catalogue: metadata, curated: AIDeckPool.all.map(\.deckList),
                             excluded: DeckFill.excluded(.bundled), need: need, limit: 24)
        }.value
        guard !Task.isCancelled else { return }
        cards = found
    }
}

/// A deck without a commander starts here: the commanders the app's decks lead with, most used first, and a search of
/// every legendary creature. Choose makes it the commander and names the deck after it.
struct DeckStudioCommanderPicker: View {
    let metadata: NativeDeckMetadataCatalogue?
    let choose: (String) -> Void
    let inspect: (String) -> Void
    @State private var query = ""
    @State private var shown: [String] = []
    @FocusState private var searching: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ArenaCaps(text: "Choose your commander").accessibilityAddTraits(.isHeader).accessibilityIdentifier("deckStudio.commanderPicker")
            BinderSearchField(placeholder: "Search", text: $query, identifier: "deckStudio.commanderPicker.search", focus: $searching)
            if shown.isEmpty && !query.isEmpty {
                Text("No matching commanders").font(ArenaMenuStyle.font(12, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10, alignment: .top)], alignment: .leading, spacing: 12) {
                ForEach(shown, id: \.self, content: leader)
            }
        }
        .task(id: query) { await search() }
    }

    private func leader(_ name: String) -> some View {
        VStack(spacing: 6) {
            Button { inspect(name) } label: {
                ArenaArt(name: name).frame(height: 76).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(ArenaGlass.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Inspect \(name)")
            Text(name).font(ArenaMenuStyle.font(11.5, .semibold)).foregroundStyle(ArenaMenuStyle.text)
                .lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 30, alignment: .top)
            Button("Choose") { choose(name) }
                .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true, fullWidth: true))
                .accessibilityLabel("Choose \(name) as commander")
        }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { do { try await Task.sleep(for: .milliseconds(150)) } catch { return } }
        let metadata = self.metadata
        let found = await Task.detached(priority: .userInitiated) { () -> [String] in
            let leaders = DeckFill.leaders(AIDeckPool.all.map(\.deckList), catalogue: metadata)
            guard !text.isEmpty else { return Array(leaders.prefix(48)) }
            var names = leaders.filter { $0.localizedCaseInsensitiveContains(text) }
            // Past the app's own decks, every legendary creature that matches.
            if let metadata {
                let known = Set(names)
                names += DeckStudioCatalogueSearch.commanders(in: metadata, query: text, limit: 48).map(\.name).filter { !known.contains($0) }
            }
            return Array(names.prefix(48))
        }.value
        guard !Task.isCancelled else { return }
        shown = found
    }
}
