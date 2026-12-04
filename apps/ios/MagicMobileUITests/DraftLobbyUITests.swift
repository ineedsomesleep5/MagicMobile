import XCTest

/// The Tables tab's lobby (web eed9e3ff) on the fixture account's sample tables, and a solo Commander Draft's first packs
/// opening (web 2daf981f): the commander pack, then a chosen booster. Screens are captured for review; no game is played.
@MainActor
final class DraftLobbyUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws { continueAfterFailure = false; XCUIDevice.shared.orientation = .portrait }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(_ environment: [String: String] = [:]) {
        app = XCUIApplication()
        UITestHarness.configure(app, extraArguments: ["-magicmobile.boardAppearance", "tavern", "-magicmobile.draft.enabled", "YES"])
        environment.forEach { app.launchEnvironment[$0.key] = $0.value }
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Screenshots as fast as the simulator gives them, for a moving moment.
    private func burst(_ name: String, seconds: TimeInterval) {
        let start = Date()
        var index = 0
        while Date().timeIntervalSince(start) < seconds {
            capture(String(format: "%@ %02d (%.2fs)", name, index, Date().timeIntervalSince(start)))
            index += 1
        }
    }

    /// The sample tables as cards (host, seats, rules, Join), Change swapping in the decks, the host options, and the
    /// All / Games / Drafts filter where there is room for it.
    func testTablesTabListsTablesAndHostsOne() {
        launch(["MAGICMOBILE_UI_TEST_SOCIAL": "1", "MAGICMOBILE_UI_TEST_OPEN": "play-tables"])
        XCTAssertTrue(element("tables.lobby").waitForExistence(timeout: 30))
        XCTAssertTrue(element("tables.ABC234").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["tables.join.ABC234"].exists)
        XCTAssertTrue(element("tables.DEF567").exists, "Draft rooms show while Draft is available")
        XCTAssertTrue(element("tables.online").exists)
        XCTAssertTrue(app.buttons["tables.host"].exists)
        Thread.sleep(forTimeInterval: 1)
        capture("Tables, portrait")

        app.buttons["tables.deck.change"].tap()
        XCTAssertTrue(element("play.decks").waitForExistence(timeout: 5), "Change shows the decks")
        capture("Tables, Your Deck")
        app.buttons["tables.deck.change"].tap()
        XCTAssertTrue(element("tables.lobby").waitForExistence(timeout: 5), "Done goes back to the tables")

        app.buttons["tables.host.seats.3"].tap()
        XCTAssertTrue(app.buttons["tables.host.seats.3"].isSelected)
        app.buttons["tables.host.code"].tap()
        XCTAssertTrue(app.buttons["tables.host.code"].isSelected)

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["tables.filter.draft"].waitForExistence(timeout: 10), "The filter shows in landscape")
        Thread.sleep(forTimeInterval: 1)
        capture("Tables, landscape")
        app.buttons["tables.filter.draft"].tap()
        XCTAssertTrue(element("tables.DEF567").waitForExistence(timeout: 5))
        XCTAssertFalse(element("tables.ABC234").exists, "Drafts shows draft rooms only")
        capture("Tables, drafts only")
    }

    /// A solo draft: the commander pack tears and its cards deal out, then a booster is chosen and torn the same way.
    func testCommanderPackAndABoosterOpen() {
        launch()
        XCTAssertTrue(app.buttons["menu.play"].waitForExistence(timeout: 30))
        UITestHarness.settleFirstTouch(app)
        app.buttons["menu.play"].tap()
        XCTAssertTrue(app.buttons["play.draft"].waitForExistence(timeout: 10))
        app.buttons["play.draft"].tap()
        XCTAssertTrue(app.buttons["draft.open"].waitForExistence(timeout: 10))
        app.buttons["draft.open"].tap()
        XCTAssertTrue(app.buttons["draft.start"].waitForExistence(timeout: 60))
        app.buttons["draft.start"].tap()

        let tear = element("draft.pack.tear")
        XCTAssertTrue(tear.waitForExistence(timeout: 60), "The commander pack")
        Thread.sleep(forTimeInterval: 1.5)
        capture("Commander pack, sealed")
        tear.tap()
        burst("Commander pack", seconds: 3.5)
        XCTAssertTrue(element("draft.card.0").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        capture("Commander pack, dealt")

        // Keep commanders until Keep is enabled.
        let keep = app.buttons["draft.keep"]
        for index in 0..<6 where !(keep.exists && keep.isEnabled) {
            element("draft.card.\(index)").tap()
            Thread.sleep(forTimeInterval: 0.4)
        }
        XCTAssertTrue(keep.isEnabled)
        keep.tap()

        let booster = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'draft.booster.' AND identifier != 'draft.booster.roll'")).firstMatch
        XCTAssertTrue(booster.waitForExistence(timeout: 30), "The boosters to choose from")
        Thread.sleep(forTimeInterval: 1.5)
        capture("Boosters")
        booster.tap()
        XCTAssertTrue(tear.waitForExistence(timeout: 20), "The chosen booster, sealed")
        Thread.sleep(forTimeInterval: 1.5)
        capture("Booster, sealed")
        tear.tap()
        burst("Booster", seconds: 3.5)
        XCTAssertTrue(element("draft.card.0").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        capture("Booster, dealt")
    }
}
