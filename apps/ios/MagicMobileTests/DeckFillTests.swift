import XCTest
@testable import MagicMobile

/// Fill to 100, the deck wizard (DeckStudio/Core/DeckFill.swift), on the real catalogue and the app's own curated decks.
/// A port of the web's test/deckFill.test.ts.
final class DeckFillTests: XCTestCase {
    private static let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("MagicMobile/Resources")
    private static var shared: (catalogue: NativeDeckMetadataCatalogue, curated: [DeckList], excluded: Set<String>)?

    private var catalogue: NativeDeckMetadataCatalogue!
    private var curated: [DeckList] = []
    private var excluded: Set<String> = []

    override func setUpWithError() throws {
        if Self.shared == nil {
            let rules = try JSONDecoder().decode(BracketRules.self, from: Data(contentsOf: Self.resources.appendingPathComponent("commander-brackets.json")))
            let aiDecks = try AIDeckPool.decode(Data(contentsOf: Self.resources.appendingPathComponent("ai-decks.json")))
            Self.shared = (try NativeDeckMetadataCatalogue.bundled(), PreconCatalog.all.map(\.deckList) + aiDecks.map(\.deckList),
                           DeckFill.excluded(rules))
        }
        (catalogue, curated, excluded) = Self.shared!
        XCTAssertGreaterThan(curated.count, 10)
        XCTAssertFalse(excluded.isEmpty)
    }

    private func withCommander(_ name: String) throws -> NativeDeckDraft {
        var draft = NativeDeckDraft(name: "Test", rows: [])
        try DeckStudioEditorOperations.replacePrimaryCommander(in: &draft, name: name, keepOld: false)
        return draft
    }
    private func fill(_ draft: NativeDeckDraft) -> [DeckFill.Add] {
        DeckFill.fill(draft, catalogue: catalogue, curated: curated, excluded: excluded)
    }
    private func apply(_ draft: NativeDeckDraft) throws -> NativeDeckDraft {
        var next = draft
        try DeckFill.apply(fill(draft), to: &next)
        return next
    }
    private func count(_ draft: NativeDeckDraft) -> Int { draft.rows.reduce(0) { $0 + $1.quantity } }
    private func card(_ name: String) -> NativeDeckMetadataCatalogue.Card { catalogue.card(named: name)! }

    func testBuildsALegalLookingHundred() throws {
        for commander in ["Krenko, Mob Boss", "Atraxa, Praetors' Voice", "Isamaru, Hound of Konda", "Kozilek, the Great Distortion"] {
            let filled = try apply(withCommander(commander))
            XCTAssertEqual(count(filled), 100, commander)
            XCTAssertEqual(DeckFill.room(filled), 0, commander)
            let identity = Set(card(commander).colorIdentity!)
            for row in filled.rows {
                let found = card(row.cardName)
                XCTAssertTrue(found.colorIdentity!.allSatisfy(identity.contains), "\(commander): \(row.cardName)")
                // Singleton but for basics, and nothing that would lift it past Battlecruiser.
                if !found.typeLine!.hasPrefix("Basic") { XCTAssertEqual(row.quantity, 1, "\(commander): \(row.cardName)") }
                XCTAssertFalse(excluded.contains(found.name), "\(commander): \(row.cardName)")
            }
            XCTAssertEqual(BracketRules(brackets: [], gameChangers: excluded, fastMana: [], massLandDenial: [], extraTurns: [], combos: [])
                .evaluate(cardNames: filled.rows.map(\.cardName)).gameChangers, [], commander)
            let lands = filled.rows.filter { card($0.cardName).types!.contains("LAND") }.reduce(0) { $0 + $1.quantity }
            XCTAssertEqual(lands, DeckFill.targets.lands, commander)
            XCTAssertNoThrow(try filled.deck(), commander)
        }
    }

    func testFillsTheTemplateAndLeansOnTheCommandersPlan() throws {
        let filled = try apply(withCommander("Krenko, Mob Boss"))
        let cards = filled.rows.map { card($0.cardName) }
        func role(_ key: String) -> Int { cards.filter { $0.roles.contains(key) }.count }
        XCTAssertGreaterThanOrEqual(role("ramp"), 8)
        XCTAssertGreaterThanOrEqual(role("interaction"), 8)
        XCTAssertGreaterThanOrEqual(cards.filter { $0.typeLine?.contains("Goblin") == true }.count, 15)
    }

    func testKeepsWhatThePlayerChoseAndAddsNothingToAFullDeck() throws {
        var draft = try withCommander("Krenko, Mob Boss")
        try DeckStudioEditorOperations.add(in: &draft, name: "Goblin Chieftain", quantity: 1, section: "deck")
        try DeckStudioEditorOperations.add(in: &draft, name: "Mountain", quantity: 20, section: "deck")
        XCTAssertFalse(fill(draft).contains { $0.name == "Goblin Chieftain" })
        let filled = try apply(draft)
        XCTAssertEqual(count(filled), 100)
        XCTAssertEqual(fill(filled), [])
        XCTAssertEqual(fill(NativeDeckDraft(name: "Empty", rows: [])), [])
    }

    func testFillIsOneEditUndoTakesBack() throws {
        let start = try withCommander("Krenko, Mob Boss")
        var history = DeckStudioEditHistory(start)
        try history.edit { try DeckFill.apply(fill(start), to: &$0) }
        XCTAssertEqual(count(history.value), 100)
        history.undo()
        XCTAssertEqual(history.value, start)
        XCTAssertFalse(history.canUndo)
    }

    func testANewDecksFirstLegendaryCreatureLeadsIt() throws {
        let empty = NativeDeckDraft(name: "Test", rows: [])
        XCTAssertTrue(DeckFill.leadsNewDeck(card("Krenko, Mob Boss"), draft: empty, section: "deck"))
        XCTAssertFalse(DeckFill.leadsNewDeck(card("Goblin Chieftain"), draft: empty, section: "deck"))
        XCTAssertFalse(DeckFill.leadsNewDeck(card("Krenko, Mob Boss"), draft: empty, section: "maybeboard"))
        XCTAssertFalse(DeckFill.leadsNewDeck(card("Krenko, Mob Boss"), draft: try withCommander("Isamaru, Hound of Konda"), section: "deck"))
        XCTAssertEqual(DeckFill.room(try withCommander("Krenko, Mob Boss")), 99)
    }
}
