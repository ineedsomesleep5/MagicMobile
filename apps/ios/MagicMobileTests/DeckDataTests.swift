import XCTest
@testable import MagicMobile

/// The deck builder's combos, prices and needs (DeckStudio/Core/DeckData.swift, DeckFill.needs), against the shipped
/// files. Ports of the web's test/deckData.test.ts and test/deckFill.test.ts.
final class DeckDataTests: XCTestCase {
    private static let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("MagicMobile/Resources")
    private static var shared: (combos: ComboIndex, prices: CardPrices)?
    private var combos: ComboIndex!
    private var prices: CardPrices!

    override func setUpWithError() throws {
        if Self.shared == nil {
            Self.shared = (try ComboIndex(data: Data(contentsOf: Self.resources.appendingPathComponent("deck-combos.json"))),
                           try CardPrices(data: Data(contentsOf: Self.resources.appendingPathComponent("card-prices.json"))))
        }
        (combos, prices) = Self.shared!
    }

    // MARK: Combos

    func testFindsATwoCardComboTheDeckHoldsAndWhatItDoes() throws {
        let complete = combos.find(["Thassa's Oracle", "Demonic Consultation", "Island", "Sol Ring"]).complete
        let oracle = try XCTUnwrap(complete.first { $0.cards.contains("Thassa's Oracle") && $0.cards.contains("Demonic Consultation") })
        XCTAssertEqual(oracle.cards.count, 2)
        XCTAssertTrue(["Win the game", "Each opponent loses"].contains { oracle.results.first?.contains($0) == true }, "\(oracle.results)")
        XCTAssertTrue(oracle.link?.absoluteString.hasPrefix("https://commanderspellbook.com/combo/") == true)
    }

    func testNamesTheOneCardADeckIsMissingWithinWhatTheDeckMayAdd() {
        let found = combos.find(["Isochron Scepter"])
        XCTAssertEqual(found.complete, [])
        XCTAssertTrue(found.near.contains { $0.missing == "Dramatic Reversal" })
        let blocked = combos.find(["Isochron Scepter"], allowed: { $0 != "Dramatic Reversal" })
        XCTAssertFalse(blocked.near.contains { $0.missing == "Dramatic Reversal" })
    }

    func testDropsABiggerComboThatOnlyRepeatsASmallerOneWithTheSameResult() {
        let deck = ["Isochron Scepter", "Dramatic Reversal", "Sol Ring", "Arcane Signet", "Mind Stone", "Thought Vessel", "Fellwar Stone"]
        let complete = combos.find(deck).complete
        XCTAssertFalse(complete.isEmpty)
        for combo in complete {
            XCTAssertFalse(complete.contains { other in
                other.id != combo.id && other.cards.count < combo.cards.count && other.cards.allSatisfy(combo.cards.contains)
                    && other.results.first == combo.results.first
            }, combo.id)
        }
    }

