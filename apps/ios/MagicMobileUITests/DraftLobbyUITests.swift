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

    /// The fixture account's games have reached season pass rewards and awards, so their ceremonies show once on launch,
    /// over everything: close each as it comes.
    private func closeCeremonies() {
        let closers = [app.buttons["pass.ceremony.close"], app.buttons["award.ceremony.continue"]]
        var quiet = Date().addingTimeInterval(4)
        while Date() < quiet {
            if let close = closers.first(where: { $0.exists }) {
                UITestHarness.tapDrawn(close)
                quiet = Date().addingTimeInterval(3)
            }
            Thread.sleep(forTimeInterval: 0.3)
        }
    }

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
        closeCeremonies()
        XCTAssertTrue(element("tables.ABC234").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["tables.join.ABC234"].exists)
        // Tables stand on their art, two or so to an upright phone; the draft room is the second.
        if !element("tables.DEF567").exists { element("tables.list").swipeUp() }
        XCTAssertTrue(element("tables.DEF567").waitForExistence(timeout: 5), "Draft rooms show while Draft is available")
        XCTAssertTrue(element("tables.online").exists)
        XCTAssertTrue(app.buttons["tables.host.open"].exists)
        Thread.sleep(forTimeInterval: 1)
        capture("Tables, portrait")

        UITestHarness.tapDrawn(app.buttons["tables.deck.change"])
        XCTAssertTrue(element("play.decks").waitForExistence(timeout: 5), "Change shows the decks")
        capture("Tables, Your Deck")
        UITestHarness.tapDrawn(app.buttons["play.decks.close"])
        XCTAssertTrue(element("tables.lobby").waitForExistence(timeout: 5), "Closing goes back to the tables")

        UITestHarness.tapDrawn(app.buttons["tables.host.open"])
        XCTAssertTrue(app.buttons["tables.host"].waitForExistence(timeout: 5), "Hosting has its own page")
        UITestHarness.tapDrawn(app.buttons["tables.host.seats.3"])
        XCTAssertTrue(app.buttons["tables.host.seats.3"].isSelected)
        UITestHarness.tapDrawn(app.buttons["tables.host.code"])
        XCTAssertTrue(app.buttons["tables.host.code"].isSelected)
        capture("Host a table")
        UITestHarness.tapDrawn(app.buttons["lobby.back"])

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["tables.filter.draft"].waitForExistence(timeout: 10), "The filter shows in landscape")
        Thread.sleep(forTimeInterval: 1)
        capture("Tables, landscape")
        UITestHarness.tapDrawn(app.buttons["tables.filter.draft"])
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

        // A pack is offered once its scene is drawn (painting the foil takes a while in a Debug build).
        let tear = element("draft.pack.tear")
        XCTAssertTrue(tear.waitForExistence(timeout: 60), "The commander pack")
        Thread.sleep(forTimeInterval: 1.5)
        capture("Commander pack, sealed")
        UITestHarness.tapDrawn(tear)
        burst("Commander pack", seconds: 3.5)
        XCTAssertTrue(element("draft.card.0").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        capture("Commander pack, dealt")

        // Keep commanders until Keep is enabled.
        let keep = app.buttons["draft.keep"]
        for index in 0..<6 where !(keep.exists && keep.isEnabled) {
            UITestHarness.tapDrawn(element("draft.card.\(index)"))
            Thread.sleep(forTimeInterval: 0.4)
        }
        XCTAssertTrue(keep.isEnabled)
        keep.tap()

        let booster = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'draft.booster.' AND identifier != 'draft.booster.roll'")).firstMatch
        XCTAssertTrue(booster.waitForExistence(timeout: 60), "The boosters to choose from")
        Thread.sleep(forTimeInterval: 1.5)
        capture("Boosters")
        UITestHarness.tapDrawn(booster)
        XCTAssertTrue(tear.waitForExistence(timeout: 60), "The chosen booster, sealed")
        Thread.sleep(forTimeInterval: 1.5)
        capture("Booster, sealed")
        UITestHarness.tapDrawn(tear)
        burst("Booster", seconds: 3.5)
        XCTAssertTrue(element("draft.card.0").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        capture("Booster, dealt")
    }
}
