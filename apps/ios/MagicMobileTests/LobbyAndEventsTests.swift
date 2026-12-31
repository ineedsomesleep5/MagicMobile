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
                 "players": ["Ana", "", "Extra"], "since": 125, "tags": ["casual", "somethingNew", "voice"], "bracketMin": 2, "bracketMax": 3, "commander": "Oloro, Ageless Ascetic"],
                ["code": "abc234", "kind": "game", "seats": 2, "openSeats": 1, "rules": [], "host": "Lower"],
                ["code": "XYZ789", "kind": "draft", "seats": 3, "openSeats": 3, "rules": [], "host": "Every seat open"],
                ["code": "QRS456", "kind": "draft", "seats": 2, "openSeats": 1, "bracket": 9, "rules": [], "host": "Maren", "bracketMin": 4, "bracketMax": 2],
                ["code": "TRU234", "kind": "game", "seats": true, "openSeats": 1, "rules": [], "host": "A boolean"],
            ] as [Any],
        ] as [String: Any]))
        XCTAssertEqual(lobby.online, 7)
        XCTAssertEqual(lobby.tables, [
            PublicTable(listing: TableListing(code: "ABC234", kind: .game, seats: 4, openSeats: 2, bracket: 3, rules: [.stax, .combos],
                                              players: ["Ana"], tags: [.casual, .voice], brackets: TableBrackets(2, 3), commander: "Oloro, Ageless Ascetic"), host: "Jed", since: 125),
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
                       #"{"p_bracket":null,"p_bracket_max":null,"p_bracket_min":null,"p_code":"ABC234","p_commander":null,"p_kind":"draft","p_open_seats":1,"p_players":[],"p_rules":["extraTurns"],"p_seats":3,"p_tags":[]}"#)
        let seated = TableListing(code: "ABC234", kind: .game, seats: 3, openSeats: 1, bracket: nil, rules: [], players: ["Ana"])
        XCTAssertEqual(TableLobby.params(seated)["p_players"] as? [String], ["Ana"])
        XCTAssertNotEqual(seated, TableListing(code: "ABC234", kind: .game, seats: 3, openSeats: 1, bracket: nil, rules: []))
        XCTAssertEqual([20, 250, 7300].map(TableLobby.waitedFor), ["New", "4 min", "2 hr"])
        XCTAssertEqual(PackDraft.HouseRule.extraTurns.chip, "No extra turns")
        XCTAssertEqual(PackDraft.HouseRule.landDestruction.chip, "No mass land destruction")
        XCTAssertEqual(TableListing(code: "ABC234", kind: .game, seats: 2, openSeats: 1, bracket: nil, rules: []),
                       TableListing(code: "ABC234", kind: .game, seats: 2, openSeats: 1, bracket: nil, rules: []))
    }

    func testAHostsBracketsStretchShrinkAndClear() {
        func tap(_ taps: [Int]) -> TableBrackets? { taps.reduce(nil) { TableBrackets.tapped($1, in: $0) } }
        XCTAssertEqual(tap([3]), TableBrackets(3, 3))
        XCTAssertEqual(tap([3])?.title, "Bracket 3 only")
        XCTAssertEqual(tap([3, 2]), TableBrackets(2, 3))
        XCTAssertEqual(tap([2, 3])?.title, "Brackets 2–3")
        XCTAssertNil(tap([3, 3]), "The last bracket tapped again takes any deck")
        XCTAssertEqual(tap([2, 4, 2]), TableBrackets(3, 4))
        XCTAssertEqual(tap([2, 4, 4]), TableBrackets(2, 3))
        XCTAssertEqual(tap([1, 5, 3]), TableBrackets(3, 3))
        XCTAssertNil(TableBrackets(0, 3)); XCTAssertNil(TableBrackets(4, 3)); XCTAssertNil(TableBrackets(5, 6))
    }

    func testATableTakesOnlyTheDecksItsHostAskedFor() {
        let three = TableDeck(bracket: 3, isPrecon: false), four = TableDeck(bracket: 4, isPrecon: false)
        let precon = TableDeck(bracket: 2, isPrecon: true)
        func table(_ tags: [TableTag] = [], _ brackets: TableBrackets? = nil) -> TableListing {
            TableListing(code: "ABC234", kind: .game, seats: 4, openSeats: 2, bracket: 3, rules: [], tags: tags, brackets: brackets)
        }
        XCTAssertNil(table().refusal(four), "A table with no terms takes any deck")
        XCTAssertNil(table([.casual], TableBrackets(3, 3)).refusal(three))
        XCTAssertEqual(table([.casual], TableBrackets(3, 3)).refusal(four), "Bracket 3 only")
        XCTAssertEqual(table([], TableBrackets(1, 5)).refusal(TableDeck(bracket: nil, isPrecon: false)), "Brackets 1–5", "An unread deck doesn't fit")
        XCTAssertEqual(table([.precons]).refusal(three), "Precons only")
        XCTAssertNil(table([.precons]).refusal(precon))

        let casual = PublicTable(listing: table([.casual], TableBrackets(3, 3)), host: "Jed")
        XCTAssertTrue(TableFilter().shows(casual, deck: four))
        XCTAssertFalse(TableFilter(fitsDeck: true).shows(casual, deck: four))
        XCTAssertTrue(TableFilter(tag: .casual, fitsDeck: true).shows(casual, deck: three))
        XCTAssertFalse(TableFilter(tag: .voice).shows(casual, deck: three))
        XCTAssertFalse(TableFilter(kind: .draft).shows(casual, deck: three))
    }

    func testATableHasOneMood() {
        XCTAssertEqual(TableTag.toggled(.casual, in: []), [.casual])
        XCTAssertEqual(TableTag.toggled(.cedh, in: [.casual, .voice]), [.cedh, .voice])
        XCTAssertEqual(TableTag.toggled(.voice, in: [.casual, .voice]), [.casual])
        XCTAssertEqual(TableTag.toggled(.newPlayers, in: [.voice, .casual]), [.casual, .newPlayers, .voice], "Always in the same order")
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

    func testCountdownRedrawsOnlyWhenItsWordsChange() throws {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000.3)
        let end = now.addingTimeInterval(2 * 3_600 + 30.5)
        var ticks = [now]
        while let next = HomeEvent.nextCountdownChange(after: ticks[ticks.count - 1], at: end) {
            XCTAssertGreaterThan(next, ticks[ticks.count - 1])
            ticks.append(next)
        }
        // A minute at a time for the first hour (61 changes, the first after 30.5 s), then each second down to "0s".
        XCTAssertEqual(ticks.count, 1 + 61 + 3_599)
        XCTAssertEqual(try XCTUnwrap(ticks.last).timeIntervalSince(end), -0.999, accuracy: 1e-6)
        XCTAssertNil(HomeEvent.nextCountdownChange(after: end, at: end))
        // No change in the words is missed between two redraws.
        var tick = 0
        for step in 0..<Int(end.timeIntervalSince(now) * 4) {
            let date = now.addingTimeInterval(Double(step) / 4)
            while tick + 1 < ticks.count, ticks[tick + 1] <= date { tick += 1 }
            XCTAssertEqual(HomeEvent.countdownText(end.timeIntervalSince(date)), HomeEvent.countdownText(end.timeIntervalSince(ticks[tick])),
                           "at \(step / 4) s")
        }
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
