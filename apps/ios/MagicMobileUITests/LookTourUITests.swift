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
            use(page, look: look)
            app.terminate()
        }
    }

    /// A page is laid out by its look (LookPages.swift), so its touches are checked in every look too.
    private func use(_ page: String, look: String) {
        switch page {
        case "decks":
            XCTAssertTrue(app.buttons["deckStudio.library.play"].isHittable, "\(look): the open deck's Play is in view without scrolling")
            XCTAssertTrue(app.buttons["deckStudio.edit"].isHittable, "\(look): Edit is in view")
            app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 3)
            capture("\(look) page decks scrolled")
            let decks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'deckStudio.deck.'")).allElementsBoundByIndex
            guard let other = decks.first(where: { $0.isHittable && !$0.isSelected }) else { return XCTFail("\(look): no other deck can be touched") }
            other.tap(); Thread.sleep(forTimeInterval: 2)
            capture("\(look) page decks another open")
        case "play":
            let change = app.buttons["play.changeDeck"]
            guard change.waitForExistence(timeout: 4), change.isHittable else { return XCTFail("\(look): no way to change the deck") }
            change.tap(); Thread.sleep(forTimeInterval: 3)
            capture("\(look) page deck chooser")
            let decks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'play.deck.'")).allElementsBoundByIndex
            guard let other = decks.first(where: { $0.isHittable && !$0.isSelected && $0.identifier != "play.deck.bracket" }) else { return XCTFail("\(look): no deck to take") }
            other.tap(); Thread.sleep(forTimeInterval: 2)
            XCTAssertTrue(change.waitForExistence(timeout: 4), "\(look): a tap takes the deck and closes the chooser")
            let hard = app.buttons["quick.level.hard"]
            XCTAssertTrue(hard.isHittable, "\(look): the levels are in view")
            hard.tap(); Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(hard.isSelected, "\(look): the level is chosen")
            capture("\(look) page play after choosing")
        case "rankedHall", "profile":
            app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 2)
            capture("\(look) page \(page) scrolled")
        default: break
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
