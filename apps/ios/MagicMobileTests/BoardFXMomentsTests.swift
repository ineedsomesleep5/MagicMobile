import XCTest
@testable import MagicMobile

/// The moments besides casts, hits and deaths (docs/MOTION.md, 3 and 4): what starts each, and when it plays.
final class BoardFXMomentsTests: XCTestCase {
    private typealias Card = BoardFXState.Card

    private func card(_ id: String, _ player: String = "a", name: String? = nil, zone: BoardFXZone = .battlefield, tapped: Bool = false, attachedTo: String? = nil,
                      land: String? = nil, attacking: Bool = false, place: Int = 0) -> Card {
        var card = Card(id: id, playerID: player, zone: zone, name: name ?? id, tint: .green, damage: 0, counters: 0, attacking: attacking, isLand: land != nil)
        card.tapped = tapped
        card.attachedTo = attachedTo
        card.landColors = land.map { [$0] } ?? []
        card.place = place
        return card
    }

    private func spell(_ id: String, by player: String = "a", targets: [String] = [], counters: Bool = false, unless: Bool = false, permanent: Bool = false,
                       shuffles: Bool = false) -> BoardFXState.StackItem {
        BoardFXState.StackItem(id: id, name: id, controllerID: player, tint: .blue, sourceID: "card-" + id, targets: targets, counters: counters, leavesAWayOut: unless,
                               shuffles: shuffles, isPermanentSpell: permanent)
    }