    func testDecodesTheWholeFileQuickly() throws {
        let data = try Data(contentsOf: Self.resources.appendingPathComponent("deck-combos.json"))
        let start = Date()
        _ = try ComboIndex(data: data)
        XCTAssertLessThan(Date().timeIntervalSince(start), 3, "1.6 MB of compact rows")
        XCTAssertThrowsError(try ComboIndex(data: Data(#"{"schemaVersion":2,"cards":[],"results":[],"combos":[]}"#.utf8)))
    }

    // MARK: Prices

    func testPricesADeckWithBasicsFreeAndUnknownCardsCountedApart() throws {
        let sol = try XCTUnwrap(prices.card("Sol Ring"))
        XCTAssertGreaterThan(sol, 0)
        let estimate = prices.deck([(name: "Sol Ring", quantity: 1), (name: "Forest", quantity: 30), (name: "Not A Real Card", quantity: 2)])
        XCTAssertEqual(estimate.cents, sol)
        XCTAssertEqual(estimate.unpriced, 2)
        XCTAssertNotNil(prices.asOf.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression))
    }

    func testReadsWholeDollarsAndTheShortDate() {
        XCTAssertEqual(DeckDataFormat.dollars(123_456), "$1,235")
        XCTAssertEqual(DeckDataFormat.dollars(5_000), "$50")
        XCTAssertEqual(DeckDataFormat.dollars(100_000), "$1,000")
        XCTAssertEqual(DeckDataFormat.priceDate("2026-12-02"), "Dec 2")
    }

    func testTheBudgetFilterDropsDecksOverItOrUnpriced() {
        func item(_ id: String, _ cents: Int?) -> DeckStudioShelfItem {
            DeckStudioShelfItem(id: id, name: id, commanders: [], tags: [], origin: .local, updatedAt: nil, priceCents: cents)
        }
        var query = DeckStudioLibraryQuery()
        query.budget = 10_000
        XCTAssertTrue(query.isRefined)
        XCTAssertEqual(query.apply(to: [item("cheap", 4_000), item("dear", 40_000), item("unknown", nil)], favorites: []).map(\.id), ["cheap"])
    }

    // MARK: Suggestions

    private func card(_ name: String, colorIdentity: [String] = [], types: [String] = ["CREATURE"], typeLine: String? = nil,
                      oracle: String? = nil, roles: [String] = []) -> [String: Any] {
        var value: [String: Any] = ["types": types, "manaValue": 2, "colorIdentity": colorIdentity, "setCodes": [], "roles": roles,
                                    "typeLine": typeLine ?? (types.contains("CREATURE") ? "Creature" : types[0].capitalized)]
        if let oracle { value["oracleText"] = oracle }
        return value
    }
    private func catalogue() throws -> NativeDeckMetadataCatalogue {
        let metadata: [String: [String: Any]] = [
            "Goblin Boss": card("Goblin Boss", colorIdentity: ["R"], typeLine: "Legendary Creature — Goblin", oracle: "Goblins you control get +1/+0."),
            "Goblin Raider": card("Goblin Raider", colorIdentity: ["R"], typeLine: "Creature — Goblin"),
            "Arcane Signet": card("Arcane Signet", types: ["ARTIFACT"], roles: ["ramp"]),
            "Lightning Bolt": card("Lightning Bolt", colorIdentity: ["R"], types: ["INSTANT"], roles: ["interaction"]),
            "Counterspell": card("Counterspell", colorIdentity: ["U"], types: ["INSTANT"], roles: ["interaction"]),
            "Mountain": card("Mountain", types: ["LAND"], typeLine: "Basic Land — Mountain"),
            "Mana Crypt": card("Mana Crypt", types: ["ARTIFACT"], roles: ["ramp"]),
        ]
        let payload: [String: Any] = ["schemaVersion": 1, "sourceMetadataSHA256": String(repeating: "a", count: 64),
                                      "cards": metadata.keys.sorted().map { ["name": $0] }, "cardMetadata": metadata]
        return try NativeDeckMetadataCatalogue(catalogueData: JSONSerialization.data(withJSONObject: payload))
    }
    private func list(_ names: [String]) -> DeckList {
        DeckList(name: "List", commander: nil, entries: names.map { DeckEntry(cardName: $0, quantity: 1, section: "deck") })
    }
    private var curated: [DeckList] {
        [list(["Goblin Raider", "Arcane Signet", "Lightning Bolt", "Counterspell", "Mana Crypt"]), list(["Arcane Signet", "Lightning Bolt"])]
    }
    private func boss() throws -> NativeDeckDraft {
        var draft = NativeDeckDraft(name: "", rows: [])
        try DeckStudioEditorOperations.startWithCommander(in: &draft, name: "Goblin Boss")
        return draft
    }

    func testCountsTheDecksNeedsAgainstTheTemplate() throws {
        var draft = try boss()
        try DeckStudioEditorOperations.add(in: &draft, name: "Arcane Signet", quantity: 1, section: "deck")
        let needs = DeckFill.needs(draft, catalogue: try catalogue()).map { "\($0.need.rawValue) \($0.have)/\($0.target)" }
        XCTAssertEqual(needs, ["lands 0/37", "ramp 1/10", "cardFlow 0/10", "interaction 0/10", "boardWipe 0/2"])
    }

    func testANewDecksCommandersAreTheOnesTheAppsDecksLeadWithMostUsedFirst() throws {
        let lists = [DeckList(name: "A", commander: DeckEntry(cardName: "Goblin Boss", quantity: 1, section: "commander"), entries: []),
                     DeckList(name: "B", commander: DeckEntry(cardName: "Goblin Boss", quantity: 1, section: "commander"), entries: []),
                     DeckList(name: "C", commander: nil, entries: [DeckEntry(cardName: "Goblin Raider", quantity: 1, section: "commander")])]
        XCTAssertEqual(DeckFill.leaders(lists, catalogue: try catalogue()), ["Goblin Boss", "Goblin Raider"])
    }

    /// Each card counts once, under its main job, and the kinds add up to the deck.
    func testDeckMakeupPutsEachCardUnderOneKind() {
        XCTAssertEqual(DeckMakeup.of(types: ["LAND"], roles: ["ramp"]), .lands)
        XCTAssertEqual(DeckMakeup.of(types: ["SORCERY"], roles: ["cardFlow", "boardWipe"]), .removal)
        XCTAssertEqual(DeckMakeup.of(types: ["ARTIFACT"], roles: ["ramp", "cardFlow"]), .ramp)
        XCTAssertEqual(DeckMakeup.of(types: ["CREATURE"], roles: ["tutor"]), .plan)
        XCTAssertEqual(DeckMakeup.of(types: nil, roles: []), .plan)
        let kinds = DeckMakeup.count([(.lands, 37), (.plan, 1), (.ramp, 10), (.plan, 52)])
        XCTAssertEqual(kinds.map(\.kind), [.plan, .lands, .ramp])
        XCTAssertEqual(kinds.map(\.count), [53, 37, 10])
    }

    /// A legend's text says its name, as printed; another card's says "This" to open a sentence and "this" inside one.
    func testRulesTextNamesItsCard() {
        XCTAssertEqual(ShowcaseText.named("Put a counter on {this}, then draw.", "Jadzia Dax, Living Legacy", legendary: true), "Put a counter on Jadzia Dax, then draw.")
        XCTAssertEqual(ShowcaseText.named("{this} enters with X counters. {this} can't block.", "Walking Ballista", legendary: false), "This enters with X counters. This can't block.")
        XCTAssertEqual(ShowcaseText.named("Converge — {this} enters with a counter on {this}.", "Crystalline Crawler", legendary: false), "Converge — This enters with a counter on this.")
        XCTAssertEqual(ShowcaseText.named("Draw a card.", "Opt", legendary: false), "Draw a card.")
    }

    /// A line break in the engine's text is a line here, never two sentences run together.
    func testLineBreaksKeepSentencesApart() {
        XCTAssertEqual(ShowcaseText.lines("Counter target spell.<br>Draw a card."), ["Counter target spell.", "Draw a card."])
    }

    /// A name never breaks inside a word: its longest word fits the line (TestFlight 87 showed "Crystallin e Crawler").
    func testNamesShrinkToTheirLongestWord() {
        XCTAssertEqual(ShowcaseText.size("Opt", 14, width: 80), 14)
        let size = ShowcaseText.size("Crystalline Crawler", 13.5, width: 50)
        XCTAssertLessThan(size, 13.5)
        XCTAssertLessThanOrEqual(size * 0.6 * 11, 50.001)
        XCTAssertGreaterThanOrEqual(ShowcaseText.size("Asmoranomardicadaistinaculdacar", 14, width: 40), 6)
    }

    /// The kept lines are the same as fresh ones, with and without reminder text.
    func testRulesLinesAreKeptPerCard() {
        let rules = "Flying (It can fly.)\nVigilance\nDraw a card."
        XCTAssertEqual(ShowcaseText.lines(rules), ShowcaseText.lines(rules))
        XCTAssertNotEqual(ShowcaseText.lines(rules), ShowcaseText.lines(rules, reminders: true))
    }
}
