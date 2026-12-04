import XCTest
@testable import MagicMobile

/// The table browser (TableBrowser.swift), the home's event card (HomeEvent.swift) and Reduce Motion (MagicMotion),
/// with the web's cases (apps/web/test/lobbyAndEvents.test.ts).
final class LobbyAndEventsTests: XCTestCase {
    // MARK: Table browser

    func testLobbyReadsRowByRowDroppingRowsThatDoNotRead() throws {
        let lobby = try XCTUnwrap(TableLobby.parse(json: [
            "online": 7,
            "tables": [
                ["code": "ABC234", "kind": "game", "seats": 4, "openSeats": 2, "bracket": 3, "rules": ["stax", "proxies", "combos"], "host": "Jed",
                 "players": ["Ana", "", "Extra"], "since": 125],
                ["code": "abc234", "kind": "game", "seats": 2, "openSeats": 1, "rules": [], "host": "Lower"],
                ["code": "XYZ789", "kind": "draft", "seats": 3, "openSeats": 3, "rules": [], "host": "Every seat open"],
                ["code": "QRS456", "kind": "draft", "seats": 2, "openSeats": 1, "bracket": 9, "rules": [], "host": "Maren"],
                ["code": "TRU234", "kind": "game", "seats": true, "openSeats": 1, "rules": [], "host": "A boolean"],
            ] as [Any],
        ] as [String: Any]))
        XCTAssertEqual(lobby.online, 7)
        XCTAssertEqual(lobby.tables, [
            PublicTable(listing: TableListing(code: "ABC234", kind: .game, seats: 4, openSeats: 2, bracket: 3, rules: [.stax, .combos],
                                              players: ["Ana"]), host: "Jed", since: 125),
            PublicTable(listing: TableListing(code: "QRS456", kind: .draft, seats: 2, openSeats: 1, bracket: nil, rules: []), host: "Maren"),
        ])
        XCTAssertNil(TableLobby.parse(json: ["tables": [] as [Any]]))
        XCTAssertNil(TableLobby.parse(json: nil))
        XCTAssertNil(TableLobby.parse(Data("[1]".utf8)))
    }

    func testListingIsSentAsPublishArgumentsAndRulesReadAsChips() throws {
        let params = TableLobby.params(TableListing(code: "ABC234", kind: .draft, seats: 3, openSeats: 1, bracket: nil, rules: [.extraTurns]))
        XCTAssertEqual(params["p_code"] as? String, "ABC234")
        XCTAssertEqual(params["p_kind"] as? String, "draft")
        XCTAssertEqual(params["p_seats"] as? Int, 3)
        XCTAssertEqual(params["p_open_seats"] as? Int, 1)
        XCTAssertTrue(params["p_bracket"] is NSNull)
        XCTAssertEqual(params["p_rules"] as? [String], ["extraTurns"])
        let body = try JSONSerialization.data(withJSONObject: params, options: [.sortedKeys])
        XCTAssertEqual(String(decoding: body, as: UTF8.self),
                       #"{"p_bracket":null,"p_code":"ABC234","p_kind":"draft","p_open_seats":1,"p_players":[],"p_rules":["extraTurns"],"p_seats":3}"#)
        let seated = TableListing(code: "ABC234", kind: .game, seats: 3, openSeats: 1, bracket: nil, rules: [], players: ["Ana"])
        XCTAssertEqual(TableLobby.params(seated)["p_players"] as? [String], ["Ana"])
        XCTAssertNotEqual(seated, TableListing(code: "ABC234", kind: .game, seats: 3, openSeats: 1, bracket: nil, rules: []))
        XCTAssertEqual([20, 250, 7300].map(TableLobby.waitedFor), ["New", "4 min", "2 hr"])
        XCTAssertEqual(PackDraft.HouseRule.extraTurns.chip, "No extra turns")
        XCTAssertEqual(PackDraft.HouseRule.landDestruction.chip, "No mass land destruction")
        XCTAssertEqual(TableListing(code: "ABC234", kind: .game, seats: 2, openSeats: 1, bracket: nil, rules: []),
                       TableListing(code: "ABC234", kind: .game, seats: 2, openSeats: 1, bracket: nil, rules: []))
    }

    // MARK: Home event card

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        return calendar
    }
    private func local(_ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }
    private func utc(_ text: String) -> Date { AppConfig.date(text)! }

    func testDoubleWeekendIsTheOneRunningNowOrTheNext() {
        let weekend = (starts: local(5), ends: local(7))
        for now in [local(2, 15), local(5, 9), local(6, 22)] {
            let found = HomeEvent.doubleWeekend(now, calendar: calendar)
            XCTAssertEqual(found.starts, weekend.starts)
            XCTAssertEqual(found.ends, weekend.ends)
        }
    }

