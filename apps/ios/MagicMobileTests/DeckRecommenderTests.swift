import XCTest
@testable import MagicMobile

/// parity/recommend-cases.json: the same picks, order and reasons on every platform (web recommend.test.ts, Android DeckRecommenderTest).
final class DeckRecommenderTests: XCTestCase {
    private struct Case: Decodable { let commanders, deck, plan, top, picks, lands, reasons: [String]; let score: Double }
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
        for item in cases {
            var input = DeckRecommender.Input(commanders: item.commanders, deck: item.deck, plan: item.plan)
            let all = recommender.recommend(input), name = item.commanders.joined()
            XCTAssertEqual(all.prefix(40).map(\.card.name), item.top, name)
            XCTAssertEqual(all[0].score, item.score, accuracy: 0.001, name)
            XCTAssertEqual(all.filter { $0.card.types?.contains("LAND") == true }.prefix(12).map(\.card.name), item.lands, name)
            XCTAssertEqual(all.prefix(40).map { recommender.reason($0.card, input) }, item.reasons, name)
            input.popular = 0.3
            XCTAssertEqual(recommender.recommend(input).prefix(24).map(\.card.name), item.picks, name)
        }
    }

    func testLeavesOutWhatItIsTold() throws {
        let recommender = try XCTUnwrap(Self.recommender)
        let picks = recommender.recommend(.init(commanders: ["Krenko, Mob Boss"], excluded: ["Sol Ring"]))
        XCTAssertFalse(picks.contains { $0.card.name == "Sol Ring" })
        XCTAssertTrue(recommender.themes(["Krenko, Mob Boss"]).contains { $0.id == "token" })
    }
}
