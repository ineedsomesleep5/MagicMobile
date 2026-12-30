import SwiftUI

/// Recommended (Caleb, 2026-12-30: "go through all the recommended lands, all the recommended creatures"): what to add to
/// this deck, best first, by kind, each with why. The picks are DeckRecommender's, worked out on the phone; cards that would
/// push the deck past its bracket are left out.
struct DeckRecommendations: View {
    let draft: NativeDeckDraft
    let metadata: NativeDeckMetadataCatalogue
    let near: [NearCombo]
    let bracket: CommanderBracket
    let count: (String) -> Int
    /// nil while the deck can't be edited.
    let add: ((String) -> Void)?
    let remove: (String) -> Void
    let inspect: (String) -> Void
    @State private var kind = Kind.all
    @State private var plan: [String] = []
    @State private var board = Board()
    @State private var loaded = false

    enum Kind: String, CaseIterable, Identifiable {
        case all, picks, combos, creatures, instants, sorceries, enchantments, artifacts, planeswalkers, lands, ramp, cardFlow, interaction, boardWipe
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: String(localized: "All")
            case .picks: String(localized: "Top picks")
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
            case .combos: return false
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
    struct Board { var shelves: [Kind: [Entry]] = [:]; var themes: [(theme: DeckRecommender.Theme, cover: [String])] = [] }
    private struct Input: Equatable { let draft: NativeDeckDraft; let plan: [String]; let bracket: CommanderBracket }
    private var commanders: [String] { DeckStudioDraftPresentation.commanders(draft) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !board.themes.isEmpty { plans }
            chips
            if kind == .combos { combos(all: true) }
            else if kind != .all { grid(kind) }
            else {
                shelf(.picks)
                if !near.isEmpty { combos(all: false) }
                ForEach([Kind.creatures, .instants, .sorceries, .enchantments, .artifacts, .planeswalkers, .lands]) { shelf($0) }
            }
        }
        .task(id: Input(draft: draft, plan: plan, bracket: bracket)) { await work() }
        .onAppear { plan = DeckPlanPreference.plan(commanders) }
    }

    // MARK: The plan

