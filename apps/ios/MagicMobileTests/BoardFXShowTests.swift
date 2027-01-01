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
        let kinds: [BoardFXShow.Kind] = [.white, .blue, .black, .red, .green, .commander("X"), .arrival, .crush, .finale]
        for kind in kinds {
            let show = BoardFXShow(kind: kind, marks: [.init(target: .card("x"))], source: "s", deed: 0.2)
            for t in [-0.1, 0, show.length, show.length + 1] {
                XCTAssertEqual(show.camera(at: t), 1, accuracy: 0.0001)
                XCTAssertEqual(show.dim(at: t), 0, accuracy: 0.0001)
                XCTAssertNil(show.bend(at: t))
            }
            for step in 0...100 {
                let t = show.length * Double(step) / 100
                XCTAssertLessThanOrEqual(show.dim(at: t), 0.65)
                XCTAssertLessThanOrEqual(show.camera(at: t), 1.2)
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
        XCTAssertEqual(BoardFXShow.letters(6, at: 0).standing, 0)
        XCTAssertEqual(BoardFXShow.letters(6, at: 0.101).standing, 1)
        for count in [1, 6, 24, 40] {
            XCTAssertEqual(BoardFXShow.letters(count, at: 0.95).standing, count)
            XCTAssertEqual(BoardFXShow.letters(count, at: 0.95).newest, 1)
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
}
