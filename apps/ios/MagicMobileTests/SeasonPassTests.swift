@testable import MagicMobile
import XCTest

/// The season pass: XP from this season's games, the seven rewards and the tables they give, what is kept, the result's
/// gain, the sleeve choice and each deck's own look (web test/seasonPass.test.ts).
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

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        return calendar
    }
    /// Wednesday 2 December 2026 and Saturday 5 December 2026, noon local time; both in the Nov 2026 – Jan 2027 season.
    private var wednesday: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 12))! }
    private var saturday: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12))! }

    private func game(_ id: Int, _ date: Date, _ outcome: RankOutcome = .loss) -> MatchRecord {
        MatchRecord(id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", id))!, date: date, mode: .quick, opponents: [],
                    opponentBracket: nil, aiSkill: nil, deckID: "d", deckName: "D", commander: nil, colors: [], deckBracket: 2,
                    outcome: outcome, turns: 8, season: RankLadder.season(for: date))
    }

    private func wins(_ count: Int) -> [MatchRecord] { (0..<count).map { game(100 + $0, wednesday, .win) } }

    func testCountsThisSeasonsGamesOnceEachTwoXPAWinTwiceOnAWeekend() {
        let matches = [game(1, wednesday), game(1, wednesday), game(2, saturday), game(3, wednesday, .win),
                       game(4, calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 12))!, .win)]
        let progress = SeasonPass.progress(matches, now: saturday, doubleWeekends: true, calendar: calendar)
        XCTAssertEqual(progress.season, RankLadder.season(for: saturday))
        XCTAssertEqual(progress.games, 3)
        XCTAssertEqual(progress.wins, 1)
        XCTAssertEqual(progress.weekendGames, 1)
        XCTAssertEqual(progress.points, 5)
        XCTAssertEqual(SeasonPass.progress(matches, now: saturday, doubleWeekends: false, calendar: calendar).points, 4)
        XCTAssertEqual(SeasonPass.gameXP(outcome: .win, date: saturday, doubleWeekends: true, calendar: calendar), 4)
        XCTAssertEqual(SeasonPass.gameXP(outcome: .draw, date: wednesday, doubleWeekends: true, calendar: calendar), 1)
    }

    func testReachesSevenRewardsFromTenToAHundredXP() {
        XCTAssertEqual(SeasonPass.rewards.map(\.at), [10, 20, 25, 35, 50, 75, 100])
        XCTAssertEqual(SeasonPass.progress(wins(13), now: wednesday, doubleWeekends: true, calendar: calendar).reached,
                       [.sleeve, .tableVolcano, .gilded])
        XCTAssertEqual(SeasonPass.progress(wins(50), now: wednesday, doubleWeekends: true, calendar: calendar).reached.count, 7)
    }

    func testLetsYouPickTheTablesThePassGaveYou() {
        let all = ["walnut", "radio-night", "utopia", "halloween", "volcano"]
        XCTAssertEqual(SeasonPass.ownedTables(all, progress: nil, in: defaults), [])
        let ten = SeasonPass.progress(wins(10), now: wednesday, doubleWeekends: true, calendar: calendar)
        XCTAssertEqual(SeasonPass.ownedTables(all, progress: ten, in: defaults), ["walnut", "volcano"])
        SeasonPass.keep(SeasonPass.progress(wins(18), now: wednesday, doubleWeekends: true, calendar: calendar), in: defaults)
        XCTAssertEqual(SeasonPass.ownedTables(all, progress: nil, in: defaults), ["walnut", "utopia", "volcano"])
        SeasonPass.keep(SeasonPass.progress(wins(25), now: wednesday, doubleWeekends: true, calendar: calendar), in: defaults)
        XCTAssertEqual(SeasonPass.ownedTables(all, progress: nil, in: defaults), all)
    }

    func testNamesTheXPEachTableUnlocksAt() {
        XCTAssertEqual(["walnut", "volcano", "utopia", "radio-night", "halloween"].map(SeasonPass.tableUnlockAt), [20, 20, 35, 50, 50])
    }

    func testRewardsAreKeptOnceAndSleevesBySeason() {
        XCTAssertTrue(SeasonPass.keep(progress("2026-11", points: 26), in: defaults))
        XCTAssertFalse(SeasonPass.keep(progress("2026-11", points: 26), in: defaults))
        XCTAssertTrue(SeasonPass.has(.gilded, in: defaults))
        XCTAssertFalse(SeasonPass.has(.tables, in: defaults))
        XCTAssertTrue(SeasonPass.keep(progress("2027-02", points: 10), in: defaults))
        XCTAssertEqual(SeasonPass.sleeves(in: defaults), ["2027-02", "2026-11"])
        // Reached this season counts as owned before it is kept.
        XCTAssertFalse(SeasonPass.has(.livingSleeve, in: defaults))
        XCTAssertTrue(SeasonPass.owns(.tables, progress("2027-02", points: 50), in: defaults))
        XCTAssertFalse(SeasonPass.owns(.tables, progress("2027-02", points: 49), in: defaults))
    }

    func testTheResultShowsTheXPAGameEarnedTowardTheNextReward() {
        let first = SeasonPass.gain(before: 8, outcome: .win, date: wednesday, doubleWeekends: true, calendar: calendar)
        XCTAssertEqual(first.gained, 2)
        XCTAssertFalse(first.doubled)
        XCTAssertEqual(first.reached?.reward, .sleeve)
        XCTAssertEqual(first.span?.from, 0)
        XCTAssertEqual(first.span?.to, 10)
        let weekend = SeasonPass.gain(before: 10, outcome: .loss, date: saturday, doubleWeekends: true, calendar: calendar)
        XCTAssertEqual(weekend.gained, 2)
        XCTAssertTrue(weekend.doubled)
        XCTAssertNil(weekend.reached)
        XCTAssertEqual(weekend.span?.from, 10)
        XCTAssertEqual(weekend.span?.to, 20)
        XCTAssertNil(SeasonPass.gain(before: 100, outcome: .win, date: wednesday, doubleWeekends: false, calendar: calendar).span)
    }

    func testTheTrackFillsBetweenPrizes() {
        XCTAssertEqual(SeasonPass.trackFill(0), 0)
        XCTAssertEqual(SeasonPass.trackFill(10), SeasonPass.prizeSpot(0), accuracy: 1e-9)
        XCTAssertEqual(SeasonPass.trackFill(15), (SeasonPass.prizeSpot(0) + SeasonPass.prizeSpot(1)) / 2, accuracy: 1e-9)
        XCTAssertEqual(SeasonPass.trackFill(100), 1)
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
        XCTAssertEqual(SeasonPass.nextReward(3)?.title, "Season Sleeve")
        XCTAssertEqual(SeasonPass.nextReward(3)?.left, 7)
        XCTAssertEqual(SeasonPass.nextReward(10)?.reward, .tableVolcano)
        XCTAssertEqual(SeasonPass.nextReward(10)?.left, 10)
        XCTAssertEqual(SeasonPass.nextReward(99)?.reward, .gildedDeck)
        XCTAssertEqual(SeasonPass.nextReward(99)?.left, 1)
        XCTAssertNil(SeasonPass.nextReward(100))
        XCTAssertEqual(SeasonPass.sleeveName("2026-11"), "Hearthfire 2026–27")
        XCTAssertEqual(SeasonPass.sleeveName("2027-02"), "Verdant 2027")
        XCTAssertEqual(SeasonPass.palette("2027-05").name, "Emberfall")
        XCTAssertEqual(SeasonPass.palette("2027-08").name, "Starfall")
    }

    /// The home page's gauge: from the last reward to the next, full once every reward is yours; and the ranked dial's place in
    /// its tier, which only fills at the next one.
    func testGaugesShowHowFarToTheNextStep() {
        XCTAssertEqual(SeasonPass.share(0), 0)
        XCTAssertEqual(SeasonPass.share(5), 0.5, accuracy: 0.001)
        XCTAssertEqual(SeasonPass.share(10), 0, "A reached reward starts the next stretch")
        XCTAssertEqual(SeasonPass.share(SeasonPass.length + 40), 1)
        XCTAssertEqual(RankPosition(tier: .gold, division: 4, pips: 0).tierShare, 0)
        XCTAssertEqual(RankPosition(tier: .gold, division: 2, pips: 2).tierShare, 0.625, accuracy: 0.001)
        XCTAssertEqual(RankPosition(tier: .mythic, division: 0, pips: 3).tierShare, 1)
        XCTAssertEqual(ShowcaseText.manaValue("{X}{2}{G}{G/W}"), 4)
        XCTAssertEqual(ShowcaseText.manaValue(nil), 0)
    }
}
