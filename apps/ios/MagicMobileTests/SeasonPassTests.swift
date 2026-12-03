@testable import MagicMobile
import XCTest

/// The season pass's kept rewards, sleeve choice and each deck's own look (web test/seasonPass.test.ts).
final class SeasonPassTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "SeasonPassTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func progress(_ season: String, points: Int) -> SeasonPass.Progress {
        SeasonPass.Progress(season: season, points: points, games: points, weekendGames: 0)
    }

    func testRewardsAreKeptOnceAndSleevesBySeason() {
        XCTAssertTrue(SeasonPass.keep(progress("2026-11", points: 26), in: defaults))
        XCTAssertFalse(SeasonPass.keep(progress("2026-11", points: 26), in: defaults))
        XCTAssertTrue(SeasonPass.has(.gilded, in: defaults))
        XCTAssertFalse(SeasonPass.has(.tables, in: defaults))
        XCTAssertTrue(SeasonPass.keep(progress("2027-02", points: 10), in: defaults))
        XCTAssertEqual(SeasonPass.sleeves(in: defaults), ["2027-02", "2026-11"])
        XCTAssertTrue(SeasonPass.tablesUnlocked(progress("2027-02", points: 50), in: defaults))
    }

    func testChosenSleeveFallsBackToTheNewest() {
        let earned = ["2027-02", "2026-11"]
        XCTAssertEqual(SeasonPass.chosenSleeve(earned, choice: nil), "2027-02")
        XCTAssertEqual(SeasonPass.chosenSleeve(earned, choice: "2026-11"), "2026-11")
        XCTAssertEqual(SeasonPass.chosenSleeve(earned, choice: "2025-08"), "2027-02")
        XCTAssertNil(SeasonPass.chosenSleeve(earned, choice: "off"))
        // The old on/off switch: false reads as "off".
        defaults.set(false, forKey: SeasonPass.sleeveKey)
        XCTAssertEqual(SeasonPass.sleeveChoice(in: defaults), "off")
        SeasonPass.setSleeveChoice("2026-11", in: defaults)
        XCTAssertEqual(SeasonPass.sleeveChoice(in: defaults), "2026-11")
    }

    func testDeckLookOverridesTheCollectionWhileItHolds() {
        let looks = DeckLooks(defaults: defaults)
        let earned = ["2027-02", "2026-11"]
        XCTAssertEqual(looks.sleeve(deckID: "local:a", earned: earned, collectionChoice: nil), "2027-02")
        looks.set("local:a", sleeve: "2026-11", table: "wasteland")
        XCTAssertEqual(looks.get("local:a"), DeckLooks.Look(sleeve: "2026-11", table: "wasteland"))
        XCTAssertEqual(looks.sleeve(deckID: "local:a", earned: earned, collectionChoice: nil), "2026-11")
        looks.set("local:a", sleeve: "off")
        XCTAssertNil(looks.sleeve(deckID: "local:a", earned: earned, collectionChoice: "2027-02"))
        // A season no longer held falls back to the Collection's choice.
        looks.set("local:a", sleeve: "2020-05")
        XCTAssertEqual(looks.sleeve(deckID: "local:a", earned: earned, collectionChoice: "2026-11"), "2026-11")
        looks.set("local:a", sleeve: .some(nil), table: .some(nil))
        XCTAssertEqual(looks.get("local:a"), DeckLooks.Look(sleeve: nil, table: nil))
        XCTAssertNil(defaults.dictionary(forKey: DeckLooks.key)?["local:a"])
    }

    func testNextRewardAndSleeveNames() {
        XCTAssertEqual(SeasonPass.nextReward(3)?.reward, .sleeve)
        XCTAssertEqual(SeasonPass.nextReward(3)?.left, 7)
        XCTAssertEqual(SeasonPass.nextReward(25)?.reward, .tables)
        XCTAssertNil(SeasonPass.nextReward(50))
        XCTAssertEqual(SeasonPass.sleeveName("2026-11"), "Hearthfire 2026–27")
        XCTAssertEqual(SeasonPass.sleeveName("2027-02"), "Verdant 2027")
        XCTAssertEqual(SeasonPass.palette("2027-05").name, "Emberfall")
        XCTAssertEqual(SeasonPass.palette("2027-08").name, "Starfall")
    }
}
