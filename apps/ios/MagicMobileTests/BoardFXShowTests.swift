import XCTest
@testable import MagicMobile

/// The full-screen scenes (docs/MOTION.md): which play earns one, when it starts, and that nothing else waits for it.
final class BoardFXShowTests: XCTestCase {
    private typealias Card = BoardFXState.Card

    private func card(_ id: String, _ player: String = "b", zone: BoardFXZone = .battlefield, creature: Bool = true, land: Bool = false, damage: Int = 0, power: Int = 2,
                      attacking: Bool = false, name: String? = nil) -> Card {
        var card = Card(id: id, playerID: player, zone: zone, name: name ?? id, tint: .green, damage: damage, counters: 0, attacking: attacking, isLand: land)
        card.isCreature = creature && !land
        card.power = power
        card.toughness = power
        return card
    }

    private func spell(_ colors: String, cost: Int = 5, targets: [String] = [], by player: String = "a", name: String = "spell", ability: Bool = false, counters: Bool = false) -> BoardFXState.StackItem {
        BoardFXState.StackItem(id: name, name: name, controllerID: player, tint: .white, isAbility: ability, manaValue: cost, sourceID: "card-" + name, targets: targets,
                               counters: counters, colors: colors.map(String.init))
    }

    private func state(_ cards: [Card] = [], stack: [BoardFXState.StackItem] = [], lives: [String: Int] = ["a": 40, "b": 40], step: String = "main",
                       defenders: [String: String] = [:], _ change: (inout BoardFXState.Table) -> Void = { _ in }) -> BoardFXState {
        var state = BoardFXState(gameID: "g", step: step, lives: lives, cards: Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) }), stack: stack, defenders: defenders)
        state.table.active = "a"
        change(&state.table)
        return state
    }

    private func schedule(_ old: BoardFXState, _ new: BoardFXState, hold: TimeInterval = 0, commanders: Set<String> = []) -> [ScheduledBoardFX] {
        let events = BoardEventDiffer.events(from: old, to: new, commanders: commanders), context = BoardFXContext(from: old, to: new, events: events)
        let main = BoardFXScheduler.schedule(context.adding(to: events), level: .full, hold: hold, pace: .arena, viewerID: "a", context: context)
        return main + BoardFXScheduler.place(BoardFXMomentReader.moments(from: old, to: new, events: events), beside: main, level: .full, firstID: main.count, hold: hold)
    }

    private func show(_ old: BoardFXState, _ new: BoardFXState, commanders: Set<String> = []) -> (show: BoardFXShow, at: TimeInterval)? {
        BoardFXShowReader.show(from: old, to: new, scheduled: schedule(old, new, commanders: commanders), commanders: commanders)
    }

    // MARK: The five colours

    func testEachColourNeedsItsOwnDeed() {
        let board = [card("x"), card("y")]
        let exiled = state([card("x", zone: .exile), card("y")]), bounced = state([card("x", zone: .hand), card("y")])
        let dead = state([card("x", zone: .graveyard), card("y", zone: .graveyard)]), hurt = state([card("x", damage: 3), card("y")])
        let grown = state([card("x", power: 7), card("y")])
        func kind(_ colors: String, _ after: BoardFXState) -> BoardFXShow.Kind? { show(state(board, stack: [spell(colors, targets: ["x"])]), after)?.show.kind }
        XCTAssertEqual(kind("W", exiled), .white)
        XCTAssertEqual(kind("U", bounced), .blue)
        XCTAssertEqual(kind("B", dead), .black)
        XCTAssertEqual(kind("R", hurt), .red)
        XCTAssertEqual(kind("R", dead), .red)
        XCTAssertEqual(kind("G", grown), .green)
        // A colour that did something else has no scene; of two colours, the one whose deed it did.
        XCTAssertNil(kind("W", hurt))
        XCTAssertNil(kind("G", dead))
        XCTAssertNil(kind("", dead))
        XCTAssertEqual(kind("WB", dead), .black)
        XCTAssertEqual(kind("WR", exiled), .white)
    }

    func testASmallSpellKeepsItsBolt() {
        let old = state([card("x"), card("y"), card("z")], stack: [spell("R", cost: 1, targets: ["x"])])
        XCTAssertNil(show(old, state([card("x", damage: 3), card("y"), card("z")])))
        XCTAssertEqual(show(old, state([card("x", damage: 3), card("y", damage: 3), card("z", damage: 3)]))?.show.kind, .red, "unless it changed several permanents")
    }

    func testRampAndBurnToTheFace() {
        let ramp = show(state(stack: [spell("G", cost: 4)]), state([card("l1", "a", land: true), card("l2", "a", land: true)]))
        XCTAssertEqual(ramp?.show.kind, .green)
        XCTAssertEqual(ramp?.show.marks.map(\.target.id).sorted(), ["l1", "l2"])
        XCTAssertNil(show(state(stack: [spell("G", cost: 4)]), state([card("l1", "b", land: true)])), "somebody else's land")
        XCTAssertEqual(show(state(stack: [spell("R")]), state(lives: ["a": 40, "b": 35]))?.show.marks.map(\.target), [.player("b")])
        XCTAssertNil(show(state(stack: [spell("R")]), state(lives: ["a": 38, "b": 40])), "what it cost its own player")
    }

    func testNoSceneForAbilitiesCounteredSpellsOrFights() {
        let board = [card("x")], dead = [card("x", zone: .exile)]
        XCTAssertNil(show(state(board, stack: [spell("W", ability: true)]), state(dead)))
        XCTAssertNil(show(state(board, stack: [spell("U", targets: ["big"], by: "b", name: "no", counters: true), spell("W", name: "big")]), state(dead)))
        let fight = [card("a1", "a", attacking: true), card("x")]
        XCTAssertNil(show(state(fight, stack: [spell("R")], step: "declare-blockers", defenders: ["a1": "b"]),
                          state([card("a1", "a", attacking: true), card("x", damage: 2)], lives: ["a": 40, "b": 38], step: "combat-damage", defenders: ["a1": "b"])))
    }

    // MARK: Times

    func testTheDeedFallsWhenTheBoardShowsIt() throws {
        let old = state([card("x"), card("y"), card("z")], stack: [spell("W", targets: ["x", "y", "z"])])
        let new = state([card("x", zone: .exile), card("y", zone: .exile), card("z", zone: .exile)])
        let plan = schedule(old, new, hold: 1), found = try XCTUnwrap(BoardFXShowReader.show(from: old, to: new, scheduled: plan))
        let leaving = plan.filter { if case .leftBattlefield = $0.event { return true }; return false }.map(\.delay).sorted()
        XCTAssertEqual(found.at + found.show.deed, leaving[0], accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(found.at, 1, "not before what the board still shows")
        for (mark, time) in zip(found.show.marks, leaving) { XCTAssertEqual(mark.at, time - leaving[0], accuracy: 0.001) }
    }

    func testLengths() {
        let mark = [BoardFXShow.Mark(target: .card("x"))]
        for kind in [BoardFXShow.Kind.white, .blue, .black, .red, .green] {
            var show = BoardFXShow(kind: kind, marks: mark, source: "s", deed: BoardFXShow.lead)
            XCTAssertLessThanOrEqual(show.length, 1.001)
            show.short = true
            show.deed = BoardFXShow.shortLead
            XCTAssertLessThanOrEqual(show.length, 0.501)
            XCTAssertEqual(show.nearest, 1, "no camera in the short form")
            XCTAssertNil(show.bends)
        }
        XCTAssertLessThanOrEqual(BoardFXShow(kind: .commander("Jadzia, Somebody Else"), marks: [], source: "s").length, 1.4)
    }

    func testTheTableIsBackAsItWas() {
        let kinds: [BoardFXShow.Kind] = [.white, .blue, .black, .red, .green, .commander("X"), .arrival, .crush, .finale, .giant, .wipe, .swarm, .ramp, .walker, .extraTurn]
        for kind in kinds {
            let show = BoardFXShow(kind: kind, marks: [.init(target: .card("x"))], source: "s", deed: 0.2)
            for t in [-0.1, 0, show.length, show.length + 1] {
                XCTAssertEqual(show.camera(at: t), 1, accuracy: 0.0001)
                XCTAssertEqual(show.dim(at: t), 0, accuracy: 0.0001)
                XCTAssertNil(show.bend(at: t))
                XCTAssertEqual(show.flash(at: t), 0, accuracy: 0.0001)
            }
            for step in 0...100 {
                let t = show.length * Double(step) / 100
                XCTAssertLessThanOrEqual(show.dim(at: t), 0.65)
                XCTAssertLessThanOrEqual(show.camera(at: t), 1.2)
                XCTAssertLessThanOrEqual(show.flash(at: t), BoardFXShow.brightest, "never a white screen")
            }
        }
    }

    func testATapEndsAScene() {
        let show = BoardFXShow(kind: .red, marks: [.init(target: .card("x"))], source: "s", deed: 0.2), cut = show.cut(at: 0.4)
        XCTAssertEqual(cut.length, 0.4 + BoardFXShow.cutFade, accuracy: 0.0001)
        XCTAssertEqual(cut.colour(at: cut.length), 0)
        XCTAssertGreaterThan(cut.colour(at: 0.4), 0.5)
        XCTAssertEqual(cut.cut(at: 0.45), cut, "once")
        let last = BoardFXShow(kind: .finale, marks: [], source: "s")
        XCTAssertEqual(last.cut(at: 0.3), last, "the last hit is always seen")
    }

    func testLettersStandInTime() {
        XCTAssertEqual(BoardFXShow.title("Jadzia, Somebody Else").name, "Jadzia")
        XCTAssertEqual(BoardFXShow.title("Jadzia, Somebody Else").epithet, "Somebody Else")
        // In every look the whole name stands by 0.95 s, and a short one is not hurried.
        for manner in LookManner.allCases {
            for letters in [1, 6, 24, 40] {
                let timing = LookWordTiming(manner, letters: letters), stands = (0..<letters).map(timing.lands).max() ?? 0
                XCTAssertLessThanOrEqual(BoardFXShow.nameLead + stands / BoardFXShow.pace(stands), 0.9501)
                XCTAssertGreaterThanOrEqual(BoardFXShow.pace(stands), 1)
            }
        }
    }

    // MARK: Big moments

    func testAHitOfTenTheLastHitAndACommander() throws {
        func fight(_ power: Int, over: Bool = false) -> (show: BoardFXShow, at: TimeInterval)? {
            show(state([card("a1", "a", power: power, attacking: true)], lives: ["a": 40, "b": power], step: "declare-blockers", defenders: ["a1": "b"]),
                 state([card("a1", "a", power: power, attacking: true)], lives: ["a": 40, "b": 0], step: "combat-damage", defenders: ["a1": "b"]) {
                     if over { $0.over = true; $0.out = ["b"] }
                 })
        }
        XCTAssertNil(fight(9))
        XCTAssertEqual(fight(10)?.show.kind, .crush)
        let last = try XCTUnwrap(fight(3, over: true))
        XCTAssertEqual(last.show.kind, .finale)
        XCTAssertTrue(last.show.isHeld(at: last.show.deed + 0.1))
        XCTAssertFalse(last.show.isHeld(at: last.show.deed + 0.21))
        let cast = BoardFXState.StackItem(id: "c", name: "Boss", controllerID: "a", tint: .red)
        XCTAssertEqual(show(state(), state(stack: [cast]), commanders: ["Boss"])?.show.kind, .commander("Boss"))
        XCTAssertEqual(show(state(stack: [cast]), state([card("boss", "a", name: "Boss")]), commanders: ["Boss"])?.show.kind, .arrival)
    }

    // MARK: What comes and goes at once

    private func token(_ id: String, _ player: String = "a") -> Card { var card = card(id, player, power: 1, name: "Soldier"); card.isToken = true; return card }

    func testSevenPowerLandsAndAPlaneswalkerArrives() {
        XCTAssertEqual(show(state(stack: [spell("G")]), state([card("big", "a", power: 7)]))?.show.kind, .giant)
        XCTAssertNil(show(state(stack: [spell("G")]), state([card("big", "a", power: 6)])))
        XCTAssertNil(show(state([card("big", "a", power: 7)]), state([card("big", "a", power: 9)])), "it was there")
        var walker = card("w", "a", creature: false)
        walker.isPlaneswalker = true
        XCTAssertEqual(show(state(stack: [spell("W")]), state([walker, card("big", "a", power: 8)]))?.show.kind, .walker)
        let lengths = [(BoardFXShow.Kind.giant, (0.7, 0.4)), (.walker, (0.9, 0.4))]
        for (kind, length) in lengths {
            var show = BoardFXShow(kind: kind, marks: [.init(target: .card("x"))], source: "x", deed: BoardFXShow.lead)
            XCTAssertEqual(show.length, length.0, accuracy: 0.001)
            show.short = true
            show.deed = BoardFXShow.shortLead
            XCTAssertEqual(show.length, length.1, accuracy: 0.001)
            XCTAssertEqual(show.flash(at: show.deed + 0.03), 0, "the short form has no flash")
        }
    }

    func testAWipeIsOneWave() throws {
        let ids = (0..<8).map { "x\($0)" }, old = state(ids.map { card($0) }, stack: [spell("W")]), new = state(ids.map { card($0, zone: .graveyard) })
        XCTAssertEqual(show(old, new)?.show.kind, .wipe, "a white spell that destroys has no column")
        XCTAssertEqual(show(state(ids.map { card($0) }, stack: [spell("W")]), state(ids.map { card($0, zone: .exile) }))?.show.kind, .wipe, "more than a colour is drawn for")
        XCTAssertEqual(show(state(ids.map { card($0) }, stack: [spell("B")]), new)?.show.kind, .black, "smoke takes them all")
        XCTAssertNil(show(state([card("x"), card("y")]), state([card("x", zone: .graveyard), card("y", zone: .graveyard)])), "two")
        // The times are those of today; the cards take them in the order they lie in.
        let plan = schedule(old, new), places = Dictionary(uniqueKeysWithValues: zip(ids, [5, 1, 7, 3, 0, 6, 2, 4].map(Double.init)))
        for upward in [false, true] {
            let swept = BoardFXScheduler.sweep(plan, upward: upward) { places[$0] }
            XCTAssertEqual(swept.map(\.delay).sorted(), plan.map(\.delay).sorted())
            XCTAssertEqual(swept.map(\.end).max(), plan.map(\.end).max(), "no longer than it was")
            XCTAssertEqual(swept.map(\.id), plan.map(\.id))
            let order = swept.filter { if case .leftBattlefield = $0.event { return true }; return false }.sorted { $0.delay < $1.delay }.compactMap { places[$0.event.subjectID] }
            XCTAssertEqual(order, upward ? order.sorted(by: >) : order.sorted())
        }
        XCTAssertEqual(BoardFXScheduler.sweep(plan, upward: true) { $0 == "x3" ? nil : 1 }, plan, "a card nobody can place: as it was")
    }

    func testTokensLandsAndMana() {
        XCTAssertEqual(show(state(stack: [spell("W")]), state((0..<4).map { token("t\($0)") }))?.show.kind, .swarm)
        XCTAssertNil(show(state(stack: [spell("W")]), state((0..<3).map { token("t\($0)") })))
        XCTAssertNil(show(state(stack: [spell("W")]), state((0..<4).map { token("t\($0)", $0 % 2 == 0 ? "a" : "b") })), "two each")
        let lands = (0..<3).map { card("l\($0)", "a", land: true) }
        XCTAssertEqual(show(state(stack: [spell("")]), state(lands))?.show.kind, .ramp)
        XCTAssertEqual(show(state(stack: [spell("G")]), state(lands))?.show.kind, .green, "a green spell has its roots")
        XCTAssertNil(show(state(stack: [spell("")]), state(Array(lands.prefix(2)))))
        var tapped = lands
        for i in tapped.indices { tapped[i].tapped = true }
        func pool(_ had: Int, _ has: Int) -> BoardFXShow.Kind? { show(state(lands) { $0.mana = ["a": ["G": had]] }, state(tapped) { $0.mana = ["a": ["G": has - 2, "C": 2]] })?.show.kind }
        XCTAssertEqual(pool(8, 10), .ramp)
        XCTAssertNil(pool(6, 9))
        XCTAssertNil(pool(10, 12), "once, as it is reached")
    }

    func testAnExtraTurn() {
        func turn(_ from: Int, _ to: Int, _ player: String = "a") -> BoardFXShow.Kind? { show(state { $0.turn = from }, state { $0.turn = to; $0.active = player })?.show.kind }
        XCTAssertEqual(turn(5, 6), .extraTurn)
        XCTAssertNil(turn(5, 6, "b"))
        XCTAssertNil(turn(5, 7), "somebody else's turn went by unseen")
        XCTAssertNil(turn(5, 5))
        XCTAssertNil(turn(0, 1), "the game begins")
    }

    func testMoreLandsAreNoNews() {
        var memory = BoardFXShowMemory()
        let ramp = BoardFXShow(kind: .ramp, marks: [], source: "l"), start = Date(timeIntervalSinceReferenceDate: 0)
        XCTAssertNotNil(BoardFXShowReader.admit((ramp, 0), name: "Claim", now: start, speed: .standard, memory: &memory))
        XCTAssertNil(BoardFXShowReader.admit((ramp, 0), name: "Claim", now: start.addingTimeInterval(20), speed: .standard, memory: &memory))
    }

    func testTheTableRocksAndLiesStillAgain() {
        let rock = BoardFXTileMove(batch: .distantPast, from: 0, kind: .rock(weight: 1, way: 1))
        XCTAssertLessThan(rock.pose(at: 0.08).y, -0.1)
        XCTAssertEqual(rock.pose(at: rock.length), .rest)
        XCTAssertEqual(rock.pose(at: -0.01), .rest)
    }

    // MARK: How often

    func testFullOnceThenShortAndNeverTwoAtOnce() throws {
        let scene = BoardFXShow(kind: .red, marks: [.init(target: .card("x"))], source: "s", deed: 0.2), start = Date(timeIntervalSinceReferenceDate: 0)
        var memory = BoardFXShowMemory()
        func play(_ name: String, after seconds: TimeInterval, _ show: BoardFXShow, speed: GameSpeed = .standard) -> BoardFXShow? {
            BoardFXShowReader.admit((show, 0), name: name, now: start.addingTimeInterval(seconds), speed: speed, memory: &memory)?.show
        }
        XCTAssertEqual(play("Blaze", after: 0, scene)?.short, false)
        XCTAssertNil(play("Storm", after: 0.5, scene), "one at a time")
        XCTAssertEqual(play("Storm", after: 2, scene)?.short, true, "too soon for a full one")
        XCTAssertEqual(play("Flood", after: 10, scene)?.short, false)
        XCTAssertEqual(play("Blaze", after: 20, scene)?.short, true, "seen before")
        var fresh = BoardFXShowMemory(seen: ["red|Blaze"])
        let again = try XCTUnwrap(BoardFXShowReader.admit((scene, 1), name: "Blaze", now: start, speed: .standard, memory: &fresh))
        XCTAssertEqual(again.at + again.show.deed, 1 + scene.deed, accuracy: 0.0001, "its deed doesn't move")
        XCTAssertEqual(play("Quake", after: 30, scene, speed: .fast)?.short, true)
        XCTAssertNotNil(play("x", after: 30.1, BoardFXShow(kind: .finale, marks: [], source: "x")), "the last hit always plays")
    }

    func testNothingWaitsForAShow() throws {
        let old = state([card("x"), card("y")], stack: [spell("B")]), new = state([card("x", zone: .graveyard), card("y", zone: .graveyard)])
        let plan = schedule(old, new), found = try XCTUnwrap(BoardFXShowReader.show(from: old, to: new, scheduled: plan))
        let staged = BoardFXScheduler.add(found.show, at: found.at, to: plan, level: .full, id: 99)
        XCTAssertEqual(Array(staged.dropLast()), plan)
        XCTAssertFalse(staged.last!.holdsSmartPass)
        XCTAssertNil(staged.last!.holdsLaterBatchesUntil)
        XCTAssertFalse(staged.last!.isSequential)
    }

    func testANameKeepsOffBothEdgesWhileTheCameraIsNear() {
        for focus in [CGFloat(40), 196, 350] {
            for nearest in [CGFloat(1), 1.12] {
                let wide = (393 - 40) / nearest, middle = BoardFXShow.steady(196.5, wide: wide, width: 393, focus: focus, nearest: nearest)
                let left = focus + (middle - wide / 2 - focus) * nearest, right = focus + (middle + wide / 2 - focus) * nearest
                XCTAssertGreaterThanOrEqual(left, 19.99); XCTAssertLessThanOrEqual(right, 373.01)
            }
        }
        // A short one stays in the middle.
        XCTAssertEqual(BoardFXShow.steady(196.5, wide: 120, width: 393, focus: 350, nearest: 1.12), 196.5, accuracy: 0.01)
    }

    /// A commander's name stands under its card and over the phase, or beside the card with the phone on its side: nothing covers a letter.
    func testACommandersNameIsNeverBehindItsCard() {
        for screen in [CGSize(width: 375, height: 667), CGSize(width: 393, height: 852), CGSize(width: 440, height: 956), CGSize(width: 667, height: 375), CGSize(width: 852, height: 393), CGSize(width: 956, height: 440)] {
            let canvas = ArenaCanvas(screen: screen, look: .ink), stack = canvas.rect(canvas.layout.stack)
            for theirs in [false, true] {
                // The revealed card: a fifth larger, toward the middle and lower.
                let card = theirs ? CGRect(x: stack.midX - stack.width * 1.4, y: stack.midY - stack.height * 0.46, width: stack.width * 1.2, height: stack.height * 1.2) : stack
                let wide = BoardFXShow.nameWidth(screen: screen), letters = min(44, wide * 0.13)
                let spot = BoardFXShow.nameSpot(screen: screen, stack: CGPoint(x: stack.midX, y: stack.midY), card: stack.size, theirs: theirs, tall: letters * 1.4)
                let name = CGRect(x: spot.x - wide / 2, y: spot.y - letters / 2, width: wide, height: letters)
                XCTAssertFalse(name.intersects(card), "\(Int(screen.width)) \(theirs)")
                XCTAssertTrue(CGRect(origin: .zero, size: screen).contains(name), "\(Int(screen.width)) \(theirs)")
                if screen.width < screen.height { XCTAssertLessThanOrEqual(name.maxY, canvas.primary.minY + 4, "\(Int(screen.width)) \(theirs)") }
            }
        }
    }
}
