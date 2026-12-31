import XCTest
@testable import MagicMobile

/// The shared motion of every look's board (docs/MOTION.md): how hard a hit is, who caused what, and when it happens.
final class BoardFXMotionTests: XCTestCase {
    private func card(_ id: String, _ player: String, name: String = "Bear", power: Int = 2, attacking: Bool = false, blocking: [String] = [],
                      damage: Int = 0, counters: Int = 0, token: Bool = false, tapped: Bool = false, zone: BoardFXZone = .battlefield,
                      keywords: Set<CombatKeyword> = []) -> BoardFXState.Card {
        var card = BoardFXState.Card(id: id, playerID: player, zone: zone, name: name, tint: .green, damage: damage, counters: counters,
                                     attacking: attacking, blocking: blocking, isLand: false, isToken: token)
        card.power = power
        card.toughness = 4
        card.tapped = tapped
        card.keywords = keywords
        return card
    }

    private func state(step: String = "combat-damage", lives: [String: Int] = ["a": 40, "b": 40], _ cards: [BoardFXState.Card],
                       stack: [BoardFXState.StackItem] = [], defenders: [String: String] = [:], blocked: Set<String> = [],
                       hands: [String: Int] = [:], libraries: [String: Int] = [:]) -> BoardFXState {
        var state = BoardFXState(gameID: "g", step: step, lives: lives, cards: Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) }), stack: stack,
                                 defenders: defenders, blockedAttackers: blocked)
        state.hands = hands
        state.libraries = libraries
        return state
    }

    private func object(_ id: String, source: String? = nil, targets: [String] = [], ability: Bool = true) -> BoardFXState.StackItem {
        BoardFXState.StackItem(id: id, name: id, controllerID: "a", tint: .red, isAbility: ability, sourceID: source, targets: targets)
    }

    private func plan(_ old: BoardFXState, _ new: BoardFXState, level: BoardFXLevel = .full) -> (context: BoardFXContext, fx: [ScheduledBoardFX]) {
        let events = BoardEventDiffer.events(from: old, to: new), context = BoardFXContext(from: old, to: new, events: events)
        return (context, BoardFXScheduler.schedule(context.adding(to: events), level: level, pace: .arena, viewerID: "a", context: context))
    }

    private func lines(_ context: BoardFXContext) -> [String] {
        context.extras.compactMap { if case let .abilityLine(from, to, _, boon) = $0 { return "\(from ?? "stack")>\(to.id)\(boon ? "+" : "-")" } else { return nil } }.sorted()
    }

    func testForceFollowsTheDamage() {
        XCTAssertEqual([1, 2, 3, 5, 6, 9, 10, 15].map { BoardFXForce(damage: $0) }, [.tap, .tap, .hit, .hit, .heavy, .heavy, .crushing, .crushing])
    }

    func testAStrikeKnowsItsWeightAndKeywords() {
        let old = state(step: "declare-blockers", [card("t", "a", power: 6, attacking: true, keywords: [.trample, .lifelink]), card("w", "b", blocking: ["t"])],
                        defenders: ["t": "b"], blocked: ["t"])
        let new = state(lives: ["a": 46, "b": 36], [card("t", "a", power: 6, attacking: true, damage: 2, keywords: [.trample, .lifelink]), card("w", "b", zone: .graveyard)],
                        defenders: ["t": "b"], blocked: ["t"])
        let (context, fx) = plan(old, new)
        let strike = context.strikes["t"]
        XCTAssertEqual(strike?.force, .heavy)
        XCTAssertEqual(strike?.carriesInto, "b", "it tramples on into the player")
        XCTAssertEqual(strike?.heals, "a")
        XCTAssertEqual(fx.first { if case .combatStrike("t", _, _, _) = $0.event { return true }; return false }?.strike, strike)
        XCTAssertEqual(fx.filter { $0.strike != nil }.count, 1)
        XCTAssertEqual(lines(context), [], "combat shows who did it by itself")
    }

    func testATrampleThatEndsInTheBlockerCarriesNowhere() {
        let old = state([card("t", "a", power: 2, attacking: true, keywords: [.trample]), card("w", "b", blocking: ["t"])], defenders: ["t": "b"], blocked: ["t"])
        let new = state([card("t", "a", power: 2, attacking: true, keywords: [.trample]), card("w", "b", blocking: ["t"], damage: 2)], defenders: ["t": "b"], blocked: ["t"])
        XCTAssertNil(plan(old, new).context.strikes["t"]?.carriesInto)
    }

    func testAPileGoesAsAVolley() {
        let goblins = (1...14).map { card(String(format: "g%02d", $0), "a", name: "Goblin", power: 1, attacking: true, token: true) }
        let defenders = Dictionary(uniqueKeysWithValues: goblins.map { ($0.id, "b") })
        let (context, fx) = plan(state(step: "declare-blockers", goblins, defenders: defenders), state(lives: ["a": 40, "b": 26], goblins, defenders: defenders))
        let strikes = fx.filter { $0.strike != nil }
        XCTAssertEqual(strikes.count, BoardFXContext.pileStrikes)
        XCTAssertEqual(strikes.reduce(0) { $0 + ($1.strike?.total ?? 0) }, 14, "every goblin is counted")
        let flashes = strikes.filter { $0.strike?.flashes == true }.map(\.handoff)
        XCTAssertTrue(zip(flashes, flashes.dropFirst()).allSatisfy { $1 - $0 > 1.0 / 3 }, "three flashes a second at most")
        XCTAssertLessThanOrEqual(strikes.map(\.end).max()!, BoardFXScheduler.volley + 0.001)
        XCTAssertEqual(context.folded.count, 14 - BoardFXContext.pileStrikes)
        XCTAssertTrue(fx.contains { $0.event == .lifeChanged(playerID: "b", delta: -14) })
    }

    func testManyDifferentAttackersStayWithinTheVolley() {
        let attackers = (1...12).map { card("x\($0)", "a", name: "Creature \($0)", power: 2, attacking: true) }
        let defenders = Dictionary(uniqueKeysWithValues: attackers.map { ($0.id, "b") })
        let fx = plan(state(step: "declare-blockers", attackers, defenders: defenders), state(lives: ["a": 40, "b": 16], attackers, defenders: defenders)).fx
        let strikes = fx.filter { $0.strike != nil }
        XCTAssertEqual(strikes.count, BoardFXContext.strikeLimit)
        XCTAssertLessThanOrEqual(strikes.map(\.end).max()!, BoardFXScheduler.volley + 0.001)
    }

    func testTwoOrThreeStrikesKeepTheReferencesPace() {
        XCTAssertEqual(BoardFXScheduler.strikeSpacing(1), 0.38)
        XCTAssertEqual(BoardFXScheduler.strikeSpacing(3), 0.38)
        XCTAssertEqual(BoardFXScheduler.strikeSpacing(6), (1.6 - 0.45) / 5, accuracy: 0.001)
    }

    func testAnAbilityShowsWhoItCameFromAndWhatItReached() {
        let source = card("src", "a", name: "Chainwhirler")
        let old = state(step: "main", [source, card("x", "b"), card("y", "b")], stack: [object("ab", source: "src")])
        let new = state(step: "main", lives: ["a": 40, "b": 39], [source, card("x", "b", damage: 1), card("y", "b", zone: .graveyard)])
        let (context, fx) = plan(old, new)
        XCTAssertEqual(lines(context), ["src>b-", "src>x-", "src>y-"])
        let arrive = fx.first { if case .abilityLine = $0.event { return true }; return false }!.handoff
        for effect in fx {
            if case .abilityLine = effect.event { XCTAssertEqual(effect.delay, 0, accuracy: 0.001, "they fan out together"); continue }
            XCTAssertGreaterThanOrEqual(effect.delay, arrive - 0.001, "what it did shows as the line lands")
        }
    }

    func testLinesNeverMakeAnUpdateLonger() {
        let old = state(step: "main", [card("x", "b")], stack: [object("ab", ability: false)])
        let new = state(step: "main", lives: ["a": 40, "b": 37], [card("x", "b", damage: 3)])
        let events = BoardEventDiffer.events(from: old, to: new)
        let before = BoardFXScheduler.schedule(events, level: .full, pace: .arena, viewerID: "a").map(\.end).max()!
        XCTAssertLessThanOrEqual(plan(old, new).fx.map(\.end).max()!, before + 0.02)
    }

    func testASpellsLineComesFromTheStack() {
        let old = state(step: "main", [card("x", "b")], stack: [object("murder", targets: ["x"], ability: false)])
        XCTAssertEqual(lines(plan(old, state(step: "main", [card("x", "b", zone: .graveyard)])).context), ["stack>x-"])
    }

    func testNoLineWhenTheSnapshotCannotSayWhoDidIt() {
        let hurt = [card("x", "b", damage: 2)], fine = [card("x", "b")]
        let two = state(step: "main", fine, stack: [object("one"), object("two")])
        XCTAssertEqual(lines(plan(two, state(step: "main", hurt)).context), [], "two objects resolved at once")
        let named = state(step: "main", fine, stack: [object("one", targets: ["x"], ability: false), object("two")])
        XCTAssertEqual(lines(plan(named, state(step: "main", hurt)).context), ["stack>x-"], "unless one of them named it")
        let one = state(step: "main", fine, stack: [object("one")])
        XCTAssertEqual(lines(plan(one, state(step: "end", hurt)).context), [], "another step may have done it")
        XCTAssertEqual(lines(plan(one, state(step: "main", hurt, stack: [object("new")])).context), [], "so may something that triggered")
        XCTAssertEqual(lines(plan(state(step: "main", fine), state(step: "main", hurt)).context), [], "nothing resolved")
    }

    func testDrawingIsCountedAndNeverNamed() {
        let source = card("arena", "a")
        let old = state(step: "upkeep", [source], stack: [object("ab", source: "arena")], hands: ["a": 3, "b": 7], libraries: ["a": 50, "b": 50])
        let new = state(step: "upkeep", lives: ["a": 39, "b": 40], [source], hands: ["a": 4, "b": 7], libraries: ["a": 49, "b": 50])
        let context = plan(old, new).context
        XCTAssertTrue(context.extras.contains(.cardsDrawn(playerID: "a", count: 1)))
        XCTAssertTrue(lines(context).contains("arena>a+") || lines(context).contains("arena>a-"))
    }

    func testOnlyWhatSomethingElseTappedShudders() {
        let icy = card("icy", "a"), giant = card("giant", "b")
        let old = state(step: "main", [icy, giant], stack: [object("ab", source: "icy", targets: ["giant"])])
        let new = state(step: "main", [card("icy", "a", tapped: true), card("giant", "b", tapped: true)])
        let extras = plan(old, new).context.extras
        XCTAssertTrue(extras.contains(.tappedDown(cardID: "giant")))
        XCTAssertFalse(extras.contains(.tappedDown(cardID: "icy")), "the source paid for it")
        let alone = plan(state(step: "main", [giant]), state(step: "main", [card("giant", "b", tapped: true)])).context.extras
        XCTAssertEqual(alone, [], "a creature that just taps shows nothing")
    }

    func testReducedKeepsTheFactsWithoutTravel() {
        let source = card("src", "a")
        let old = state(step: "main", [source, card("x", "b")], stack: [object("ab", source: "src")])
        let fx = plan(old, state(step: "main", [source, card("x", "b", damage: 1)]), level: .reduced).fx
        XCTAssertTrue(fx.contains { if case .abilityLine = $0.event { return true }; return false })
        XCTAssertTrue(fx.allSatisfy { !$0.usesMotion && $0.aftermath == 0 })
        XCTAssertEqual(plan(old, state(step: "main", [source, card("x", "b", damage: 1)]), level: .off).fx, [])
    }

    // MARK: Movement

    func testAStrikeHitsOnTimeStopsAndComesHome() {
        for force in BoardFXForce.allCases {
            let path = BoardFXStrikePath(from: CGPoint(x: 100, y: 300), hit: CGPoint(x: 200, y: 80), height: 80, force: force)
            XCTAssertEqual(path.place(at: 0)!.center.y, 300, accuracy: 0.01)
            XCTAssertGreaterThan(path.place(at: 0.08)!.center.y, 300, "it winds up away from its target")
            XCTAssertEqual(path.place(at: path.impact - 0.0001)!.center.y, 80, accuracy: 1, "the hit is where the damage shows")
            XCTAssertEqual(path.place(at: path.impact + force.stop * 0.99)!.center.y, 80, accuracy: 1, "and stops there")
            XCTAssertEqual(path.place(at: path.length - 0.0001)!.center.x, 100, accuracy: 1)
            XCTAssertNil(path.place(at: path.length))
        }
    }

    func testAFlyerRisesAndATramplerCarriesOn() {
        let low = BoardFXStrikePath(from: CGPoint(x: 0, y: 300), hit: CGPoint(x: 0, y: 100), height: 80)
        let high = BoardFXStrikePath(from: CGPoint(x: 0, y: 300), hit: CGPoint(x: 0, y: 100), height: 80, flying: true)
        XCTAssertGreaterThan(high.place(at: 0.08)!.lift, low.place(at: 0.08)!.lift)
        XCTAssertGreaterThan(high.place(at: 0.08)!.pose.scale, low.place(at: 0.08)!.pose.scale)
        let through = BoardFXStrikePath(from: CGPoint(x: 0, y: 300), hit: CGPoint(x: 0, y: 100), through: CGPoint(x: 40, y: 20), height: 80)
        XCTAssertEqual(through.place(at: BoardFXStrikeBeat.carry(0.45))!.center.y, 20, accuracy: 1)
    }

    func testEveryMoveStartsAndEndsAtRest() {
        let kinds: [BoardFXTileMove.Kind] = [.lift(direction: -1), .brace(direction: 1), .answer, .swell, .shrink, .shudder]
        for kind in kinds {
            let move = BoardFXTileMove(batch: Date(), from: 0, kind: kind)
            XCTAssertEqual(move.pose(at: -0.01), .rest)
            XCTAssertEqual(move.pose(at: move.length), .rest)
            let end = move.pose(at: move.length - 0.001)
            XCTAssertEqual(end.scale, 1, accuracy: 0.02, "\(kind)")
            XCTAssertEqual(end.y, 0, accuracy: 0.02, "\(kind)")
        }
        let knocks = BoardFXForce.allCases.map { BoardFXTileMove(batch: Date(), from: 0, kind: .knock(force: $0, direction: 1)).pose(at: 0.03).y }
        XCTAssertEqual(knocks, knocks.sorted(), "harder hits push further")
    }

    func testAPortraitsLifeFallsHitByHit() {
        let count = BoardFXLifeCount(batch: Date(), before: 40, after: 28, strikes: [(0.95, 6), (0.19, 2), (0.57, 4)], settles: 1.2)
        XCTAssertEqual([0, 0.2, 0.6, 1, 1.3].map(count.life(at:)), [40, 38, 34, 28, 28])
        let gained = BoardFXLifeCount(batch: Date(), before: 30, after: 34, strikes: [], settles: 0.3)
        XCTAssertEqual([0, 0.4].map(gained.life(at:)), [30, 34])
    }

    func testAHurtPortraitIsPushedOnceForEachHit() {
        let attackers = [card("p", "a", name: "P", power: 3, attacking: true), card("q", "a", name: "Q", power: 7, attacking: true)]
        let old = state(step: "declare-blockers", attackers, defenders: ["p": "b", "q": "b"])
        let new = state(lives: ["a": 40, "b": 30], attackers, defenders: ["p": "b", "q": "b"])
        var motion = BoardFXCardMotion()
        let start = Date()
        for fx in plan(old, new).fx { motion.add(ActiveBoardFX(scheduled: fx, start: start), viewerID: "a", board: new) }
        let forces = (motion.seats["b"] ?? []).compactMap { move -> BoardFXForce? in if case let .knock(force, _) = move.kind { return force }; return nil }
        XCTAssertEqual(forces.sorted(), [.hit, .heavy])
    }
}
