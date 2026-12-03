import XCTest
@testable import MagicMobile

/// Commander Draft (DeckStudio/Core/CommanderDraft.swift), a port of the web's test/commanderDraft.test.ts, plus the web's
/// own results for the same seeds, so a seed gives the same draft on both platforms.
final class CommanderDraftTests: XCTestCase {
    private typealias Draft = CommanderDraft

    /// The web test's catalogue: four leaders and forty spells a colour, thirty relics and a Mountain.
    private static let fake: (catalogue: NativeDeckMetadataCatalogue, curated: [DeckList]) = {
        var cards: [(name: String, meta: [String: Any])] = []
        for c in ["W", "U", "B", "R", "G"] {
            for i in 0..<4 {
                cards.append(("\(c) Leader \(i)", ["typeLine": "Legendary Creature — Human", "types": ["CREATURE"], "colorIdentity": [c],
                                                   "manaCost": "{2}{\(c)}", "manaValue": 3, "setCodes": [String]()]))
            }
            for i in 0..<40 {
                cards.append(("\(c) Spell \(i)", ["typeLine": "Instant", "types": ["INSTANT"], "colorIdentity": [c],
                                                  "manaCost": "{1}{\(c)}", "manaValue": 2 + i % 5, "setCodes": [String]()]))
            }
        }
        for i in 0..<30 {
            cards.append(("Relic \(i)", ["typeLine": "Artifact", "types": ["ARTIFACT"], "colorIdentity": [String](), "manaCost": "{2}",
                                         "manaValue": 2, "setCodes": [String]()]))
        }
        cards.append(("Mountain", ["typeLine": "Basic Land — Mountain", "types": ["LAND"], "colorIdentity": ["R"], "setCodes": [String]()]))
        let json: [String: Any] = [
            "schemaVersion": 1, "sourceMetadataSHA256": String(repeating: "a", count: 64),
            "cards": cards.map { ["name": $0.name] },
            "cardMetadata": Dictionary(uniqueKeysWithValues: cards.map { ($0.name, $0.meta) }),
        ]
        let catalogue = try! NativeDeckMetadataCatalogue(catalogueData: JSONSerialization.data(withJSONObject: json))
        let all = cards.enumerated().map { DeckEntry(cardName: $1.name, quantity: 1, section: $0 % 3 == 0 ? "commanders" : "deck") }
        let spells = cards.filter { $0.name.contains("Spell 1") }.map { DeckEntry(cardName: $0.name, quantity: 1, section: "deck") }
        return (catalogue, [DeckList(name: "All", commander: nil, entries: all), DeckList(name: "Spells", commander: nil, entries: spells)])
    }()

    private var catalogue: NativeDeckMetadataCatalogue { Self.fake.catalogue }
    private var pool: Draft.Pool { Draft.pool(Self.fake.catalogue, curated: Self.fake.curated) }

    private func draftToEnd(_ seed: Int, pool: Draft.Pool, catalogue: NativeDeckMetadataCatalogue) throws -> (state: Draft.State, turns: Int) {
        var state = Draft.start(pool, seed: seed)
        var turns = 0
        while !state.isOver {
            state = try Draft.pick(state, mine: Array(state.packs[0].prefix(2)), pool: pool, catalogue: catalogue)
            turns += 1
        }
        return (state, turns)
    }

    func testSeededRandomMatchesTheWeb() {
        let random = Draft.seededRandom(12345)
        XCTAssertEqual([random(), random(), random()], [0.9797282677609473, 0.3067522644996643, 0.484205421525985])
    }

    func testPoolComesFromTheAppsDecksWithoutBasicsCommandersApart() {
        XCTAssertEqual(pool.commanders.count, 20)
        XCTAssertFalse(pool.cards.contains("Mountain"))
        XCTAssertEqual(pool.cards.count, 230)
    }

    func testOpensEightPacksWithTwoCommandersEachTheSameForTheSameSeed() {
        let state = Draft.start(pool, seed: 42)
        XCTAssertEqual(state.packs.count, Draft.drafters)
        for pack in state.packs {
            XCTAssertEqual(pack.count, Draft.packSize)
            XCTAssertEqual(Set(pack).count, Draft.packSize)
            XCTAssertEqual(pack.filter { $0.contains("Leader") }.count, 2)
        }
        XCTAssertEqual(Draft.start(pool, seed: 42), state)
        XCTAssertNotEqual(Draft.start(pool, seed: 43).packs, state.packs)
        // The web's first pack for seed 42.
        XCTAssertEqual(state.packs[0], ["U Leader 0", "R Leader 0", "W Spell 14", "U Spell 12", "G Spell 0", "Relic 1", "G Spell 29", "Relic 3",
                                        "W Spell 17", "R Spell 34", "G Spell 24", "W Spell 2", "U Spell 28", "G Spell 36", "G Spell 13", "R Spell 5",
                                        "U Spell 15", "Relic 27", "B Spell 0", "W Spell 10"])
    }

