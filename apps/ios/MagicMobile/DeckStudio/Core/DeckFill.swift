import Foundation

/// Fill to 100 (Caleb, 2026-12-01; on the recommendations since 2026-12-30): completes a deck from its commander, the plan
/// chosen and the cards already in it, inside its bracket. The choosing is DeckRecommender.fill (web `deckStudio/fill.ts`);
/// this reads the draft and counts what a deck needs. Checked by DeckFillTests.
enum DeckFill {
    struct Add: Equatable { let name: String; let quantity: Int }
    typealias Card = NativeDeckMetadataCatalogue.Card

    static let targets = (lands: 37, ramp: 10, cardFlow: 10, interaction: 10, boardWipe: 2)

    private static func section(_ raw: String) -> String { raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private static func isCommanderRow(_ row: NativeDeckRow) -> Bool {
        row.isPrimaryCommander || ["commander", "commanders"].contains(section(row.section))
    }
    private static func isMain(_ raw: String) -> Bool { ["main", "deck", ""].contains(section(raw)) }
    private static func isLand(_ card: Card?) -> Bool { card?.types?.contains("LAND") == true }

    /// How many cards the deck lacks to reach 100 (its commanders and main deck).
    static func room(_ draft: NativeDeckDraft) -> Int {
        100 - draft.rows.filter { isMain($0.section) || isCommanderRow($0) }.reduce(0) { $0 + $1.quantity }
    }

    /// A new deck's first legendary creature leads it (web DeckStudio's catalogue shelf).
    static func leadsNewDeck(_ card: Card?, draft: NativeDeckDraft, section destination: String) -> Bool {
        guard let card, draft.rows.isEmpty, isMain(destination) else { return false }
        return DeckStudioCatalogueSearch.isCommanderCandidate(card)
    }

    /// A need the builder's Suggested row counts against the template (`targets`).
    enum Need: String, CaseIterable, Identifiable, Sendable {
        case lands, ramp, cardFlow, interaction, boardWipe
        var id: String { rawValue }
        var target: Int {
            switch self {
            case .lands: return targets.lands
            case .ramp: return targets.ramp
            case .cardFlow: return targets.cardFlow
            case .interaction: return targets.interaction
            case .boardWipe: return targets.boardWipe
            }
        }
    }

    /// The deck's lands and roles against the template: what the Suggested row's need chips show (web `deckNeeds`).
    static func needs(_ draft: NativeDeckDraft, catalogue: NativeDeckMetadataCatalogue) -> [(need: Need, have: Int, target: Int)] {
        var have: [Need: Int] = [:]
        for row in draft.rows where isMain(row.section) && !isCommanderRow(row) {
            let card = catalogue.card(named: row.cardName)
            if isLand(card) { have[.lands, default: 0] += row.quantity }
            for need in Need.allCases where need != .lands && card?.roles.contains(need.rawValue) == true { have[need, default: 0] += row.quantity }
        }
        return Need.allCases.map { ($0, have[$0] ?? 0, $0.target) }
    }

    /// The commanders the app's own decks lead with, most used first (a new deck's commander picker).
    static func leaders(_ curated: [DeckList], catalogue: NativeDeckMetadataCatalogue?) -> [String] {
        var seen: [String: Int] = [:]
        for list in curated {
            let names = (list.commander.map { [$0] } ?? []) + list.entries.filter { ["commander", "commanders"].contains(section($0.section)) }
            for name in Set(names.map { catalogue?.card(named: $0.cardName)?.name ?? $0.cardName }) { seen[name, default: 0] += 1 }
        }
        return seen.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }

    /// What to add so the deck reaches 100: nothing without a commander the catalogue knows, or when it is already full.
    static func fill(_ draft: NativeDeckDraft, catalogue: NativeDeckMetadataCatalogue, recommender: DeckRecommender, rules: BracketRules,
                     bracket: CommanderBracket, plan: [String] = []) -> [Add] {
        let commanders = draft.rows.filter(isCommanderRow).compactMap { catalogue.card(named: $0.cardName)?.name }
        guard !commanders.isEmpty, room(draft) > 0 else { return [] }
        let deck = draft.rows.filter { isMain($0.section) && !isCommanderRow($0) }
            .flatMap { Array(repeating: catalogue.card(named: $0.cardName)?.name ?? $0.cardName, count: $0.quantity) }
        return recommender.fill(.init(commanders: commanders, deck: deck, plan: plan), rules: rules, bracket: bracket).map { Add(name: $0.name, quantity: $0.quantity) }
    }

    /// The adds on the main deck, as one draft change (the editor's history makes it one Undo).
    static func apply(_ adds: [Add], to draft: inout NativeDeckDraft) throws {
        for add in adds { try DeckStudioEditorOperations.add(in: &draft, name: add.name, quantity: add.quantity, section: "deck") }
    }
}
