import XCTest

/// A walk through every page and board fixture, upright and sideways, with real card art, one picture each. The assertions are
/// few (the page came up, the app is alive); the pictures are for a person to look at. `ios-screens.yml` runs it on GitHub.
@MainActor
final class ScreenTourUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    private func open(preview: String? = nil, page: String? = nil) {
        app = XCUIApplication()
        UITestHarness.configure(app, preview: preview, extraArguments: [
            "-magicmobile.boardAppearance", "tavern", "-magicmobile.boardMode", "arena", "-magicmobile.draft.enabled", "YES",
            "-deckStudio.cards.layout.v1", "Grid", "-magicmobile.deckArtworkNetworkEnabled", "YES",
        ])
        app.launchEnvironment.removeValue(forKey: "MAGICMOBILE_FORCE_CARD_PLACEHOLDERS")
        if preview == nil { app.launchEnvironment["MAGICMOBILE_UI_TEST_SOCIAL"] = "1" }
        if let page { app.launchEnvironment["MAGICMOBILE_UI_TEST_OPEN"] = page }
        app.launch()
    }

    private func settle(_ seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }

    private func closeCeremonies() {
        for closer in ["pass.ceremony.close", "award.ceremony.continue"] {
            let button = app.buttons[closer]
            if button.waitForExistence(timeout: 1.5) { button.tap(); settle(0.8) }
        }
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func tour(pages: [String]) {
        for page in pages {
            XCUIDevice.shared.orientation = .portrait
            open(page: page == "home" ? nil : page)
            settle(4)
            closeCeremonies()
            settle(3)
            XCTAssertEqual(app.state, .runningForeground, page)
            capture("page \(page) upright")
            XCUIDevice.shared.orientation = .landscapeLeft
            settle(2.5)
            XCTAssertEqual(app.state, .runningForeground, page)
            capture("page \(page) sideways")
            app.terminate()
        }
    }

    private func tour(boards: [String]) {
        for board in boards {
            XCUIDevice.shared.orientation = .portrait
            open(preview: board)
            settle(6)
            XCTAssertEqual(app.state, .runningForeground, board)
            capture("board \(board) upright")
            XCUIDevice.shared.orientation = .landscapeLeft
            settle(2.5)
            XCTAssertEqual(app.state, .runningForeground, board)
            capture("board \(board) sideways")
            app.terminate()
        }
    }

    func testMenuPages() { tour(pages: ["home", "play", "play-ranked", "play-custom", "play-friends", "play-host", "play-tables", "room"]) }
    func testDeckAndProfilePages() { tour(pages: ["decks", "deck", "profile", "rankedHall", "leaderboard", "collection"]) }
    func testPanels() { tour(pages: ["settings", "updates", "downloads", "learn", "friends", "messages"]) }
    func testBoards() { tour(boards: ["normal-battlefield", "crowded-battlefield", "attached-permanents", "four-player-focus", "stack-response-prompt", "combat-arrows"]) }
    func testChoices() { tour(boards: ["scry-choice", "library-choice", "mode-choice", "ability-choice", "damage-assignment-prompt", "commander-replacement-prompt", "mana-payment-prompt"]) }
    func testMoments() { tour(boards: ["opening-hand", "victory", "spectating", "phase-announcement", "life-change", "ability-showcase", "missing-card-art"]) }

    /// The whole draft: the lobby, both packs opened, five cards kept, the deck so far.
    func testDraft() {
        XCUIDevice.shared.orientation = .portrait
        open()
        settle(3)
        closeCeremonies()
        let tile = app.buttons["home.tile.draft"]
        XCTAssertTrue(tile.waitForExistence(timeout: 20))
        tile.tap()
        XCTAssertTrue(app.buttons["draft.start"].waitForExistence(timeout: 60))
        settle(1.5)
        capture("draft 1 lobby")
        app.buttons["draft.rules"].tap()
        settle(1)
        capture("draft 2 leave out")
        app.buttons["draft.rules.done"].tap()
        settle(0.5)
        app.buttons["draft.start"].tap()
        let tear = app.descendants(matching: .any)["draft.pack.tear"]
        XCTAssertTrue(tear.waitForExistence(timeout: 90))
        settle(2)
        capture("draft 3 commander pack")
        UITestHarness.tapDrawn(tear)
        for index in 0..<8 { settle(0.35); capture(String(format: "draft 4 opening %02d", index)) }
        settle(4)
        capture("draft 5 commanders")
        UITestHarness.tapDrawn(app.descendants(matching: .any)["draft.card.0"])
        settle(0.6)
        capture("draft 6 commander chosen")
        app.buttons["draft.keep"].tap()
        let booster = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'draft.booster.' AND identifier != 'draft.booster.roll'")).firstMatch
        XCTAssertTrue(booster.waitForExistence(timeout: 60))
        settle(2)
        capture("draft 7 boosters")
        UITestHarness.tapDrawn(booster)
        XCTAssertTrue(tear.waitForExistence(timeout: 60))
        settle(2)
        capture("draft 8 booster")
        UITestHarness.tapDrawn(tear)
        for index in 0..<8 { settle(0.35); capture(String(format: "draft 9 booster opening %02d", index)) }
        settle(5)
        capture("draft 10 cards")
        for index in 0..<5 { UITestHarness.tapDrawn(app.descendants(matching: .any)["draft.card.\(index)"]); settle(0.3) }
        capture("draft 11 five kept")
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(2)
        capture("draft 12 sideways")
        XCUIDevice.shared.orientation = .portrait
        settle(1.5)
        app.buttons["draft.deck"].tap()
        settle(1.5)
        capture("draft 13 deck so far")
        app.buttons["draft.deckDrawer.close"].tap()
        settle(0.6)
        app.buttons["draft.leave"].tap()
        XCTAssertTrue(app.buttons["draft.continue"].waitForExistence(timeout: 10), "A draft you left waits under Continue")
        settle(1.5)
        capture("draft 14 continue")
    }
}