    func testWeekendCountsDownToItsStartThenItsEndAndNothingWithTheSwitchOff() throws {
        let before = try XCTUnwrap(HomeEvent.current(now: local(2, 15), server: nil, doubleWeekends: true, calendar: calendar))
        XCTAssertEqual(before.id, "weekend")
        XCTAssertEqual(before.title, "Double XP weekend")
        XCTAssertEqual(before.countdownLabel, .startsIn)
        XCTAssertEqual(before.countdownAt, local(5))
        let during = try XCTUnwrap(HomeEvent.current(now: local(5, 9), server: nil, doubleWeekends: true, calendar: calendar))
        XCTAssertEqual(during.kicker, "Double XP")
        XCTAssertEqual(during.countdownLabel, .endsIn)
        XCTAssertEqual(during.countdownAt, local(7))
        XCTAssertEqual(during.play, .quick)
        XCTAssertNil(HomeEvent.current(now: local(2, 15), server: nil, doubleWeekends: false, calendar: calendar))
    }

    func testServerEventShowsUntilItEndsAheadOfTheWeekend() throws {
        let json = #"{"event": {"id": "draft-weekend", "title": "Draft Weekend", "starts": "2026-12-04T18:00:00Z", "ends": "2026-12-07T06:00:00Z", "play": "draft", "extra": 1}}"#
        let event = try XCTUnwrap(AppConfig.parse(Data(json.utf8))?.event)
        XCTAssertEqual(event.id, "draft-weekend")
        XCTAssertEqual(event.title, "Draft Weekend")
        XCTAssertEqual(event.starts, utc("2026-12-04T18:00:00Z"))
        XCTAssertEqual(event.ends, utc("2026-12-07T06:00:00Z"))
        XCTAssertEqual(event.play, .draft)
        XCTAssertNil(event.kicker)

        let upcoming = try XCTUnwrap(HomeEvent.current(now: local(2, 15), server: event, doubleWeekends: true, calendar: calendar))
        XCTAssertEqual(upcoming.id, "event-draft-weekend")
        XCTAssertEqual(upcoming.kicker, "Event")
        XCTAssertEqual(upcoming.play, .draft)
        XCTAssertEqual(upcoming.countdownLabel, .startsIn)
        XCTAssertEqual(upcoming.countdownAt, event.starts)
        let running = try XCTUnwrap(HomeEvent.current(now: utc("2026-12-05T00:00:00Z"), server: event, doubleWeekends: false, calendar: calendar))
        XCTAssertEqual(running.countdownLabel, .endsIn)
        XCTAssertEqual(running.countdownAt, event.ends)
        XCTAssertNil(HomeEvent.current(now: utc("2026-12-08T00:00:00Z"), server: event, doubleWeekends: false, calendar: calendar))
        XCTAssertNil(AppConfig.parse(Data(#"{"event": {"id": "x", "title": "No end"}}"#.utf8))?.event)
        let fractional = try XCTUnwrap(AppConfig.parse(Data(#"{"event": {"id": "x", "title": "Fractional", "ends": "2026-12-07T06:00:00.500Z"}}"#.utf8))?.event?.ends)
        XCTAssertEqual(fractional.timeIntervalSince(utc("2026-12-07T06:00:00Z")), 0.5, accuracy: 0.001)
    }

    func testCountdownUsesItsTwoLargestUnits() {
        XCTAssertEqual(HomeEvent.countdownText(2 * 86_400 + 4 * 3_600 + 59), "2d 4h")
        XCTAssertEqual(HomeEvent.countdownText(5 * 3_600 + 12 * 60), "5h 12m")
        XCTAssertEqual(HomeEvent.countdownText(12 * 60 + 30), "12m 30s")
        XCTAssertEqual(HomeEvent.countdownText(-0.005), "0s")
    }

    // MARK: Reduce Motion

    func testReduceMotionFollowsTheSystemUnlessChosen() {
        XCTAssertTrue(MagicMotion.resolve(.system, system: true))
        XCTAssertFalse(MagicMotion.resolve(.system, system: false))
        XCTAssertTrue(MagicMotion.resolve(.on, system: false))
        XCTAssertFalse(MagicMotion.resolve(.off, system: true))
        let defaults = UserDefaults(suiteName: "LobbyAndEventsTests.motion.\(UUID().uuidString)")!
        let saved = MagicMotion.defaults
        defer { MagicMotion.defaults = saved }
        MagicMotion.defaults = defaults
        XCTAssertEqual(MagicMotion.setting, .system)
        defaults.set("on", forKey: MagicMotion.key)
        XCTAssertEqual(MagicMotion.setting, .on)
        XCTAssertTrue(MagicMotion.reduced)
        defaults.set("sideways", forKey: MagicMotion.key)
        XCTAssertEqual(MagicMotion.setting, .system)
    }
}
