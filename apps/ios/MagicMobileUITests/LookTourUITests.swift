import XCTest

/// The board and the menus of every built look (docs/THEMES.md) with real card art, one picture each, for a person to look at.
/// Pushing to ci/screens/looks runs only this on GitHub.
@MainActor
final class LookTourUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        executionTimeAllowance = 720
    }

    func testModernBoards() { tour("modern") }
    func testModernPages() { pages("modern") }
    func testInkBoards() { tour("ink") }
    func testInkPages() { pages("ink") }
    func testArcanaBoards() { tour("arcana") }
    func testArcanaPages() { pages("arcana") }
    func testTavernBoards() { tour("tavern") }
    func testTavernPages() { pages("tavern") }
    func testObservatoryBoards() { tour("observatory") }
    func testObservatoryPages() { pages("observatory") }
    func testGateBoards() { tour("gate") }
    func testGatePages() { pages("gate") }

    private func tour(_ look: String) {
        for board in ["normal-battlefield", "crowded-battlefield", "attached-permanents", "combat-arrows", "stack-response-prompt",
                      "mana-payment-prompt", "opening-hand", "library-choice", "victory"] {
            open(board, look: look)
            capture("\(look) \(board)")
            app.terminate()
        }
        for hand in ["pop", "spread"] {
            open("normal-battlefield", look: look, hand: hand)
            capture("\(look) hand \(hand)")
            app.terminate()
        }
    }

    private func pages(_ look: String) {
        for page in ["home", "decks", "deck", "play", "play-tables", "rankedHall", "profile", "settings:look", "settings:gameplay", "draft"] {
            app = XCUIApplication()
            UITestHarness.configure(app, preview: nil, extraArguments: [
                "-magicmobile.boardMode", "arena", "-magicmobile.look", look, "-magicmobile.draft.enabled", "YES", "-magicmobile.deckArtworkNetworkEnabled", "YES",
            ])
            app.launchEnvironment.removeValue(forKey: "MAGICMOBILE_FORCE_CARD_PLACEHOLDERS")
            app.launchEnvironment["MAGICMOBILE_UI_TEST_SOCIAL"] = "1"
            if page != "home" { app.launchEnvironment["MAGICMOBILE_UI_TEST_OPEN"] = page }
            app.launch()
            Thread.sleep(forTimeInterval: 5)
            for closer in ["pass.ceremony.close", "award.ceremony.continue"] where app.buttons[closer].exists {
                app.buttons[closer].tap(); Thread.sleep(forTimeInterval: 1)
            }
            Thread.sleep(forTimeInterval: 2)
            XCTAssertEqual(app.state, .runningForeground, page)
            capture("\(look) page \(page.replacingOccurrences(of: ":", with: "-"))")
            app.terminate()
        }
    }

    private func open(_ board: String, look: String, hand: String? = nil) {
        app = XCUIApplication()
        UITestHarness.configure(app, preview: board, extraArguments: [
            "-magicmobile.boardMode", "arena", "-magicmobile.look", look, "-magicmobile.deckArtworkNetworkEnabled", "YES",
        ])
        app.launchEnvironment.removeValue(forKey: "MAGICMOBILE_FORCE_CARD_PLACEHOLDERS")
        if let hand { app.launchEnvironment["MAGICMOBILE_ARENA_HAND"] = hand }
        app.launch()
        Thread.sleep(forTimeInterval: 6)
        XCTAssertEqual(app.state, .runningForeground, board)
        XCTAssertTrue(app.buttons["board.arena.menu"].exists || ["opening-hand", "library-choice", "victory"].contains(board), "the board came up: \(board)")
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
