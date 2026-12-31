import XCTest
@testable import MagicMobile

/// Drafted decks live on: the shelf, the boosters games earn and the drafters who grow with you (DraftShelf).
final class DraftShelfTests: XCTestCase {
    private typealias Draft = PackDraft
    private var defaults: UserDefaults!
    private static let catalogue = try! NativeDeckMetadataCatalogue.bundled()
    private static let base = CommanderDraft.pool(catalogue, curated: AIDeckPool.all.map(\.deckList))
    private static let pool = Draft.pool(base, catalogue: catalogue, rules: [])

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "DraftShelfTests")
        defaults.removePersistentDomain(forName: "DraftShelfTests")
    }

    private func drafted(_ seed: Int) throws -> Draft.Saved {
        let state = try Draft.aiDraft(Self.pool, catalogue: Self.catalogue, seed: seed, seat: 0)
        return Draft.Saved(seed: seed, players: 3, rules: [], timer: false, steps: state.steps)
    }

    func testAWinKeepsFiveFromTheNextBoosterAndALossThree() throws {
        let saved = try drafted(77)
        XCTAssertTrue(saved.isBuilt)
        XCTAssertEqual(saved.unopened, 0)
        XCTAssertNil(saved.record)
        Draft.shelve(saved, defaults)
        XCTAssertEqual(Draft.finishGame(deckID: saved.id, won: true, defaults), .init(draftID: saved.id, keep: 5, waiting: 1))
        XCTAssertEqual(Draft.finishGame(deckID: saved.id, won: false, defaults), .init(draftID: saved.id, keep: 3, waiting: 2))
        let kept = try XCTUnwrap(Draft.loadShelf(defaults).first)
        XCTAssertEqual(kept.record, "1 win, 1 loss")

        // Both boosters open in order, from the same seed, after the thirteen packs.
        var state = try XCTUnwrap(Draft.replay(Self.pool, catalogue: Self.catalogue, seed: kept.seed, seat: kept.seat, steps: kept.steps, earned: kept.boosters))
        XCTAssertTrue(state.isEarned)
        XCTAssertEqual(state.stage, .booster)
        let before = state.picks.count
        for keep in [5, 3] {
            state = try Draft.openBooster(state, .roll, Self.pool, Self.catalogue)
            XCTAssertEqual(state.opened?.cards.count, 12)
            XCTAssertEqual(state.keepCount, keep)
            state = try Draft.keepCards(state, Draft.bestKeep(state, Self.pool), Self.pool, Self.catalogue)
        }
        XCTAssertTrue(state.isOver)
        XCTAssertEqual(state.picks.count, before + 8)
        XCTAssertEqual(Set(state.picks).count, state.picks.count, "A booster never deals a card the deck has")
        var opened = kept
        opened.steps = state.steps
        XCTAssertEqual(opened.unopened, 0)
        XCTAssertEqual(opened.newest.count, 3)
    }

    func testAnUnfinishedDraftOrAnotherDeckEarnsNothing() throws {
        var saved = try drafted(78)
        saved.steps = Array(saved.steps.prefix(5))
        XCTAssertFalse(saved.isBuilt)
        Draft.shelve(saved, defaults)
        XCTAssertNil(Draft.finishGame(deckID: saved.id, won: true, defaults))
        XCTAssertNil(Draft.finishGame(deckID: "precon:first-flight", won: true, defaults))
        XCTAssertEqual(Draft.loadShelf(defaults), [saved])
    }

    func testTheDraftersYouMeetGrowWithYouAndChange() throws {
        var saved = try drafted(79)
        XCTAssertEqual(saved.rivalSeed, saved.seed, "The first game is against your own table")
        saved.wins = 1
        saved.earned = [5]
        XCTAssertNotEqual(saved.rivalSeed, saved.seed)
        let first = Draft.rivals(Self.pool, catalogue: Self.catalogue, seed: saved.seed, players: 3)
        let next = Draft.rivals(Self.pool, catalogue: Self.catalogue, seed: saved.rivalSeed, players: 3, earned: saved.boosters)
        XCTAssertEqual(first.map(\.state.picks.count), [60, 60])
        XCTAssertEqual(next.map(\.state.picks.count), [65, 65])
        XCTAssertTrue(next.allSatisfy(\.state.isOver))
    }

    func testTheOneDraftOfOlderBuildsMovesOntoTheShelfOnce() throws {
        let old = try drafted(80), newer = try drafted(81)
        Draft.shelve(newer, defaults)
        Draft.save(old, defaults)
        XCTAssertTrue(Draft.anyDraftSaved(defaults))
        XCTAssertEqual(Draft.loadShelf(defaults).map(\.seed), [80, 81])
        XCTAssertNil(Draft.loadSaved(defaults))
        XCTAssertEqual(Draft.unshelve(old.id, defaults).map(\.seed), [81])
        XCTAssertEqual(Draft.loadShelf(defaults).map(\.seed), [81], "A deck you let go stays gone")
        Draft.unshelve(newer.id, defaults)
        XCTAssertFalse(Draft.anyDraftSaved(defaults))
    }

    func testOneBrokenDraftDoesNotTakeTheShelfWithIt() throws {
        let saved = try drafted(82)
        let good = try JSONSerialization.jsonObject(with: JSONEncoder().encode(saved))
        defaults.set(try JSONSerialization.data(withJSONObject: [["seed": "?"], good]), forKey: Draft.shelfKey)
        XCTAssertEqual(Draft.loadShelf(defaults), [saved])
    }
}