    func testTakesTwoAPickRefusesOtherPicksAndEndsWithSixtyEach() throws {
        let state = Draft.start(pool, seed: 7)
        XCTAssertThrowsError(try Draft.pick(state, mine: [state.packs[0][0]], pool: pool, catalogue: catalogue))
        XCTAssertThrowsError(try Draft.pick(state, mine: ["Nope", state.packs[0][0]], pool: pool, catalogue: catalogue))
        XCTAssertEqual(state.pickNumber.pack, 1)
        XCTAssertEqual(state.pickNumber.pick, 1)
        let (done, turns) = try draftToEnd(7, pool: pool, catalogue: catalogue)
        XCTAssertEqual(turns, Draft.packs * Draft.packSize / 2)
        for picks in done.picks { XCTAssertEqual(picks.count, 60) }
        // Every AI drafter took a commander and stayed mostly in its colours.
        for picks in done.picks.dropFirst() {
            let deck = try XCTUnwrap(Draft.buildDeck(picks, pool: pool, catalogue: catalogue))
            XCTAssertEqual(deck.size, Draft.deckMain + 1)
            XCTAssertEqual(Draft.problems(deck, catalogue: catalogue), [])
            XCTAssertGreaterThanOrEqual(deck.cards.count, 30)
        }
        // The web's drafter 4 for seed 7, its picks and its deck (the AI's sort and localeCompare ties included).
        XCTAssertEqual(Array(done.picks[3].prefix(8)), ["R Leader 2", "W Leader 0", "R Spell 1", "R Spell 12", "R Spell 10", "R Spell 24", "R Spell 12", "R Spell 20"])
        let deck = try XCTUnwrap(Draft.buildDeck(done.picks[3], pool: pool, catalogue: catalogue))
        XCTAssertEqual(deck.commander, "R Leader 2")
        XCTAssertEqual(deck.cards, ["R Spell 1", "R Spell 10", "R Spell 12", "R Spell 12", "R Spell 18", "R Spell 20", "R Spell 21", "R Spell 23",
                                    "R Spell 25", "R Spell 27", "R Spell 30", "R Spell 35", "R Spell 36", "R Spell 37", "R Spell 6", "Relic 0",
                                    "Relic 1", "Relic 1", "Relic 11", "Relic 14", "Relic 23", "Relic 29", "Relic 3", "Relic 4", "R Spell 24",
                                    "R Spell 24", "R Spell 29", "R Spell 29", "R Spell 39", "R Spell 9", "R Spell 9", "R Spell 9"])
        XCTAssertEqual(deck.basics, [.init(name: "Mountain", count: 27)])
    }

    func testPassesLeftThenRightThenLeft() throws {
        let state = Draft.start(pool, seed: 3)
        let next = try Draft.pick(state, mine: Array(state.packs[0].prefix(2)), pool: pool, catalogue: catalogue)
        // Drafter 0 now holds what was drafter 7's pack (passed left), minus its two picks.
        XCTAssertTrue(next.packs[0].allSatisfy(state.packs[Draft.drafters - 1].contains))
    }

    func testChecksTheDeckTheWayTheEngineDoes() {
        let deck = Draft.Deck(commander: "R Leader 0", cards: ["R Spell 1", "R Spell 1", "U Spell 2"],
                              basics: [.init(name: "Mountain", count: 50), .init(name: "Island", count: 1)])
        let problems = Draft.problems(deck, catalogue: catalogue)
        XCTAssertTrue(problems.contains("Outside your colors: U Spell 2"))
        XCTAssertTrue(problems.contains("Island is outside your colors"))
        XCTAssertTrue(problems.contains("5 more cards to 60"))
        XCTAssertTrue(Draft.problems(Draft.Deck(commander: "R Spell 1", cards: [], basics: [.init(name: "Mountain", count: 59)]), catalogue: catalogue)
            .contains("Choose a commander"))
    }

    func testListsTheDeckForTheResolverWithCopiesAndBasicsCounted() {
        let list = Draft.deckList(Draft.Deck(commander: "R Leader 0", cards: ["R Spell 1", "R Spell 1", "Relic 0"],
                                             basics: [.init(name: "Mountain", count: 56)]), name: "Draft")
        XCTAssertEqual(list.commander, DeckEntry(cardName: "R Leader 0", quantity: 1, section: "commander"))
        XCTAssertEqual(list.entries, [DeckEntry(cardName: "R Spell 1", quantity: 2, section: "deck"), DeckEntry(cardName: "Relic 0", quantity: 1, section: "deck"),
                                      DeckEntry(cardName: "Mountain", quantity: 56, section: "deck")])
        XCTAssertEqual(list.totalCards, 60)
    }

