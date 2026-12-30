import XCTest
@testable import MagicMobile

/// Fill to 100, the deck wizard (DeckStudio/Core/DeckFill.swift), on the real catalogue.
/// A port of the web's test/deckFill.test.ts.
final class DeckFillTests: XCTestCase {
    private static let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("MagicMobile/Resources")
    private static var shared: (catalogue: NativeDeckMetadataCatalogue, recommender: DeckRecommender, rules: BracketRules)?

    private var catalogue: NativeDeckMetadataCatalogue!
    private var recommender: DeckRecommender!
    private var rules: BracketRules!

    override func setUpWithError() throws {
        if Self.shared == nil {
            func data(_ name: String) throws -> Data { try Data(contentsOf: Self.resources.appendingPathComponent(name)) }
            let catalogue = try NativeDeckMetadataCatalogue.bundled()
            Self.shared = (catalogue, try DeckRecommender(data: data("deck-recommendations.json"), catalogue: catalogue, combos: ComboIndex(data: data("deck-combos.json"))),
                           try JSONDecoder().decode(BracketRules.self, from: data("commander-brackets.json")))
        }
        (catalogue, recommender, rules) = Self.shared!
    }

    private func withCommander(_ name: String) throws -> NativeDeckDraft {
        var draft = NativeDeckDraft(name: "Test", rows: [])
        try DeckStudioEditorOperations.replacePrimaryCommander(in: &draft, name: name, keepOld: false)
        return draft
    }
    private func fill(_ draft: NativeDeckDraft, _ bracket: CommanderBracket = .battlecruiser) -> [DeckFill.Add] {
        DeckFill.fill(draft, catalogue: catalogue, recommender: recommender, rules: rules, bracket: bracket)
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
            }
            XCTAssertEqual(rules.evaluate(cardNames: filled.rows.map(\.cardName)).minimum, .battlecruiser, commander)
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
        XCTAssertGreaterThanOrEqual(cards.filter { $0.typeLine?.contains("Goblin") == true }.count, 25)
        XCTAssertFalse(cards.contains { $0.typeLine?.contains("Dragon") == true })
        let high = fill(try withCommander("Krenko, Mob Boss"), .highPower).map(\.name), report = rules.evaluate(cardNames: high + ["Krenko, Mob Boss"])
        XCTAssertFalse(report.gameChangers.isEmpty)
        XCTAssertLessThanOrEqual(report.minimum.rawValue, 4)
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
