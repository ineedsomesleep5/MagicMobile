import XCTest

/// Every board state and every page in every built look (docs/THEMES.md), with real card art, one picture each, for a person to look
/// at. Pushing to ci/screens/looks runs only this on GitHub. The app walks the steps itself (LookTour.swift), so a look's pictures
/// take one start.
@MainActor
final class LookTourUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        executionTimeAllowance = 1200
    }

    func testModernBoards() { boards("modern") }
    func testModernPages() { pages("modern") }
    func testInkBoards() { boards("ink") }
    func testInkPages() { pages("ink") }
    func testArcanaBoards() { boards("arcana") }
    func testArcanaPages() { pages("arcana") }
    func testTavernBoards() { boards("tavern") }
    func testTavernPages() { pages("tavern") }
    func testEmberBoards() { boards("ember") }
    func testEmberPages() { pages("ember") }
    func testObservatoryBoards() { boards("observatory") }
    func testObservatoryPages() { pages("observatory") }
    func testGateBoards() { boards("gate") }
    func testGatePages() { pages("gate") }

    func testModernSideways() { sideways("modern") }
    func testInkSideways() { sideways("ink") }
    func testArcanaSideways() { sideways("arcana") }
    func testTavernSideways() { sideways("tavern") }
    func testEmberSideways() { sideways("ember") }
    func testObservatorySideways() { sideways("observatory") }
    func testGateSideways() { sideways("gate") }

    func testModernPopups() { popups("modern") }
    func testInkPopups() { popups("ink") }
    func testArcanaPopups() { popups("arcana") }
    func testTavernPopups() { popups("tavern") }
    func testEmberPopups() { popups("ember") }
    func testObservatoryPopups() { popups("observatory") }
    func testGatePopups() { popups("gate") }

    func testTodayTouch() { touches("today", then: "ink") }
    func testModernTouch() { touches("modern", then: "tavern") }
    func testInkTouch() { touches("ink", then: "ember") }
    func testArcanaTouch() { touches("arcana", then: "gate") }
    func testTavernTouch() { touches("tavern", then: "ink") }
    func testEmberTouch() { touches("ember", then: "tavern") }
    func testObservatoryTouch() { touches("observatory", then: "modern") }
    func testGateTouch() { touches("gate", then: "observatory") }

    /// What a new player has: the app in Modern, Ink beside it, and the others waiting on the season pass.
    func testNewPlayersLooksTouch() {
        let steps = [Step("look", "page:settings:look", 7)]
        start("modern", steps, pinned: false, earned: true)
        Thread.sleep(forTimeInterval: steps[0].wait)
        XCTAssertTrue(any("settings.look.modern").waitForExistence(timeout: 10)); capture("new player looks")
        XCTAssertTrue(any("settings.look.modern").isSelected, "Modern is where everyone starts")
        XCTAssertTrue(any("settings.look.ink").isEnabled, "Ink is everyone's")
        XCTAssertFalse(any("settings.look.today").exists, "Classic is put away")
        for look in ["arcana", "tavern", "ember", "observatory", "gate"] { XCTAssertFalse(any("settings.look.\(look)").isEnabled, "\(look) is won on the pass") }
        touch(any("settings.look.ink")); Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(any("settings.look.ink").isSelected); capture("new player in Ink")
    }

    /// A picture's name, and the step that shows it.
    private struct Step { let name: String, step: String, wait: TimeInterval
        init(_ name: String, _ step: String, _ wait: TimeInterval = 3.5) { self.name = name; self.step = step; self.wait = wait }
    }

    /// Today's look keeps its own tests (BoardPolishUITests, ScreenTourUITests); here only what changed with the new looks.
    func testTodayBoards() {
        boards("today", only: ["normal-battlefield", "stack-response-prompt", "stack-tray", "ability-showcase", "ability-choice", "mode-choice", "ask replacement", "full art stack"])
    }

    private func boards(_ look: String, only names: Set<String>? = nil) {
        func board(_ state: String, _ switches: String = "", as name: String? = nil, _ wait: TimeInterval = 3.5) -> Step {
            Step(name ?? state, "board:" + state + (switches.isEmpty ? "" : "|" + switches), wait)
        }
        var steps = [
            board("normal-battlefield", "", 7), board("normal-battlefield", "MAGICMOBILE_ARENA_HAND=pop", as: "hand pop"),
            board("normal-battlefield", "MAGICMOBILE_ARENA_HAND=spread", as: "hand spread"),
        ] + ["crowded-battlefield", "attached-permanents", "combat-arrows", "first-strike", "stack-response-prompt", "stack-tray", "ability-showcase",
             "mana-payment-prompt", "opening-hand", "library-choice", "search-select-prompt", "scry-choice", "mixed-card-choice", "ability-choice", "mode-choice",
             "may-trigger-prompt", "token-pile-choice", "commander-replacement-prompt", "card-target-prompt", "player-target-prompt",
             "damage-assignment-prompt", "unsupported-prompt-fallback", "zone-inspection", "token-copy-inspection", "full-hand-inspection",
             "four-player-focus", "four-player-spectating", "ai-thinking", "missing-card-art", "phase-announcement"].map { board($0) }
            + ["replacement", "starting-player", "piles", "pile-split", "mana-split", "divide"].map {
                board("normal-battlefield", "MAGICMOBILE_PREVIEW_PROMPT=\($0)", as: "ask \($0)")
            } + [
                board("mana-payment-prompt", "MAGICMOBILE_PREVIEW_AMOUNT=1", as: "ask amount"),
                board("normal-battlefield", "MAGICMOBILE_PREVIEW_OPEN_LOG=0.5", as: "log"),
                board("normal-battlefield", "MAGICMOBILE_PREVIEW_OPEN_MENU=1", as: "game settings"),
                board("normal-battlefield", "MAGICMOBILE_PREVIEW_TURN_ROPE=you", as: "rope"),
                board("normal-battlefield", "CARD_DESIGN=fullArt", as: "full art"),
                board("normal-battlefield", "CARD_DESIGN=fullArt|MAGICMOBILE_ARENA_HAND=pop", as: "full art hand pop"),
                board("normal-battlefield", "CARD_DESIGN=fullArt|MAGICMOBILE_ARENA_HAND=spread", as: "full art hand spread"),
                board("stack-response-prompt", "CARD_DESIGN=fullArt", as: "full art stack"),
                board("opening-hand", "CARD_DESIGN=fullArt", as: "full art opening hand"),
                board("victory", as: "victory first", 1.2), board("victory", as: "victory", 6), board("defeat", as: "defeat", 6),
            ] + [("versus", 4), ("table", 4), ("turn", 1.2), ("theirs", 1.2), ("roll", 6), ("up", 4), ("down", 4), ("award", 3), ("reward", 3)].map {
                // The moments round a game (docs/MOTION.md), each as it stands once it has arrived.
                Step("moment \($0.0)", "moment:\($0.0)", $0.1)
            }
        // Tavern's cards also stand without their painted frames (Settings > Card Frames).
        if look == "tavern" {
            steps += ["normal-battlefield", "crowded-battlefield", "attached-permanents", "combat-arrows"].map { board($0, "CARD_FRAMES=off", as: "no frames \($0)") }
        }
        if let names { steps = steps.filter { names.contains($0.name) } }
        start(look, steps)
        walk(look, steps) { step in
            // Night and the storm count stand once: a second copy lay on the opponent's life.
            if step.name == "zone-inspection" {
                XCTAssertEqual(self.app.descendants(matching: .any).matching(identifier: "board.tableHints").count, 1, "\(look): night and storm are shown once")
            }
            // What the table opens by touch.
            guard step.name == "normal-battlefield" else { return }
            for (button, name) in [("board.arena.menu", "game menu"), ("arena.pile.viewer.graveyard", "graveyard")] {
                guard self.app.buttons[button].exists else { continue }
                self.touch(self.app.buttons[button]); Thread.sleep(forTimeInterval: 1.5)
                self.capture("\(look) \(name)")
                if name == "game menu" { XCTAssertTrue(self.any("arena.menuCard").exists, "\(look): the gear opens its menu") }
                self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).tap(); Thread.sleep(forTimeInterval: 1)
            }
        }
    }

    /// What a player does on the table, in every look (Caleb's list of 2027-01-01): the commander from the portrait, a card of the hand
    /// tapped, held and slid along, and another look in the middle of the game.
    private func touches(_ look: String, then other: String) {
        let steps = [Step("zone-inspection", "board:zone-inspection", 7), Step("normal-battlefield", "board:normal-battlefield", 4)]
        start(look, steps, pinned: false)
        walk(look, steps, kind: " touch") { step in
            if step.name == "zone-inspection" { self.commander(look) } else { self.hand(look); self.swap(look, to: other) }
        }
    }

    private func any(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func commander(_ look: String) {
        let portrait = app.buttons["board.lifeOrb"]
        guard portrait.waitForExistence(timeout: 8) else { return XCTFail("\(look): no portrait") }
        touch(portrait)
        guard any("arena.playerCard").waitForExistence(timeout: 4) else { capture("\(look) touch no panel"); return XCTFail("\(look): the portrait opens the player's panel") }
        Thread.sleep(forTimeInterval: 1.5); capture("\(look) touch player panel")
        let card = any("arena.player.commander")
        XCTAssertTrue(card.exists, "\(look): the commander's card stands in the panel")
        XCTAssertTrue(app.buttons["arena.player.cast"].exists, "\(look): a commander you can pay for is cast from the panel")
        let zone = app.buttons["arena.player.zone.command"]
        XCTAssertTrue(zone.exists, "\(look): the command zone is on the panel")
        // At the tile's corner: all of it answers, not only its words (in six looks the panel closed instead, 2027-01-01).
        zone.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.15)).tap()
        XCTAssertTrue(any("arena.zone").waitForExistence(timeout: 4), "\(look): the command zone opens")
        Thread.sleep(forTimeInterval: 1); capture("\(look) touch command zone")
    }

    private func hand(_ look: String) {
        let cards = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'card-hand-'"))
        guard cards.firstMatch.waitForExistence(timeout: 5) else { tree("\(look) hand"); return XCTFail("\(look): no card in hand") }
        let list = cards.allElementsBoundByIndex.filter { $0.frame.width > 10 }.sorted { $0.frame.minX < $1.frame.minX }
        guard list.count > 2 else { return XCTFail("\(look): \(list.count) cards in hand") }
        let first = list[1].coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25)), last = list[list.count - 1].coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25))
        first.tap(); Thread.sleep(forTimeInterval: 0.6); capture("\(look) touch hand tapped")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); Thread.sleep(forTimeInterval: 0.6)
        // The picture is taken while the finger is still down.
        let taken = expectation(description: "held")
        DispatchQueue.global().asyncAfter(deadline: .now() + 2.2) {
            let shot = XCUIScreen.main.screenshot()
            DispatchQueue.main.async { let kept = XCTAttachment(screenshot: shot); kept.name = "\(look) touch hand held"; kept.lifetime = .keepAlways; self.add(kept); taken.fulfill() }
        }
        first.press(forDuration: 1, thenDragTo: last, withVelocity: .slow, thenHoldForDuration: 1.5)
        wait(for: [taken], timeout: 10)
        Thread.sleep(forTimeInterval: 0.8); capture("\(look) touch hand let go")
        XCTAssertFalse(any("card-inspection").exists, "\(look): letting go puts the card back")
    }

    private func swap(_ look: String, to other: String) {
        let menu = app.buttons["board.arena.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 4), "\(look): the game's menu"); touch(menu)
        let item = app.buttons["arena.menu.look"]
        if !item.waitForExistence(timeout: 4) {
            capture("\(look) touch no look"); touch(menu)
            guard item.waitForExistence(timeout: 4) else { return XCTFail("\(look): the game's menu offers the looks") }
            XCTFail("\(look): the game's menu opened only at a second touch")
        }
        Thread.sleep(forTimeInterval: 0.6); capture("\(look) touch menu"); touch(item)
        let choice = any("settings.look.\(other)")
        guard choice.waitForExistence(timeout: 4) else { capture("\(look) touch no choice"); return XCTFail("\(look): the looks are shown") }
        Thread.sleep(forTimeInterval: 1); capture("\(look) touch looks"); touch(choice)
        Thread.sleep(forTimeInterval: 2.5); capture("\(look) touch now \(other)")
        XCTAssertTrue(choice.isSelected, "\(look): \(other) is the look now")
        touch(app.buttons["board.looks.done"].firstMatch); Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(any("board.looks").exists, "\(other): the panel closes")
        XCTAssertTrue(app.buttons["board.lifeOrb"].exists && menu.exists, "\(other): the same game goes on")
        capture("\(look) touch goes on as \(other)")
    }

    /// The phone on its side: the board, what opens over it and the moments round a game.
    private func sideways(_ look: String) {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let steps = [Step("normal-battlefield", "board:normal-battlefield", 7)]
            + ["crowded-battlefield", "stack-response-prompt", "ability-choice", "library-choice", "opening-hand", "zone-inspection", "full-hand-inspection"].map { Step($0, "board:" + $0) }
            + [Step("game settings", "board:normal-battlefield|MAGICMOBILE_PREVIEW_OPEN_MENU=1"), Step("victory", "board:victory", 6)]
            + [("versus", 4), ("table", 4), ("turn", 1.2), ("roll", 6), ("up", 4)].map { Step("moment \($0.0)", "moment:\($0.0)", $0.1) }
            + ["home", "decks", "play", "play-ranked", "play-tables", "deck", "rankedHall", "profile", "friends", "public:ManaFiend", "settings", "learn", "draft:pack"]
                .map { Step("page " + $0.replacingOccurrences(of: ":", with: "-"), "page:" + $0, 5) }
        start(look, steps)
        walk(look, steps, kind: " side") { _ in }
    }

    /// What opens by a touch: the deck editor and its tools, the lists behind every `…`, the questions, and the pages no tab leads to.
    private func popups(_ look: String) {
        let steps = ["deck", "deck:new", "deck:import", "decks", "profile", "public:ManaFiend", "friends", "conversation:Ruthie", "bracket", "report", "guided", "name", "room"].enumerated().map {
            Step($1.replacingOccurrences(of: ":", with: "-"), "page:" + $1, $0 == 0 ? 7 : 4)
        } + [Step("chat", "moment:chat", 5), Step("game menu", "board:normal-battlefield|MAGICMOBILE_PREVIEW_OPEN_MENU=1", 4)]
        start(look, steps)
        walk(look, steps, kind: " pop") { step in self.open(step.name, look: look) }
    }

    /// Touches one thing after the other and takes a picture of what each opens. A thing that isn't there is noted, not failed: what a
    /// page offers depends on its fixture.
    private func open(_ page: String, look: String) {
        func shot(_ name: String) { capture("\(look) pop \(page) \(name)") }
        @discardableResult func tap(_ element: XCUIElement, _ name: String, wait: TimeInterval = 2, picture: Bool = true) -> Bool {
            guard element.waitForExistence(timeout: 3) else { print("TOUR \(look) \(page): no \(name)"); return false }
            touch(element); Thread.sleep(forTimeInterval: wait)
            if picture { shot(name) }
            return true
        }
        func button(_ id: String) -> XCUIElement { app.buttons.matching(identifier: id).firstMatch }
        func away() { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).tap(); Thread.sleep(forTimeInterval: 1) }
        switch page {
        case "deck":
            if tap(button("deckStudio.more"), "more") { away() }
            if tap(button("deckStudio.cards.filter"), "filter") { away() }
            tap(app.buttons["Ideas"].firstMatch, "ideas", wait: 4)
            app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 1.5); shot("ideas scrolled")
            app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); Thread.sleep(forTimeInterval: 1)
            tap(app.buttons["Analysis"].firstMatch, "analysis", wait: 3)
            app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 1.5); shot("analysis scrolled")
            app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); Thread.sleep(forTimeInterval: 1)
            tap(app.buttons["Cards"].firstMatch, "cards", picture: false)
            // A copy of it can be changed: its tools, the catalogue and the card search.
            guard tap(app.buttons["Edit a copy"].firstMatch, "editing", wait: 3) else { return }
            app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 1.5); shot("editing cards")
            app.swipeDown(velocity: .fast); Thread.sleep(forTimeInterval: 1)
            tap(button("deckStudio.addCards"), "add cards", wait: 4)
        case "deck-import":
            for method in ["Link", "Account", "Paste", "File"] where app.buttons[method].exists { tap(app.buttons[method].firstMatch, method) }
        case "decks":
            tap(button("deckStudio.library.filter"), "filter")
        case "profile":
            if tap(button("profile.title"), "titles") { away() }
            tap(app.buttons["Customization"].firstMatch, "customization", wait: 3)
        case "public-ManaFiend":
            if tap(button("publicProfile.challenge"), "challenge") { away() }
            guard tap(button("publicProfile.more"), "more") else { return }
            tap(app.buttons["Report player"].firstMatch, "question")
        case "friends":
            tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'friends.more.'")).firstMatch, "more")
        case "conversation-Ruthie":
            guard tap(button("conversation.more"), "more") else { return }
            tap(app.buttons["Block"].firstMatch, "question")
        case "game menu":
            let concede = button("board.menu.concede")
            for _ in 0..<4 where !(concede.exists && concede.isHittable) { app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 0.8) }
            shot("end")
            tap(concede, "question")
        default: break
        }
    }

    private func pages(_ look: String) {
        let steps = [Step("home", "page:home", 7)] + [
            "decks", "deck", "play", "play-ranked", "play-custom", "play-friends", "play-host", "play-tables", "rankedHall", "leaderboard", "profile", "collection",
            "draft", "draft:waiting", "draft:pack", "draft:booster", "draft:keep", "draft:build", "friends", "messages", "conversation:Ruthie", "public:ManaFiend", "search:ru", "queue", "updates", "downloads", "learn", "learn-table",
            "settings", "settings:look", "settings:gameplay", "settings:board", "settings:audio", "settings:display", "settings:performance", "settings:about", "settings:feedback",
        ].map { Step($0.replacingOccurrences(of: ":", with: "-"), "page:" + $0) }
        start(look, steps)
        walk(look, steps, kind: " page") { step in self.use(step.name, look: look) }
    }

    /// A page is laid out by its look (LookPages.swift), so its touches are checked in every look too.
    private func use(_ page: String, look: String) {
        func scrolled() { app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 1.5); capture("\(look) page \(page) scrolled") }
        switch page {
        case "decks":
            XCTAssertTrue(app.buttons["deckStudio.library.play"].isHittable, "\(look): the open deck's Play is in view without scrolling")
            XCTAssertTrue(app.buttons["deckStudio.edit"].isHittable, "\(look): Edit is in view")
            scrolled()
            let decks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'deckStudio.deck.'")).allElementsBoundByIndex
            // The opened deck's neighbours fan off the page, and asking whether those can be touched is itself an error.
            let screen = app.frame
            guard let other = decks.first(where: { screen.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) && $0.isHittable && !$0.isSelected }) else { return XCTFail("\(look): no other deck can be touched") }
            other.tap(); Thread.sleep(forTimeInterval: 2)
            capture("\(look) page decks another open")
        case "play":
            let change = app.buttons.matching(identifier: "play.changeDeck").firstMatch
            guard change.waitForExistence(timeout: 4) else { return XCTFail("\(look): no way to change the deck") }
            touch(change); Thread.sleep(forTimeInterval: 2.5)
            capture("\(look) page deck chooser")
            let decks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'play.deck.' AND identifier != 'play.deck.bracket'")).allElementsBoundByIndex
            guard let other = decks.first(where: { $0.exists && !$0.isSelected }) else { return XCTFail("\(look): no deck to take") }
            touch(other); Thread.sleep(forTimeInterval: 1.5)
            XCTAssertTrue(change.waitForExistence(timeout: 4), "\(look): a tap takes the deck and closes the chooser")
            let hard = app.buttons["quick.level.hard"]
            guard hard.exists else { return XCTFail("\(look): the levels are in view") }
            touch(hard); Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(hard.isSelected, "\(look): the level is chosen")
            capture("\(look) page play after choosing")
        case "play-tables":
            // Tables opens over Home with a head of its own: its gear is there, and a touch on it opens Settings. Home's own gear may still be
            // under the page; the one in front can be touched.
            let gears = app.buttons.matching(identifier: "menu.settings")
            guard gears.firstMatch.waitForExistence(timeout: 5) else { tree("\(look) play-tables"); return XCTFail("\(look): Tables has its head") }
            let gear = gears.allElementsBoundByIndex.last { $0.isHittable } ?? gears.element(boundBy: gears.count - 1)
            if !gear.isHittable { tree("\(look) play-tables") }
            touch(gear)
            XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 6), "\(look): the gear over Tables opens Settings")
        case "deck", "rankedHall", "profile", "draft", "collection", "leaderboard", "public-ManaFiend": scrolled()
        case "learn-table":
            // The walkthrough draws the table, its button and the look's cards.
            let on = app.buttons["howToPlay.next"]
            for page in 2...7 {
                guard on.waitForExistence(timeout: 3) else { return XCTFail("\(look): no way on in the walkthrough") }
                touch(on); Thread.sleep(forTimeInterval: 1.8)
                if [4, 5, 7].contains(page) { capture("\(look) page learn-table \(page)") }
            }
        case "draft-pack", "draft-keep":
            // A tap tears the 3D pack; its cards fly to their places.
            let pack = app.descendants(matching: .any)["draft.pack"].firstMatch
            guard pack.waitForExistence(timeout: 10) else { return XCTFail("\(look): no pack to open") }
            touch(pack); Thread.sleep(forTimeInterval: 0.7)
            capture("\(look) page \(page) tearing"); Thread.sleep(forTimeInterval: 3.5)
            capture("\(look) page \(page) open")
        default: break
        }
    }

    // MARK: Walking

    /// pinned: the look is a launch argument, which nothing in the app can change. A test that chooses another look starts unpinned.
    private func start(_ look: String, _ steps: [Step], pinned: Bool = true, earned: Bool = false) {
        app = XCUIApplication()
        UITestHarness.configure(app, preview: nil, extraArguments: [
            "-magicmobile.boardMode", "arena", "-magicmobile.draft.enabled", "YES", "-magicmobile.deckArtworkNetworkEnabled", "YES",
            "-deckStudio.cards.layout.v1", "Grid",
        ] + (pinned ? ["-magicmobile.look", look] : []))
        // A test starts with every look open; this one with what the pass has given a player who has played nothing.
        if earned { app.launchEnvironment["MAGICMOBILE_UI_TEST_LOOKS"] = "earned" } else if !pinned { app.launchEnvironment["MAGICMOBILE_UI_TEST_LOOK"] = look }
        app.launchEnvironment.removeValue(forKey: "MAGICMOBILE_FORCE_CARD_PLACEHOLDERS")
        app.launchEnvironment["MAGICMOBILE_UI_TEST_SOCIAL"] = earned ? "new" : "1"
        // Where the heads are in the pictures of this tour: Vision can't see them in the Simulator (Looks/ArtHeads.swift).
        app.launchEnvironment["MAGICMOBILE_HEADS"] = Bundle(for: Self.self).path(forResource: "heads", ofType: "txt")
        app.launchEnvironment["MAGICMOBILE_PREVIEW_CLEAN"] = "1"
        if !steps.contains(where: { $0.step.hasPrefix("page:") }) { app.launchEnvironment["MAGICMOBILE_UI_TEST_NO_CLOCK"] = "1" }
        app.launchEnvironment["MAGICMOBILE_TOUR"] = steps.map(\.step).joined(separator: ",")
        app.launch()
    }

    private func walk(_ look: String, _ steps: [Step], kind: String = "", then: (Step) -> Void) {
        for (index, step) in steps.enumerated() {
            if index > 0 {
                CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.calebfeliciano.magicmobile.tour.next" as CFString), nil, nil, true)
            }
            Thread.sleep(forTimeInterval: step.wait)
            settle(step.name, look: look)
            for closer in ["pass.ceremony.close", "award.ceremony.continue"] where kind != "" && app.buttons[closer].exists {
                touch(app.buttons[closer]); Thread.sleep(forTimeInterval: 1.2)
            }
            guard app.state == .runningForeground else { return XCTFail("\(look): the app stopped at \(step.name)") }
            capture("\(look)\(kind) \(step.name)")
            then(step)
        }
        app.terminate()
    }

    /// A draft page is photographed once its own draft stands there.
    private func settle(_ page: String, look: String) {
        let packs = ["draft-pack": 1, "draft-keep": 2, "draft-booster": 3]
        let own: XCUIElement
        if let number = packs[page] { own = app.staticTexts["Pack \(number) of 13"].firstMatch }
        // The page's own name is lost under the screen's; its Play button is there only once the draft is built.
        else if page == "draft-build" { own = app.buttons["draft.play"].firstMatch }
        else { return }
        guard own.waitForExistence(timeout: 40) else { tree("\(look) \(page)"); return XCTFail("\(look): \(page) never came") }
        // The 3D packs stand up one after the other.
        Thread.sleep(forTimeInterval: 3)
    }

    /// What the app says is on the screen, kept beside the pictures.
    private func tree(_ name: String) {
        let text = XCTAttachment(string: app.debugDescription)
        text.name = "\(name) tree"
        text.lifetime = .keepAlways
        add(text)
    }

    /// A touch where the thing is drawn, whatever the accessibility tree thinks lies over it.
    private func touch(_ element: XCUIElement) { element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