    func testSavedDraftReplaysAndAStalePickStartsFresh() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "CommanderDraftTests"))
        defaults.removePersistentDomain(forName: "CommanderDraftTests")
        let first = Draft.start(pool, seed: 11)
        let turn = Array(first.packs[0].prefix(2))
        Draft.save(Draft.Saved(seed: 11, turns: [turn]), defaults)
        let saved = try XCTUnwrap(Draft.loadSaved(defaults))
        XCTAssertEqual(Draft.replay(saved, pool: pool, catalogue: catalogue), try Draft.pick(first, mine: turn, pool: pool, catalogue: catalogue))
        XCTAssertNil(Draft.replay(Draft.Saved(seed: 11, turns: [["Nope", "Gone"]]), pool: pool, catalogue: catalogue))
        Draft.save(nil, defaults)
        XCTAssertNil(Draft.loadSaved(defaults))
    }

    func testShowsOnlyOnAnEngineWithTheDraftFormat() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "CommanderDraftGateTests"))
        defaults.removePersistentDomain(forName: "CommanderDraftGateTests")
        XCTAssertFalse(Draft.isReady(upstreamCommit: "dac400ba1380f17492c9ad6a65ab60f12f28cd97", defaults: defaults))
        XCTAssertFalse(Draft.isReady(upstreamCommit: nil, defaults: defaults))
        XCTAssertTrue(Draft.isReady(upstreamCommit: "0123abcd", defaults: defaults))
        defaults.set(true, forKey: Draft.enabledKey)
        XCTAssertTrue(Draft.isReady(upstreamCommit: "dac400ba1380f17492c9ad6a65ab60f12f28cd97", defaults: defaults))
    }

    /// The real cards: the bundled catalogue and the app's decks give the web's pool, packs, picks and decks for seed 42.
    func testRealPoolMatchesTheWeb() throws {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("MagicMobile/Resources")
        let aiDecks = try AIDeckPool.decode(Data(contentsOf: resources.appendingPathComponent("ai-decks.json")))
        let catalogue = try NativeDeckMetadataCatalogue.bundled()
        let curated = PreconCatalog.all.map(\.deckList) + aiDecks.map(\.deckList)
        let pool = Draft.pool(catalogue, curated: curated)
        XCTAssertEqual(curated.count, 62)
        XCTAssertEqual(pool.commanders.count, 283)
        XCTAssertEqual(pool.cards.count, 1701)
        XCTAssertEqual(Array(pool.cards.prefix(5)), ["Abrade", "Abrupt Decay", "Absorb", "Abundant Growth", "Academy Manufactor"])
        XCTAssertEqual(Array(pool.commanders.prefix(3)), ["Abomination of Llanowar", "Aclazotz, Deepest Betrayal", "Adeline, Resplendent Cathar"])
        let (state, _) = try draftToEnd(42, pool: pool, catalogue: catalogue)
        XCTAssertEqual(Draft.start(pool, seed: 42).packs[0],
                       ["Nissa, Resurgent Animist", "Korlessa, Scale Singer", "Temple of Deceit", "Ravenous Chupacabra", "Craterhoof Behemoth",
                        "Master of Ceremonies", "Empty the Laboratory", "Phyrexian Arena", "The Meathook Massacre", "Kinsbaile Cavalier",
                        "Dryad Sophisticate", "Timber Gorge", "Shamanic Revelation", "Fiery Confluence", "Darkwater Catacombs", "Loaming Shaman",
                        "Return of the Wildspeaker", "Panharmonicon", "Acclaimed Contender", "King of the Pride"])
        XCTAssertEqual(Array(state.picks[1].prefix(12)),
                       ["Aryel, Knight of Windgrace", "Tergrid, God of Fright", "Phyrexian Arena", "Ravenous Chupacabra", "Feed the Swarm",
                        "Haven of the Spirit Dragon", "Archon of Redemption", "Crypt Rats", "Grand Abolisher", "High Market", "Blood Tribute", "Flare of Malice"])
        XCTAssertEqual(Array(state.picks[7].suffix(4)), ["Jace, Wielder of Mysteries", "Oath of Teferi", "Reckless Fireweaver", "Swarm of Rats"])
        let deck = try XCTUnwrap(Draft.buildDeck(state.picks[1], pool: pool, catalogue: catalogue))
        XCTAssertEqual(deck.commander, "Aryel, Knight of Windgrace")
        XCTAssertEqual(deck.cards.count, 47)
        XCTAssertEqual(Array(deck.cards.prefix(4)), ["Path to Exile", "Feed the Swarm", "Ashnod's Altar", "Phyrexian Arena"])
        XCTAssertEqual(Array(deck.cards.suffix(5)), ["Haven of the Spirit Dragon", "High Market", "Rogue's Passage", "Maelstrom of the Spirit Dragon", "Tainted Field"])
        XCTAssertEqual(deck.basics, [.init(name: "Plains", count: 5), .init(name: "Swamp", count: 7)])
        XCTAssertEqual(Array(Draft.commanderOptions(state.picks[0], catalogue: catalogue).prefix(3)),
                       ["Omnath, Locus of Creation", "Sidisi, Brood Tyrant", "Korvold, Fae-Cursed King"])
        XCTAssertEqual(Draft.spareCommander(state, pool: pool), "Jedit Ojanen of Efrava")
    }
}