    private func state(_ cards: [Card] = [], stack: [BoardFXState.StackItem] = [], hands: [String: Int] = ["a": 4, "b": 4], libraries: [String: Int] = ["a": 60, "b": 60],
                       lives: [String: Int] = ["a": 40, "b": 40], step: String = "main", _ change: (inout BoardFXState.Table) -> Void = { _ in }) -> BoardFXState {
        var state = BoardFXState(gameID: "g", step: step, lives: lives, cards: Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) }), stack: stack)
        state.hands = hands
        state.libraries = libraries
        state.table.active = "a"
        change(&state.table)
        return state
    }

    private func moments(_ old: BoardFXState, _ new: BoardFXState) -> [BoardFXMoment] {
        BoardFXMomentReader.moments(from: old, to: new, events: BoardEventDiffer.events(from: old, to: new))
    }

    private func plan(_ old: BoardFXState, _ new: BoardFXState, level: BoardFXLevel = .full, hold: TimeInterval = 0) -> (main: [ScheduledBoardFX], beside: [ScheduledBoardFX]) {
        let events = BoardEventDiffer.events(from: old, to: new), context = BoardFXContext(from: old, to: new, events: events)
        let main = BoardFXScheduler.schedule(context.adding(to: events), level: level, hold: hold, pace: .arena, viewerID: "a", context: context)
        return (main, BoardFXScheduler.place(moments(old, new), beside: main, level: level, firstID: main.count, hold: hold))
    }

    // MARK: Turns and tapping

    func testATurnPasses() {
        XCTAssertEqual(moments(state(), state { $0.active = "b" }), [.turn("b")])
        XCTAssertEqual(moments(state(), state()), [])
    }

    func testARowUntapsAsOneWaveInTheOrderItStands() {
        let old = state([card("x", tapped: true, place: 2), card("y", tapped: true, place: 0), card("z", place: 1), card("o", "b", tapped: true)])
        let new = state([card("x", place: 2), card("y", place: 0), card("z", place: 1), card("o", "b", tapped: true)])
        XCTAssertEqual(moments(old, new), [.untapped(playerID: "a", cards: ["y", "x"])])
        XCTAssertEqual(BoardFXWave.delay(0), 0)
        XCTAssertLessThanOrEqual(BoardFXWave.length(40), 0.6, "however many, it is over soon")
        XCTAssertGreaterThan(BoardFXWave.delay(3), BoardFXWave.delay(2))
    }

    func testOnlyCardsThatUntapTogetherWaitForEachOther() {
        let row = BoardFXUntapMemory()
        XCTAssertEqual(row.places([("a", true), ("b", true), ("c", true)]), [:])
        XCTAssertEqual(row.places([("a", true), ("b", false), ("c", true)]), [:], "one alone stands up at once")
        XCTAssertEqual(row.places([("a", false), ("b", false), ("c", false)]), ["a": 0, "c": 1])
        XCTAssertEqual(row.places([("a", false), ("b", false), ("c", false)]), ["a": 0, "c": 1], "drawn again it is the same wave")
        XCTAssertEqual(row.places([("a", true), ("b", false), ("c", false)]), [:])
    }

    func testManaGoesToThePoolOrToWhatItPaysFor() {
        let old = state([card("f", land: "G"), card("m", land: "R", place: 1)])
        let tapped = [card("f", tapped: true, land: "G"), card("m", tapped: true, land: "R", place: 1)]
        XCTAssertEqual(moments(old, state(tapped) { $0.mana = ["a": ["G": 1, "R": 1]] }),
                       [.mana(playerID: "a", sources: [.init(card: "f", color: "G"), .init(card: "m", color: "R")], toStack: false)])
        XCTAssertEqual(moments(old, state(tapped, stack: [spell("bolt")])),
                       [.mana(playerID: "a", sources: [.init(card: "f", color: "G"), .init(card: "m", color: "R")], toStack: true)])
        XCTAssertEqual(moments(old, state(tapped)), [], "tapped for something the snapshot doesn't say")
        XCTAssertEqual(moments(old, state(tapped, stack: [spell("bolt", by: "b")])), [], "not for the other player's spell")
    }

    func testAnAttackerThatTapsMakesNoMana() {
        let old = state([card("bear")]), new = state([card("bear", tapped: true, attacking: true)], stack: [spell("trigger")])
        XCTAssertEqual(moments(old, new), [])
    }

    // MARK: The stack

    func testACounteredSpell() {
        let old = state(stack: [spell("counterspell", by: "b", targets: ["titan"], counters: true), spell("titan", permanent: true)])
        let found = moments(old, state([card("card-titan", name: "titan", zone: .graveyard), card("card-counterspell", "b", name: "counterspell", zone: .graveyard)]))
        XCTAssertEqual(found.first, .countered(stackID: "titan", controllerID: "a", tint: .blue))
        XCTAssertEqual(found.dropFirst().map { $0 }, [.moved(playerID: "b", cards: ["card-counterspell"], from: .stack, to: .graveyard, count: 1)],
                       "the countered card's way is the countering itself")
    }

    func testASpellThatResolvesIsNotCalledCountered() {
        let twin = spell("twincast", by: "b", targets: ["bolt"]), bolt = spell("bolt")
        XCTAssertFalse(moments(state(stack: [twin, bolt]), state()).contains { if case .countered = $0 { return true }; return false }, "a copy counters nothing")
        let leak = spell("mana leak", by: "b", targets: ["bolt"], counters: true, unless: true)
        XCTAssertFalse(moments(state(stack: [leak, bolt]), state()).contains { if case .countered = $0 { return true }; return false }, "they may have paid")
        let bear = spell("bear", permanent: true), leakBear = spell("mana leak", by: "b", targets: ["bear"], counters: true, unless: true)
        XCTAssertFalse(moments(state(stack: [leakBear, bear]), state([card("card-bear", name: "bear")])).contains { if case .countered = $0 { return true }; return false })
        XCTAssertTrue(moments(state(stack: [leakBear, bear]), state()).contains { if case .countered = $0 { return true }; return false })
    }

    // MARK: Piles

    func testDiscardMillAndWhatCannotBeTold() {
        let old = state(), thrown = [card("x", "b", zone: .graveyard), card("y", "b", zone: .graveyard, place: 1)]
        XCTAssertEqual(moments(old, state(thrown, hands: ["a": 4, "b": 2])), [.moved(playerID: "b", cards: ["x", "y"], from: .hand, to: .graveyard, count: 2)])
        XCTAssertEqual(moments(old, state(thrown, libraries: ["a": 60, "b": 58])), [.moved(playerID: "b", cards: ["x", "y"], from: .library, to: .graveyard, count: 2)])
        XCTAssertEqual(moments(old, state(thrown, hands: ["a": 4, "b": 3], libraries: ["a": 60, "b": 59])), [], "one of each: nobody can say which")
    }

    func testABigMillShowsAFewAndCountsAll() {
        let milled = (0..<12).map { card("m\($0)", zone: .graveyard, place: $0) }
        guard case let .moved(_, cards, .library, .graveyard, count)? = moments(state(), state(milled, libraries: ["a": 48, "b": 60])).first else { return XCTFail("a mill") }
        XCTAssertEqual(cards, ["m7", "m8", "m9", "m10", "m11"])
        XCTAssertEqual(count, 12)
        XCTAssertLessThanOrEqual(BoardFXMoment.moved(playerID: "a", cards: cards, from: .library, to: .graveyard, count: 12).duration, 0.6001)
    }

    func testYourOwnDiscardIsKnownByItsCard() {
        let old = state([card("h", zone: .hand)]), new = state([card("h", zone: .exile)], hands: ["a": 3, "b": 4])
        XCTAssertEqual(moments(old, new), [.moved(playerID: "a", cards: ["h"], from: .hand, to: .exile, count: 1)])
    }

    func testACreatureThatDiesHasItsBurningAndNothingElse() {
        XCTAssertEqual(moments(state([card("bear")]), state([card("bear", zone: .graveyard)])), [])
        XCTAssertEqual(moments(state([card("bear")]), state([card("new-id", name: "bear", zone: .graveyard)])), [])
    }

    func testACommanderGoesHomeFromTheGraveyard() {
        let old = state([card("atraxa", zone: .graveyard)]), new = state([card("atraxa", zone: .command)])
        XCTAssertEqual(moments(old, new), [.moved(playerID: "a", cards: ["atraxa"], from: .graveyard, to: .command, count: 1)])
    }

    func testACardTakenBackFromAPileIsTold() {
        let old = state([card("g", "b", zone: .graveyard)]), new = state(hands: ["a": 4, "b": 5])
        XCTAssertEqual(moments(old, new), [.moved(playerID: "b", cards: ["g"], from: .graveyard, to: .hand, count: 1)])
    }

    func testAShuffleIsReadFromWhatResolved() {
        let old = state(stack: [spell("cultivate", shuffles: true)])
        XCTAssertTrue(moments(old, state(libraries: ["a": 58, "b": 60])).contains(.shuffled("a")))
        XCTAssertTrue(moments(old, state(libraries: ["a": 60, "b": 59])).contains(.shuffled("b")), "theirs was searched")
        XCTAssertFalse(moments(state(stack: [spell("bolt")]), state(libraries: ["a": 59, "b": 60])).contains(.shuffled("a")))
    }

    // MARK: On the table

    func testAnAuraTakesHoldAndAnEquipmentMoves() {
        let bears = [card("x"), card("y")]
        XCTAssertEqual(moments(state(bears), state(bears + [card("aura", attachedTo: "x")])), [.attached(cardID: "aura", host: "x", tint: .green, flies: false)])
        XCTAssertEqual(moments(state(bears + [card("sword", attachedTo: "x")]), state(bears + [card("sword", attachedTo: "y")])),
                       [.attached(cardID: "sword", host: "y", tint: .green, flies: true)])
        XCTAssertEqual(moments(state(bears + [card("sword", attachedTo: "x")]), state(bears + [card("sword")])), [], "falling off is no grip")
    }

    func testAnAuraClosesAroundItsHostWhenItLands() {
        let (main, beside) = plan(state([card("x")]), state([card("x"), card("aura", attachedTo: "x")]))
        XCTAssertEqual(beside.first!.delay, main.first { if case .enteredBattlefield("aura", _, _, _, _) = $0.event { return true }; return false }!.landing, accuracy: 0.001)
    }

    func testCommanderDamageAndPoisonAddUp() {
        let old = state { $0.commanderDamage = ["b": ["edgar": 4]]; $0.commanderNames = ["edgar": "Edgar Markov"]; $0.poison = ["a": 2, "b": 0] }
        let new = state { $0.commanderDamage = ["b": ["edgar": 11]]; $0.commanderNames = ["edgar": "Edgar Markov"]; $0.poison = ["a": 5, "b": 0] }
        XCTAssertEqual(moments(old, new), [.commanderDamage(playerID: "b", commander: "Edgar Markov", amount: 7, total: 11), .poisoned(playerID: "a", amount: 3, total: 5)])
    }

    // MARK: The end

    func testAPlayerGoesOutWhenTheHitLands() {
        let defenders = ["t": "b"]
        func board(_ step: String, _ lives: [String: Int], _ change: @escaping (inout BoardFXState.Table) -> Void = { _ in }) -> BoardFXState {
            var attacker = card("t", attacking: true)
            attacker.power = 9
            var state = BoardFXState(gameID: "g", step: step, lives: lives, cards: ["t": attacker], defenders: defenders)
            state.table.active = "a"
            change(&state.table)
            return state
        }
        let (main, beside) = plan(board("declare-blockers", ["a": 40, "b": 9]), board("combat-damage", ["a": 40, "b": 0]) { $0.out = ["b"]; $0.over = true })
        let out = beside.first { $0.event == .moment(.knockedOut("b", last: true)) }
        XCTAssertEqual(out?.delay ?? -1, main.first { $0.strike != nil }!.handoff, accuracy: 0.001)
        XCTAssertEqual(out?.duration, 1.6)
    }

    // MARK: Timing

    func testMomentsNeverDelayWhatTheGameWaitsFor() {
        let old = state([card("f", land: "G"), card("bear")], stack: [spell("bolt", targets: ["bear"])])
        let new = state([card("f", tapped: true, land: "G"), card("bear", zone: .graveyard), card("card-bolt", name: "bolt", zone: .graveyard)]) { $0.mana = ["a": ["G": 1]]; $0.active = "b" }
        let (main, beside) = plan(old, new)
        let events = BoardEventDiffer.events(from: old, to: new), context = BoardFXContext(from: old, to: new, events: events)
        XCTAssertEqual(main, BoardFXScheduler.schedule(context.adding(to: events), level: .full, pace: .arena, viewerID: "a", context: context))
        XCTAssertEqual(beside.count, 3)
        XCTAssertTrue(beside.allSatisfy { !$0.holdsSmartPass && $0.holdsLaterBatchesUntil == nil }, "nothing waits for them")
        XCTAssertEqual(Set((main + beside).map(\.id)).count, main.count + beside.count)
    }

    func testUsualMomentsAreShort() {
        let usual: [BoardFXMoment] = [.turn("a"), .untapped(playerID: "a", cards: (0..<30).map(String.init)), .mana(playerID: "a", sources: [], toStack: true),
                                      .countered(stackID: "s", controllerID: nil, tint: .blue), .moved(playerID: "a", cards: ["1", "2", "3", "4", "5"], from: .hand, to: .graveyard, count: 5),
                                      .shuffled("a"), .attached(cardID: "x", host: "y", tint: .red, flies: true)]
        XCTAssertTrue(usual.allSatisfy { $0.duration <= 0.6001 })
    }

    func testReducedKeepsThemStillAndOffKeepsNone() {
        let old = state(), new = state { $0.active = "b" }
        XCTAssertEqual(plan(old, new, level: .reduced).beside.map(\.usesMotion), [false])
        XCTAssertEqual(plan(old, new, level: .off).beside, [])
    }

    func testACardTurnsOverWithoutEverShowingMirrored() {
        XCTAssertTrue(BoardFXTurnOver(0).showsBack)
        XCTAssertEqual(BoardFXTurnOver(0).angle, 0)
        XCTAssertFalse(BoardFXTurnOver(1).showsBack)
        XCTAssertEqual(BoardFXTurnOver(1).angle, 0)
        XCTAssertTrue(stride(from: 0.0, through: 1, by: 0.05).allSatisfy { abs(BoardFXTurnOver($0).angle) <= 90 })
    }

    // MARK: From snapshots

    /// The whole way from two snapshots, as the board takes them in.
    func testTheDirectorPlaysThemAndKeepsTheFaces() throws {
        func snapshot(_ revision: Int, _ zones: String, pool: String, active: String) throws -> GameSnapshot {
            let json = """
            {"id":"g","phase":"main","step":"precombat-main","turn":3,"bridgeRevision":\(revision),"activePlayerId":"\(active)","viewerPlayerId":"human","log":[],
             "players":[{"playerId":"human","life":40,"poison":0,"commanderTax":0,"manaPool":{"W":0,"U":0,"B":0,"R":0,"G":\(pool),"C":0},
              "zones":{"library":[],"hand":[],"exile":[],"command":[],"stack":[],"libraryCount":50,"handCount":3,\(zones)}}]}
            """
            return try JSONDecoder.magicMobile.decode(GameSnapshot.self, from: Data(json.utf8))
        }
        func forest(_ tapped: Bool) -> String { #"{"instanceId":"f","card":{"name":"Forest","typeLine":"Basic Land — Forest","oracleText":""},"tapped":\#(tapped)}"# }
        let now = Date()
        var director = BoardFXDirector()
        director.ingest(try snapshot(1, "\"battlefield\":[\(forest(false))],\"graveyard\":[]", pool: "0", active: "human"), level: .full, now: now, pace: .arena)
        let played = director.ingest(try snapshot(2, "\"battlefield\":[\(forest(true))],\"graveyard\":[]", pool: "1", active: "human"), level: .full, now: now, pace: .arena)
        XCTAssertEqual(played.map(\.event), [.moment(.mana(playerID: "human", sources: [.init(card: "f", color: "G")], toStack: false))])
        XCTAssertNotNil(director.subjects["f"])
        var hearth = BoardFXDirector()
        hearth.ingest(try snapshot(1, "\"battlefield\":[\(forest(false))],\"graveyard\":[]", pool: "0", active: "human"), level: .full, now: now)
        XCTAssertEqual(hearth.ingest(try snapshot(2, "\"battlefield\":[\(forest(true))],\"graveyard\":[]", pool: "1", active: "human"), level: .full, now: now), [],
                       "the Hearth board keeps the effects it had")
    }

    func testADrawnCardIsToldFromOneThatCameBack() {
        let before = ArenaHeldCards(ids: ["a", "b"], library: 60)
        XCTAssertEqual(ArenaHeldCards(ids: ["a", "b", "c"], library: 59).drawn(since: before), ["c"])
        XCTAssertEqual(ArenaHeldCards(ids: ["a", "b", "c"], library: 60).drawn(since: before), [], "returned from the table")
        XCTAssertEqual(ArenaHeldCards(ids: ["a", "b", "c"], library: 59).drawn(since: nil), [])
    }

    func testAPileShowsACardWhenItLands() throws {
        var motion = BoardFXCardMotion()
        let move = BoardFXMoment.moved(playerID: "a", cards: ["x", "y"], from: .hand, to: .graveyard, count: 2)
        motion.add(ActiveBoardFX(scheduled: ScheduledBoardFX(id: 0, event: .moment(move), delay: 0.1, duration: move.duration, usesMotion: true, pace: .arena), start: Date()),
                   viewerID: "a", board: nil)
        XCTAssertEqual(motion.landings["x"]?.until ?? 0, 0.5, accuracy: 0.001)
        XCTAssertEqual(motion.landings["y"]?.until ?? 0, 0.55, accuracy: 0.001)
    }

    func testARowIsCalledToWhatWasReachedFirst() {
        XCTAssertEqual(BoardFXEvent.abilityLine(from: "src", to: .card("x"), tint: .red, boon: false).calls(on: nil), ["x", "src"])
        XCTAssertEqual(BoardFXEvent.combatStrike(attackerID: "t", target: .player("b"), tint: .red).calls(on: nil), ["t"])
        XCTAssertEqual(BoardFXEvent.lifeChanged(playerID: "a", delta: -1).calls(on: nil), [])
        let cast = BoardFXEvent.spellCast(stackID: "murder", name: "Murder", controllerID: "a", tint: .black, weight: .spell)
        XCTAssertEqual(cast.calls(on: state(stack: [spell("murder", targets: ["far"])])), ["far"], "its target, while it is still there")
    }

    /// A look's portrait says "Out" and turns red with the hit, not with the update that brought it.
    func testLifeStaysUntilTheHitLands() {
        let start = Date(timeIntervalSince1970: 1_000)
        let count = BoardFXLifeCount(batch: start, before: 6, after: 0, strikes: [(at: 0.3, damage: 6)], settles: 0.5)
        func shown(_ t: TimeInterval) -> Int { BoardFXLifeCount.shown([count], total: 0, now: start.addingTimeInterval(t)) { $0 } }
        XCTAssertEqual([shown(0), shown(0.29), shown(0.31), shown(1)], [6, 6, 0, 0])
    }
}
