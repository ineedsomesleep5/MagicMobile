import XCTest
@testable import MagicMobile

final class RecentTablesTests: XCTestCase {
    private func game(_ day: Int, _ deck: String, _ foe: String, mode: PlayMode = .quick, ai: Bool = true, outcome: RankOutcome = .win, players: Int = 1) -> MatchRecord {
        MatchRecord(date: Date(timeIntervalSince1970: Double(day) * 86_400), mode: mode,
                    opponents: (0..<players).map { _ in .init(name: foe, commander: "\(foe) Leader", isAI: ai) }, opponentBracket: 2, aiSkill: 4, deckID: deck, deckName: deck.uppercased(),
                    commander: "Krenko, Mob Boss", colors: ["R"], deckBracket: 3, outcome: outcome, turns: 9, rankChange: nil, season: nil)
    }

    func testEachPairingOnceLatestFirstAndOnlyWhatCanBePlayedAgain() {
        let games = [game(1, "a", "Mirelle"), game(5, "a", "Mirelle", outcome: .loss), game(4, "a", "Chiss"), game(6, "gone", "Mirelle"), game(7, "a", "Nobody"),
                     game(8, "a", "Chiss", mode: .ranked), game(9, "a", "Sam", ai: false), game(3, "b", "Mirelle", outcome: .draw), game(10, "b", "Chiss", players: 3)]
        let list = RecentTable.list(games, decks: ["a", "b"]) { ["Mirelle": "ai-m", "Chiss": "ai-c", "Sam": "ai-s"][$0.name] }
        XCTAssertEqual(list.map { "\($0.deckID) \($0.opponentDeckID)" }, ["a ai-m", "a ai-c", "b ai-m"])
        XCTAssertEqual(list.map(\.won), [false, true, nil])
        XCTAssertEqual(list.first?.skill, 4)
        XCTAssertEqual(RecentTable.list(games, decks: ["a", "b"], limit: 1) { _ in "ai" }.count, 1)
    }
}