    private var plans: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 11) {
                ForEach(board.themes, id: \.theme.id) { item in
                    let lit = plan.contains(item.theme.id)
                    Button {
                        GameAudio.shared.play(.uiTap)
                        plan = lit ? plan.filter { $0 != item.theme.id } : (plan + [item.theme.id]).suffix(2)
                        DeckPlanPreference.set(plan, for: commanders)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            ShowcaseFan(names: item.cover, metadata: metadata, width: 84)
                            Text(item.theme.label).font(ArenaMenuStyle.title(17)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .padding(12)
                        .background(DeckStudioPalette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(lit ? ArenaMenuStyle.gold : .white.opacity(0.14), lineWidth: lit ? 2.5 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.theme.label).accessibilityAddTraits(lit ? .isSelected : [])
                    .accessibilityIdentifier("deckStudio.plan.\(item.theme.id)")
                }
            }
            .padding(2)
        }
        .scrollIndicators(.hidden).scrollClipDisabled()
    }

    // MARK: The kinds

    private var chips: some View {
        let needs = Dictionary(uniqueKeysWithValues: DeckFill.needs(draft, catalogue: metadata).map { ($0.need, $0) })
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Kind.allCases.filter { $0 == .all || ($0 == .combos ? !near.isEmpty : board.shelves[$0]?.isEmpty == false) }) { item in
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
            Text(kind.title).font(ArenaMenuStyle.title(21)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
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
                            Image(systemName: held > 0 ? "checkmark" : "plus").font(.system(size: 17, weight: .heavy))
                                .foregroundStyle(held > 0 ? Color(red: 0.03, green: 0.13, blue: 0.05) : Color(red: 0.17, green: 0.06, blue: 0.01))
                                .frame(width: 38, height: 38)
                                .background(held > 0 ? AnyShapeStyle(Color(red: 0.50, green: 0.88, blue: 0.55)) : AnyShapeStyle(ArenaMenuStyle.orange), in: Circle())
                                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                                .frame(width: 50, height: 50).contentShape(Rectangle())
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) { ForEach(near) { combo($0) } }
            } else {
                ScrollView(.horizontal) { HStack(spacing: 12) { ForEach(near.prefix(8)) { combo($0).frame(width: 300) } } }
                    .scrollIndicators(.hidden).scrollClipDisabled()
            }
        }
    }

    private func combo(_ item: NearCombo) -> some View {
        let pieces = item.combo.cards, width: CGFloat = pieces.count > 2 ? 82 : 116
        return VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(Array(pieces.prefix(3).enumerated()), id: \.offset) { index, name in
                    if index > 0 { Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold) }
                    Button { inspect(name) } label: {
                        ShowcaseCard(name: name, card: metadata.card(named: name), width: width, style: .compact)
                            .overlay(RoundedRectangle(cornerRadius: width / 13, style: .continuous)
                                .strokeBorder(name == item.missing ? ArenaMenuStyle.gold : .clear, lineWidth: 2.5))
                    }.buttonStyle(.plain)
                }
            }
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.combo.results.first ?? "").font(ArenaMenuStyle.title(15.5)).lineLimit(2).foregroundStyle(ArenaMenuStyle.text)
                    if pieces.count == 2, bracket < .highPower {
                        Text("Moves your deck to \(CommanderBracket.highPower.name)").font(ArenaMenuStyle.font(12, .medium))
                            .foregroundStyle(SwellStyle.bracket(4)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                Spacer(minLength: 0)
                if let add {
                    Button("Add") { GameAudio.shared.play(.uiTap); add(item.missing) }
                        .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true)).accessibilityLabel("Add \(item.missing) to deck")
                }
            }
        }
        .padding(12)
        .background(DeckStudioPalette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
    }

    // MARK: Working it out

    private func work() async {
        guard !commanders.isEmpty, let recommender = await DeckDataStore.shared.recommender(metadata) else { return }
        // Several adds in a row ask once.
        if loaded { do { try await Task.sleep(for: .milliseconds(250)) } catch { return } }
        let (commanders, plan, bracket, first) = (self.commanders, self.plan, self.bracket, board.themes.isEmpty)
        let deck = draft.rows.filter { DeckStudioDraftPresentation.section($0) == "deck" }.map(\.cardName)
        let result = await Task.detached(priority: .userInitiated) { () -> Board in
            let rules = BracketRules.bundled, held = deck + commanders
            // Cards just added stay on their shelf, checked, until the page is opened again.
            var input = DeckRecommender.Input(commanders: commanders, deck: deck, plan: plan,
                                              excluded: rules.blocked(at: bracket, given: rules.evaluate(cardNames: held), deck: held).union(NativeDeckDraft.basicLandNames))
            let all = recommender.recommend(input)
            func entries(_ picks: some Sequence<DeckRecommender.Pick>, _ limit: Int) -> [Entry] {
                picks.prefix(limit).map { Entry(card: $0.card, reason: recommender.reason($0.card, input)) }
            }
            var board = Board()
            for kind in Kind.allCases where ![.all, .picks, .combos].contains(kind) { board.shelves[kind] = entries(all.lazy.filter { kind.holds($0.card) }, 60) }
            input.popular = 0.3
            board.shelves[.picks] = entries(recommender.recommend(input).lazy.filter { Kind.picks.holds($0.card) }, 60)
            if first {
                var used = Set<String>()
                for theme in recommender.themes(commanders).prefix(6) {
                    let cover = recommender.showing(theme: theme.id, input).lazy.map(\.card.name).filter { !used.contains($0) }.prefix(3)
                    guard cover.count == 3 else { continue }
                    used.formUnion(cover); board.themes.append((theme, Array(cover)))
                }
            }
            return board
        }.value
        guard !Task.isCancelled else { return }
        board = Board(shelves: result.shelves, themes: first ? result.themes : board.themes)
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
