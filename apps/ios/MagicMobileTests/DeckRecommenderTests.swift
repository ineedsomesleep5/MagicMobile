import XCTest
@testable import MagicMobile

/// parity/recommend-cases.json: the same picks, order and reasons on every platform (web recommend.test.ts, Android DeckRecommenderTest).
final class DeckRecommenderTests: XCTestCase {
    private struct Case: Decodable { let commanders, deck, plan, top, picks, lands, reasons: [String]; let score: Double; let upgrades: [Swap]; let fill, fillHigh: [Copies] }
    /// ["card", copies]
    private struct Copies: Decodable, Equatable {
        let name: String, quantity: Int
        init(_ add: (name: String, quantity: Int)) { (name, quantity) = add }
        init(from decoder: Decoder) throws {
            var row = try decoder.unkeyedContainer()
            name = try row.decode(String.self); quantity = try row.decode(Int.self)
        }
    }
    /// ["old card", ["better", …]]
    private struct Swap: Decodable, Equatable {
        let old: String, better: [String]
        init(old: String, better: [String]) { (self.old, self.better) = (old, better) }
        init(from decoder: Decoder) throws {
            var row = try decoder.unkeyedContainer()
            old = try row.decode(String.self); better = try row.decode([String].self)
        }
    }
    private static let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private static let recommender: DeckRecommender? = {
        let resources = ios.appendingPathComponent("MagicMobile/Resources")
        func data(_ name: String) throws -> Data { try Data(contentsOf: resources.appendingPathComponent(name)) }
        return try? DeckRecommender(data: data("deck-recommendations.json"), catalogue: .bundled(), combos: ComboIndex(data: data("deck-combos.json")))
    }()

