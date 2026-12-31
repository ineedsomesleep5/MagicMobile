import SwiftUI

struct DeckStudioAnalysisView: View {
    let draft: NativeDeckDraft
    let metadata: NativeDeckMetadataCatalogue?
    let curveOnly: Bool
    let inspect: (String) -> Void
    var body: some View { ScrollView { DeckStudioAnalysisContent(draft: draft, metadata: metadata, curveOnly: curveOnly, inspect: inspect).padding(20) } }
}

struct DeckStudioAnalysisContent: View {
    let draft: NativeDeckDraft
    let metadata: NativeDeckMetadataCatalogue?
    let curveOnly: Bool
    let inspect: (String) -> Void
    /// The deck's combos and price estimate (DeckData.swift); empty when the files didn't load.
    var facts = DeckStudioDeckFacts()
    @State private var selectedBin: Int?
    @State private var requiredLands = 3
    @State private var cardsSeen = 7
    private var statistics: NativeDeckMetadataCatalogue.Statistics? {
        var display = draft
        if display.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { display.name = "Draft" }
        guard let deck = try? display.deck() else { return nil }
        return try? metadata?.statistics(for: deck)
    }
    private var mainRows: [NativeDeckRow] { draft.rows.filter { DeckStudioDraftPresentation.section($0) == "deck" } }
    private func curveBin(_ row: NativeDeckRow) -> Int? {
        guard let card = metadata?.card(named: row.cardName), let types = card.types,
              !types.contains("LAND"), let mv = card.manaValue else { return nil }
        return mv >= 7 ? 7 : Int(mv)
    }
    private func binCount(_ bin: Int) -> Int { mainRows.filter { curveBin($0) == bin }.reduce(0) { $0 + $1.quantity } }
    private func typeCount(_ type: String) -> Int { mainRows.filter { metadata?.card(named: $0.cardName)?.types?.contains(type) == true }.reduce(0) { $0 + $1.quantity } }
    private func colorCount(_ color: String) -> Int {
        mainRows.filter { row in
            guard let colors = metadata?.card(named: row.cardName)?.colors else { return false }
            return color == "C" ? colors.isEmpty : colors.contains(color)
        }.reduce(0) { $0 + $1.quantity }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            if let statistics {
                if !curveOnly { glance(statistics) }
                curve(statistics)
                if !curveOnly {
                    if !facts.complete.isEmpty {
                        PageSection(title: "Combos in this deck", count: facts.complete.count) {
                            ScrollView(.horizontal) {
                                HStack(alignment: .top, spacing: 28) {
                                    ForEach(facts.complete.prefix(12)) { ComboTile(combo: $0, metadata: metadata, inspect: inspect).frame(width: 300) }
                                }
                            }
                            .scrollIndicators(.hidden).scrollClipDisabled()
                        }
                        .accessibilityElement(children: .contain).accessibilityIdentifier("deckStudio.combosList")
                    }
                    types
                    colours(statistics)
                    openingHand(statistics)
                }
                if !statistics.unknownNames.isEmpty {
                    PageSection(title: "Unknown cards", count: statistics.unknownNames.count) {
                        ForEach(statistics.unknownNames, id: \.self) { Text($0).font(ArenaMenuStyle.label(16)).foregroundStyle(DeckStudioPalette.warning) }
                    }
                }
                if !curveOnly {
                    DisclosureGroup("About these numbers") {
                        Text("They count the main deck; a card of two types or colors counts in both. Mana symbols are printed costs, not mana sources. The opening hand counts printed lands in \(statistics.cardCount) cards, with no mulligans, tutors or extra draws. Validate deck, in the ⋯ menu, checks the rules.")
                            .font(ArenaMenuStyle.label(14)).foregroundStyle(ArenaMenuStyle.dim)
                    }
                    .font(ArenaMenuStyle.label(15, .medium))
                }
            } else { DeckStudioNotice(title: "Analysis unavailable", message: "Wait for the local metadata catalogue or fix malformed draft entries. Your saved deck is unchanged.") }
        }
        .foregroundStyle(ArenaMenuStyle.text)
    }

    private func glance(_ statistics: NativeDeckMetadataCatalogue.Statistics) -> some View {
        PageSection(title: "Your deck at a glance") {
            HStack(alignment: .top, spacing: 10) {
                BigNumber(value: "\(statistics.landCount)", label: "lands")
                BigNumber(value: "\(typeCount("CREATURE"))", label: "creatures")
                BigNumber(value: statistics.averageManaValue.map { String(format: "%.1f", $0) } ?? "–", label: "avg. mana")
                if facts.cents > 0 {
                    BigNumber(value: DeckDataFormat.dollars(facts.cents), label: "deck price")
                        .accessibilityHint(facts.asOf.map { "Prices from \(DeckDataFormat.priceDate($0))" } ?? "")
                }
            }
        }
    }

    private func curve(_ statistics: NativeDeckMetadataCatalogue.Statistics) -> some View {
        let bins = (0...7).map(binCount), most = max(1, bins.max() ?? 1)
        return PageSection(title: "Mana curve") {
            HStack(alignment: .bottom, spacing: 7) {
                ForEach(0...7, id: \.self) { bin in
                    let on = selectedBin == bin
                    Button { GameAudio.shared.play(.uiTap); withAnimation(.easeOut(duration: 0.2)) { selectedBin = on ? nil : bin } } label: {
                        VStack(spacing: 7) {
                            Text("\(bins[bin])").font(ArenaMenuStyle.label(14, .semibold)).monospacedDigit().foregroundStyle(on ? ArenaMenuStyle.gold : ArenaMenuStyle.dim)
                            UnevenRoundedRectangle(topLeadingRadius: 7, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 7, style: .continuous)
                                .fill(LinearGradient(colors: on || selectedBin == nil ? [ArenaMenuStyle.gold, ArenaMenuStyle.gold.opacity(0.55)] : [ArenaMenuStyle.veil(0.2), ArenaMenuStyle.veil(0.1)],
                                                     startPoint: .top, endPoint: .bottom))
                                .frame(height: max(3, 124 * CGFloat(bins[bin]) / CGFloat(most)))
                            Text(bin == 7 ? "7+" : "\(bin)").font(ArenaMenuStyle.title(16)).foregroundStyle(ArenaMenuStyle.text)
                        }
                        .frame(maxWidth: .infinity, minHeight: 176, alignment: .bottom).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Mana value \(bin == 7 ? "7 or more" : "\(bin)"), \(CardCountText.label(bins[bin])). Show cards.")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if let selectedBin {
                CardStrip(cards: mainRows.filter { curveBin($0) == selectedBin }.map { ($0.cardName, $0.quantity) }, metadata: metadata, inspect: inspect)
                    .transition(.opacity)
            }
            if statistics.unknownTypeCount > 0 || statistics.unknownManaValueCount > 0 {
                Text("\(max(statistics.unknownTypeCount, statistics.unknownManaValueCount)) cards aren't in the card list and are left out.").font(ArenaMenuStyle.label(14)).foregroundStyle(DeckStudioPalette.warning)
            }
        }
    }

    private var types: some View {
        let counts = [("Creatures", "CREATURE"), ("Artifacts", "ARTIFACT"), ("Enchantments", "ENCHANTMENT"), ("Instants", "INSTANT"), ("Sorceries", "SORCERY"),
                      ("Planeswalkers", "PLANESWALKER"), ("Battles", "BATTLE"), ("Lands", "LAND")].map { ($0.0, typeCount($0.1)) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
        return PageSection(title: "Card types") {
            VStack(spacing: 6) { ForEach(counts, id: \.0) { ShareRow(label: $0.0, count: $0.1, most: counts[0].1) } }
        }
    }

    /// What the costs ask for: one bar in mana's own colours, and each symbol's count.
    private func colours(_ statistics: NativeDeckMetadataCatalogue.Statistics) -> some View {
        let tones: [String: Color] = ["W": Color(red: 0.95, green: 0.9, blue: 0.72), "U": Color(red: 0.45, green: 0.68, blue: 0.95), "B": Color(red: 0.62, green: 0.52, blue: 0.72),
                                      "R": Color(red: 0.94, green: 0.5, blue: 0.4), "G": Color(red: 0.48, green: 0.8, blue: 0.54)]
        let shown = ["W", "U", "B", "R", "G"].compactMap { color -> (String, Int)? in
            let count = statistics.manaSymbolCounts.filter { $0.key.uppercased().split(separator: "/").contains(Substring(color)) }.values.reduce(0, +)
            return count > 0 ? (color, count) : nil
        }
        let total = CGFloat(max(1, shown.reduce(0) { $0 + $1.1 }))
        return Group {
            if !shown.isEmpty {
                PageSection(title: "Mana symbols") {
                    GeometryReader { proxy in
                        HStack(spacing: 2) {
                            ForEach(shown, id: \.0) { item in
                                Rectangle().fill(tones[item.0] ?? .gray).frame(width: max(4, (proxy.size.width - CGFloat(shown.count - 1) * 2) * CGFloat(item.1) / total))
                            }
                        }
                    }
                    .frame(height: 12).clipShape(Capsule()).accessibilityHidden(true)
                    HStack(spacing: 22) {
                        ForEach(shown, id: \.0) { item in
                            HStack(spacing: 8) { ManaSymbolView(symbol: item.0, size: 24); Text("\(item.1)").font(ArenaMenuStyle.title(18)).monospacedDigit() }
                                .accessibilityElement(children: .ignore).accessibilityLabel("\(PlayerStats.colorName(item.0)): \(item.1) symbols, on \(CardCountText.label(colorCount(item.0)))")
                        }
                    }
                }
            }
        }
    }

    private func openingHand(_ statistics: NativeDeckMetadataCatalogue.Statistics) -> some View {
        PageSection(title: "Opening hand") {
            if statistics.cardCount >= cardsSeen, statistics.unknownTypeCount == 0,
               let value = try? DeckStudioProbability.atLeast(requiredLands, successes: statistics.landCount, population: statistics.cardCount, draws: cardsSeen) {
                Text(value, format: .percent.precision(.fractionLength(0))).font(ArenaMenuStyle.title(52)).monospacedDigit().foregroundStyle(ArenaMenuStyle.gold)
                    .contentTransition(.numericText()).animation(.easeOut(duration: 0.2), value: value)
                    .accessibilityLabel("\(value.formatted(.percent.precision(.fractionLength(0)))) chance of at least \(requiredLands) lands in \(cardsSeen) cards")
            } else { Text("Needs \(cardsSeen) known cards").font(ArenaMenuStyle.label(15)).foregroundStyle(ArenaMenuStyle.dim) }
            BinderStepper("At least \(requiredLands) \(requiredLands == 1 ? "land" : "lands")", value: $requiredLands, in: 1...7)
            BinderStepper("In \(cardsSeen) cards", value: $cardsSeen, in: 7...30)
        }
    }
}