    func testMatchesTheReferenceOnEveryCase() throws {
        let recommender = try XCTUnwrap(Self.recommender)
        let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: Self.ios.deletingLastPathComponent()
            .appendingPathComponent("android/core/src/test/resources/parity/recommend-cases.json")))
        let rules = try JSONDecoder().decode(BracketRules.self, from: Data(contentsOf: Self.ios.appendingPathComponent("MagicMobile/Resources/commander-brackets.json")))
        for item in cases {
            var input = DeckRecommender.Input(commanders: item.commanders, deck: item.deck, plan: item.plan)
            let all = recommender.recommend(input), name = item.commanders.joined()
            XCTAssertEqual(all.prefix(40).map(\.card.name), item.top, name)
            XCTAssertEqual(all[0].score, item.score, accuracy: 0.001, name)
            XCTAssertEqual(all.filter { $0.card.types?.contains("LAND") == true }.prefix(12).map(\.card.name), item.lands, name)
            XCTAssertEqual(all.prefix(40).map { recommender.reason($0.card, input) }, item.reasons, name)
            XCTAssertEqual(recommender.fill(input, rules: rules, bracket: .battlecruiser).map(Copies.init), item.fill, name)
            XCTAssertEqual(recommender.fill(input, rules: rules, bracket: .highPower).map(Copies.init), item.fillHigh, name)
            if !item.upgrades.isEmpty {
                XCTAssertEqual(recommender.upgrades(input).prefix(12).map { Swap(old: $0.card.name, better: $0.better.map(\.name)) }, item.upgrades, name)
            }
            input.popular = 0.3
            XCTAssertEqual(recommender.recommend(input).prefix(24).map(\.card.name), item.picks, name)
        }
    }

    /// TestFlight 86 stopped here every time the Ideas page opened.
    func testEveryPlanHasItsOwnThreeCards() throws {
        let recommender = try XCTUnwrap(Self.recommender)
        for commander in ["Krenko, Mob Boss", "Jadzia Dax, Living Legacy", "Atraxa, Praetors' Voice"] {
            var input = DeckRecommender.Input(commanders: [commander]); input.popular = 0.3
            let covers = recommender.covers(input), names = covers.flatMap(\.cover)
            XCTAssertFalse(covers.isEmpty, commander)
            XCTAssertTrue(covers.allSatisfy { $0.cover.count == 3 }, commander)
            XCTAssertEqual(Set(names).count, names.count, commander)
        }
    }

    /// Raising a Bracket 2 deck to 3 (Caleb, 2026-12-30): each step swaps in a Game Changer, the deck lands on 3 and never
    /// past it, and the cards everyone plays stay in.
    func testStepsADeckUpToItsNewBracket() throws {
        let recommender = try XCTUnwrap(Self.recommender)
        let rules = try JSONDecoder().decode(BracketRules.self, from: Data(contentsOf: Self.ios.appendingPathComponent("MagicMobile/Resources/commander-brackets.json")))
        for commander in ["Jadzia Dax, Living Legacy", "Atraxa, Praetors' Voice"] {
            var deck = recommender.fill(.init(commanders: [commander]), rules: rules, bracket: .battlecruiser).flatMap { Array(repeating: $0.name, count: $0.quantity) }
            func input(_ bracket: CommanderBracket) -> DeckRecommender.Input {
                .init(commanders: [commander], deck: deck, excluded: rules.blocked(at: bracket, given: rules.evaluate(cardNames: deck + [commander]), deck: deck + [commander]))
            }
            XCTAssertEqual(rules.evaluate(cardNames: deck + [commander]).minimum, .battlecruiser)
            XCTAssertTrue(recommender.stepUp(input(.battlecruiser), rules: rules, bracket: .battlecruiser).isEmpty, "Bracket 2 has no room for one")
            let first = recommender.stepUp(input(.clash), rules: rules, bracket: .clash)
            XCTAssertEqual(first.count, 3, commander)
            XCTAssertEqual(Set(first.map(\.card.name)).count, 3, "three different cards go")
            for step in first {
                let index = try XCTUnwrap(deck.firstIndex(of: step.card.name))
                XCTAssertFalse(["Craterhoof Behemoth", "Sol Ring", "Hardened Scales", "Swords to Plowshares"].contains(step.card.name), step.card.name)
                deck[index] = step.better[0].name
            }
            let report = rules.evaluate(cardNames: deck + [commander])
            XCTAssertEqual(report.minimum, .clash, commander)
            XCTAssertEqual(report.gameChangers.count, 3, commander)
            XCTAssertTrue(recommender.stepUp(input(.clash), rules: rules, bracket: .clash).isEmpty, "full")
        }
    }

    /// Caleb's Ingris deck, TestFlight 95: Ideas took out the cards that make the commander work, for tutors. A swap is now like
    /// for like, and in a deck that is at its bracket a Game Changer only takes the place of a card with the same job.
    func testKeepsTheCardsTheCommanderLives() throws {
        let recommender = try XCTUnwrap(Self.recommender), commander = "Ingris Stingerquill"
        let rules = try JSONDecoder().decode(BracketRules.self, from: Data(contentsOf: Self.ios.appendingPathComponent("MagicMobile/Resources/commander-brackets.json")))
        let heart = ["Master of Barbs", "Tomik, Izzet Sparkmage", "Within Range", "The Soul Stone"]
        let own = heart + ["Samut, Hazoret's Champion", "Siege-Gang Lieutenant", "The Fire Crystal", "Professional Face-Breaker", "Reanimate", "Dark Ritual", "Phyrexian Arena",
                           "Talisman of Indulgence", "Foreboding Ruins", "Sulfurous Springs"]
        let deck = own + recommender.fill(.init(commanders: [commander], deck: own), rules: rules, bracket: .clash).flatMap { Array(repeating: $0.name, count: $0.quantity) }
        let held = deck + [commander], input = DeckRecommender.Input(commanders: [commander], deck: deck, excluded: rules.blocked(at: .clash, given: rules.evaluate(cardNames: held), deck: held))
        let better = recommender.upgrades(input), steps = recommender.stepUp(input, rules: rules, bracket: .clash, climbing: false)
        XCTAssertTrue(Set((better + steps).map(\.card.name)).isDisjoint(with: heart), "\((better + steps).map { "\($0.card.name) -> \($0.better[0].name)" })")
        for swap in better { XCTAssertTrue(swap.better.allSatisfy { Set(swap.card.roles).isSubset(of: $0.roles) }, swap.card.name) }
        for swap in steps where !swap.card.name.hasSuffix("Swamp") && !swap.card.name.hasSuffix("Mountain") {
            XCTAssertFalse(Set(swap.card.roles).isDisjoint(with: swap.better[0].roles), "\(swap.card.name) -> \(swap.better[0].name)")
        }
        let high = DeckRecommender.Input(commanders: [commander], deck: deck)
        XCTAssertTrue(Set(recommender.stepUp(high, rules: rules, bracket: .unlimited).map(\.card.name)).isDisjoint(with: heart), "not even on the way up: \(recommender.stepUp(high, rules: rules, bracket: .unlimited).map { "\($0.card.name) -> \($0.better[0].name)" })")
    }

    /// Aiming lower swaps out what the bracket forbids, each for a card with the same job that it allows.
    func testStepsADeckDownToALowerBracket() throws {
        let recommender = try XCTUnwrap(Self.recommender), commander = "Jadzia Dax, Living Legacy"
        let rules = try JSONDecoder().decode(BracketRules.self, from: Data(contentsOf: Self.ios.appendingPathComponent("MagicMobile/Resources/commander-brackets.json")))
        var deck = ["Gaea's Cradle", "Survival of the Fittest", "Worldly Tutor", "Mana Vault", "Hardened Scales", "Cultivate", "Forest"]
        let held = deck + [commander], before = rules.evaluate(cardNames: held)
        XCTAssertGreaterThan(before.minimum, .battlecruiser)
        let input = DeckRecommender.Input(commanders: [commander], deck: deck, excluded: rules.blocked(at: .battlecruiser, given: before, deck: held))
        let steps = recommender.stepDown(input, rules: rules, bracket: .battlecruiser)
        XCTAssertFalse(steps.isEmpty)
        XCTAssertEqual(Set(steps.map { $0.better[0].name }).count, steps.count, "each swap brings a different card")
        for step in steps { deck[try XCTUnwrap(deck.firstIndex(of: step.card.name))] = step.better[0].name }
        XCTAssertEqual(rules.evaluate(cardNames: deck + [commander]).minimum, .battlecruiser)
        XCTAssertTrue(["Hardened Scales", "Cultivate"].allSatisfy(deck.contains), "what the bracket allows stays")
        XCTAssertTrue(recommender.stepDown(input, rules: rules, bracket: .unlimited).isEmpty, "nothing is over the top bracket")
    }

    func testKeepsToWhatThePlayerAsksFor() throws {
        let recommender = try XCTUnwrap(Self.recommender), krenko = ["Krenko, Mob Boss"], all = recommender.recommend(.init(commanders: krenko)).map(\.card)
        func ask(_ filter: DeckRecommender.Filter) -> ArraySlice<DeckRecommender.Card> { all.filter { recommender.allows($0, filter) }.prefix(30) }
        XCTAssertTrue(ask(.init(costs: [7])).allSatisfy { ($0.manaValue ?? 0) >= 7 })
        XCTAssertTrue(ask(.init(text: "goblin haste")).allSatisfy { $0.oracleText?.localizedCaseInsensitiveContains("haste") == true })
        XCTAssertTrue(ask(.init(wants: ["treasure"])).allSatisfy { $0.oracleText?.contains("Treasure") == true })
        XCTAssertTrue(ask(.init(colours: ["C"])).allSatisfy { $0.colorIdentity?.isEmpty == true })
        XCTAssertFalse(ask(.init(gems: true)).contains { $0.name == "Sol Ring" })
        XCTAssertEqual(ask(.init(fresh: true)).count, 30)
        XCTAssertEqual(recommender.wants(krenko).first, recommender.themes(krenko).first)
        XCTAssertTrue(recommender.themes(krenko).allSatisfy { !$0.label.isEmpty })
    }

    func testLeavesOutWhatItIsTold() throws {
        let recommender = try XCTUnwrap(Self.recommender)
        let picks = recommender.recommend(.init(commanders: ["Krenko, Mob Boss"], excluded: ["Sol Ring"]))
        XCTAssertFalse(picks.contains { $0.card.name == "Sol Ring" })
        XCTAssertTrue(recommender.themes(["Krenko, Mob Boss"]).contains { $0.id == "token" })
    }
}
