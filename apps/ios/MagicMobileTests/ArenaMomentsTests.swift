import XCTest
@testable import MagicMobile

/// The Arena board's cast plate and the opponent's action strip (ArenaMomentsModel.swift), as the web board's Moments.tsx
/// and its tests in apps/web/test/arenaWorld.test.ts.
final class ArenaMomentsTests: XCTestCase {
    private func player(_ id: String, _ name: String?, out: Bool = false) -> PlayerGameState {
        var player = PlayerGameState(playerId: id, displayName: name, life: 40, poison: 0, commanderTax: 0, manaPool: nil,
                                     zones: PlayerZones(library: [], hand: [], battlefield: [], graveyard: [], exile: [], command: [], stack: []),
                                     commanderDamage: nil)
        if out { player.hasLeft = true }
        return player
    }

    private func snapshot(players: [PlayerGameState], priority: String?, waitingOn: String? = nil,
                          log: [GameLogEntry] = []) -> GameSnapshot {
        GameSnapshot(id: "match", source: "xmage-ondevice", activePlayerId: "ai", phase: "main", step: nil, turn: 3,
                     priorityPlayerId: priority, waitingOnPlayerId: waitingOn, promptText: nil, players: players, log: log,
                     legalActions: nil, choicePrompt: nil, promptEnvelope: nil, promptEnvelopeV2: nil,
                     startupOpeningPrompts: nil, xmage: nil, engineHealth: nil, bridgeRevision: 1,
                     xmageCycle: nil, pendingStatus: nil, manaPayment: nil, gameStatus: nil,
                     winnerPlayerIds: nil, endReason: nil, viewerPlayerId: "me")
    }

    // MARK: Time to read

    private func table(turn: Int = 3, stack: [XmageStackObject] = [], active: String = "ai", attackers: [String] = [], defender: String = "me", blockers: [String] = []) -> GameSnapshot {
        func card(_ id: String) -> ZoneCard {
            ZoneCard(instanceId: id, card: CardIdentity(name: id, typeLine: "Creature", oracleText: nil), tapped: nil, summoningSickness: nil, cardIcons: nil, counters: nil, power: 2, toughness: 2,
                     isCreaturePermanent: true, damage: nil, isAttacking: nil, blocking: nil, attachedToInstanceId: nil)
        }
        let combat = attackers.isEmpty ? [] : [XmageCombatGroup(defenderId: defender, defenderName: defender, defenderKind: nil, blocked: !blockers.isEmpty, attackers: attackers.map(card), blockers: blockers.map(card))]
        let xmage = XmageMobileSnapshot(schemaVersion: 1, gameId: "match", bridgeRevision: 1, xmageCycle: nil, callbackCoverage: [], stack: stack, combat: combat,
                                        players: [], exileZones: [], revealed: [], lookedAt: [], companion: [], playableObjects: [], panels: XmagePanels(stack: false, command: true, graveyard: true, exile: true, revealed: false,
                                                            lookedAt: false, search: false))
        return GameSnapshot(id: "match", source: "xmage-ondevice", activePlayerId: active, phase: "main", step: nil, turn: turn,
                            priorityPlayerId: "me", waitingOnPlayerId: nil, promptText: nil, players: [player("me", "Me"), player("ai", "AI 1")], log: [],
                            legalActions: nil, choicePrompt: nil, promptEnvelope: nil, promptEnvelopeV2: nil,
                            startupOpeningPrompts: nil, xmage: xmage, engineHealth: nil, bridgeRevision: 1,
                            xmageCycle: nil, pendingStatus: nil, manaPayment: nil, gameStatus: nil,
                            winnerPlayerIds: nil, endReason: nil, viewerPlayerId: "me")
    }

    private func stacked(_ id: String, _ source: String, _ text: String, by controller: String, type: String = "ABILITY", at targets: [String]? = nil) -> XmageStackObject {
        XmageStackObject(id: id, objectId: id, objectType: type, name: source, rulesText: text, sourceInstanceId: nil, sourceName: source, sourceZone: nil, sourceCard: nil,
                         sourceCardUnavailableReason: nil, controllerId: controller, controllerXmageId: nil, targetIds: targets, paid: true)
    }

    /// Caleb, 2027-01-01: "make sure the timing for reacting to things on the stack … you have enough time to know what's going on".
    func testWhatAnOpponentDoesStandsLongEnoughToRead() {
        let now = Date(timeIntervalSince1970: 9_000), rhystic = "Whenever an opponent casts a spell, you may draw a card unless that player pays {1}."
        func wait(_ reading: inout BoardReading, _ snapshot: GameSnapshot, at: TimeInterval = 0, _ speed: GameSpeed = .standard) -> TimeInterval {
            reading.note(snapshot, now: now.addingTimeInterval(at), speed: speed)?.timeIntervalSince(now.addingTimeInterval(at)) ?? 0
        }
        var reading = BoardReading()
        XCTAssertEqual(wait(&reading, table(stack: [stacked("old", "Sol Ring", "", by: "ai", type: "SPELL")])), 0, "A game opened in the middle has no news")
        // A trigger used to resolve without a pause.
        XCTAssertEqual(wait(&reading, table(stack: [stacked("1", "Rhystic Study", rhystic, by: "ai")]), at: 10), BoardReading.ability(words: 16, yours: false), accuracy: 0.001)
        XCTAssertEqual(wait(&reading, table(stack: [stacked("1", "Rhystic Study", rhystic, by: "ai")]), at: 10.4), BoardReading.ability(words: 16, yours: false) - 0.4, accuracy: 0.001, "The same object isn't read twice")
        XCTAssertEqual(wait(&reading, table(stack: [stacked("2", "Rhystic Study", rhystic, by: "ai")]), at: 20), BoardReading.again, accuracy: 0.001, "Read a moment ago")
        XCTAssertEqual(wait(&reading, table(turn: 4, stack: [stacked("3", "Rhystic Study", rhystic, by: "ai")]), at: 30), BoardReading.ability(words: 16, yours: false), accuracy: 0.001)
        // Spells by their length, between bounds, and by the chosen speed.
        XCTAssertEqual(wait(&reading, table(turn: 4, stack: [stacked("4", "Swords to Plowshares", "Exile target creature.", by: "ai", type: "SPELL")]), at: 40), 1.6, accuracy: 0.001)
        XCTAssertEqual(wait(&reading, table(turn: 4, stack: [stacked("5", "Long", Array(repeating: "word", count: 80).joined(separator: " "), by: "ai", type: "SPELL")]), at: 50), 2.8, accuracy: 0.001)
        XCTAssertEqual(wait(&reading, table(turn: 4, stack: [stacked("6", "Long", Array(repeating: "word", count: 80).joined(separator: " "), by: "ai", type: "SPELL")]), at: 60, .fast), 1.4, accuracy: 0.001)
        XCTAssertEqual(wait(&reading, table(turn: 4, stack: [stacked("6b", "Murder", "Destroy target creature.", by: "ai", type: "SPELL", at: ["bear"])]), at: 65), 1.6 + BoardReading.aim, accuracy: 0.001, "What it points at is seen too")
        XCTAssertLessThan((2.8 + BoardReading.aim) * GameSpeed.relaxed.scale, BoardPresentationHold.maximumWait)
        // Your own spell waits for nothing, your own trigger a moment, and only once.
        XCTAssertEqual(wait(&reading, table(turn: 4, stack: [stacked("7", "Opt", "Scry 1. Draw a card.", by: "me", type: "SPELL")]), at: 70), 0)
        XCTAssertEqual(wait(&reading, table(turn: 4, stack: [stacked("8", "Soul Warden", "You gain 1 life.", by: "me")]), at: 80), 0.6, accuracy: 0.001)
        XCTAssertEqual(wait(&reading, table(turn: 4, stack: [stacked("9", "Soul Warden", "You gain 1 life.", by: "me")]), at: 90), 0)
    }

    func testAnAttackAndItsBlocksAreSeenBeforeTheHits() {
        let now = Date(timeIntervalSince1970: 9_000)
        var reading = BoardReading()
        _ = reading.note(table(), now: now, speed: .standard)
        XCTAssertEqual(reading.note(table(attackers: ["a", "b"]), now: now, speed: .standard)?.timeIntervalSince(now) ?? 0, 1.1, accuracy: 0.001)
        XCTAssertNil(reading.note(table(attackers: ["a", "b"]), now: now.addingTimeInterval(5), speed: .standard), "Once")
        XCTAssertEqual(reading.note(table(attackers: ["a", "b"], blockers: ["c"]), now: now.addingTimeInterval(6), speed: .standard)?.timeIntervalSince(now) ?? 0, 6.9, accuracy: 0.001)
        var mine = BoardReading()
        _ = mine.note(table(active: "me"), now: now, speed: .standard)
        XCTAssertNil(mine.note(table(active: "me", attackers: ["a"], defender: "ai"), now: now, speed: .standard), "Your own attack you know")
    }

    private func object(_ name: String, controller: String?, type: String = "SPELL", source: String? = nil) -> XmageStackObject {
        XmageStackObject(id: "stack-1", objectId: "stack-1", objectType: type, name: name, rulesText: nil, sourceInstanceId: nil,
                         sourceName: source, sourceZone: nil, sourceCard: nil, sourceCardUnavailableReason: nil,
                         controllerId: controller, controllerXmageId: nil, targetIds: nil, paid: true)
    }

    private func entry(_ id: String, _ message: String) -> GameLogEntry { GameLogEntry(id: id, message: message, createdAt: nil) }

    // MARK: Cast plate

    func testOpponentsSpellWaitsOnYourCall() {
        let table = snapshot(players: [player("me", "Caleb"), player("ai", "AI 1")], priority: "me")
        let plan = ArenaCastPlatePlan(top: object("Lightning Bolt", controller: "ai"), ability: false, snapshot: table)
        XCTAssertEqual(plan.caster, "AI 1")
        XCTAssertFalse(plan.mine)
        XCTAssertEqual(plan.kind, "Casting")
        XCTAssertEqual(plan.name, "Lightning Bolt")
        XCTAssertEqual(plan.seats.map(\.name), ["You", "AI 1"])
        XCTAssertEqual(plan.seats.map(\.standing), [.yourCall, .passed])
        XCTAssertTrue(plan.seats[0].standing.holds)
        XCTAssertEqual(plan.accessibilityLabel, "AI 1 cast Lightning Bolt. You, Your call; AI 1, Passed")
    }

    func testYourSpellWhileTheOpponentThinks() {
        let table = snapshot(players: [player("me", "Caleb"), player("ai", "AI 1")], priority: "ai")
        let plan = ArenaCastPlatePlan(top: object("Counterspell", controller: "me"), ability: false, snapshot: table)
        XCTAssertEqual(plan.caster, "You")
        XCTAssertTrue(plan.mine)
        XCTAssertEqual(plan.seats.map(\.standing), [.passed, .thinking])
        XCTAssertEqual(plan.seats[1].standing.label, "Thinking…")
    }

    func testAbilityIsNamedForItsSourceAndAQuestionCountsAsTheCall() {
        // XMage often names an ability just "Ability"; nobody holds priority while the game waits on your answer.
        let table = snapshot(players: [player("me", "Caleb"), player("ai", "AI 1"), player("gone", "AI 2", out: true)],
                             priority: nil, waitingOn: "me")
        let plan = ArenaCastPlatePlan(top: object("Ability", controller: "ai", type: "ACTIVATED_ABILITY", source: "Prodigal Pyromancer"),
                                      ability: true, snapshot: table)
        XCTAssertEqual(plan.kind, "Ability")
        XCTAssertEqual(plan.name, "Prodigal Pyromancer")
        XCTAssertEqual(plan.seats.map(\.id), ["me", "ai"], "players out of the game are left off")
        XCTAssertEqual(plan.seats.map(\.standing), [.yourCall, .passed])
    }

    func testMultiplayerOthersWaitAndUnnamedCasterIsOpponent() {
        let table = snapshot(players: [player("me", "Caleb"), player("a", nil), player("b", "Meren")], priority: "b")
        let plan = ArenaCastPlatePlan(top: object("", controller: "a"), ability: false, snapshot: table)
        XCTAssertEqual(plan.caster, "Opponent")
        XCTAssertEqual(plan.name, "Stack object")
        XCTAssertEqual(plan.seats.map(\.standing), [.waiting, .passed, .thinking])
    }

    // MARK: Action strip

    func testShortensTheEnginesLines() {
        XCTAssertEqual(ArenaActionStripPlan.shortened("AI 1 casts Mana Vault from hand"), "AI 1 casts Mana Vault")
        XCTAssertNil(ArenaActionStripPlan.shortened("AI 1 puts Mana Vault from stack onto the Battlefield"))
        XCTAssertNil(ArenaActionStripPlan.shortened("Attacker: Kinnan, Bonder Prodigy (2/2) unblocked"))
        XCTAssertEqual(ArenaActionStripPlan.shortened("AI 1 activates: search your library for a Forest or Island card, put it onto "
                                                      + "the battlefield, then shuffle. from Misty Rainforest"),
                       "AI 1 activates Misty Rainforest")
        XCTAssertEqual(ArenaActionStripPlan.shortened("Kinnan, Bonder Prodigy did 2 combat damage to Caleb during the game.", viewerName: "Caleb"),
                       "Kinnan, Bonder Prodigy did 2 combat damage to you")
        // Only the viewer's whole name turns into "you".
        XCTAssertEqual(ArenaActionStripPlan.shortened("Bolt deals 3 damage to Calebson", viewerName: "Caleb"), "Bolt deals 3 damage to Calebson")
    }

    func testKeepsOutTurnsSmartPassAndYourOwnLines() {
        XCTAssertNil(ArenaActionStripPlan.text(for: entry("t", "TURN 4 for AI 1 (40 - 38)"), viewerName: "Caleb"))
        XCTAssertNil(ArenaActionStripPlan.text(for: entry("local:auto-pass:3", "Auto-passed: Upkeep · Draw"), viewerName: "Caleb"))
        XCTAssertNil(ArenaActionStripPlan.text(for: entry("c", "<font color='#20B2AA'>Caleb</font> casts Opt"), viewerName: "Caleb"))
        XCTAssertNil(ArenaActionStripPlan.text(for: entry("c2", "Caleb's Llanowar Elves died"), viewerName: "Caleb"))
        // A name that merely starts with yours is someone else.
        XCTAssertEqual(ArenaActionStripPlan.text(for: entry("y", "Calebson casts Opt"), viewerName: "Caleb"), "Calebson casts Opt")
        // Markup and XMage's object-ID suffixes are read away.
        XCTAssertEqual(ArenaActionStripPlan.text(for: entry("p", "<font color='#20B2AA'>AI 1</font> plays <font color='#B0C4DE'>Forest</font> [3c1]"),
                                                 viewerName: "Caleb"),
                       "AI 1 plays Forest")
    }

    func testNewestNewLineOnly() {
        var log = [entry("1", "TURN 3 for AI 1 (40 - 40)"), entry("2", "AI 1 plays Forest")]
        // The first look at a game shows nothing: joining or resuming, nothing just happened.
        XCTAssertNil(ArenaActionStripPlan.newest(in: log, after: nil, viewerName: "Caleb"))
        XCTAssertNil(ArenaActionStripPlan.newest(in: log, after: "2", viewerName: "Caleb"))
        // A cast and its permanent landing in one update: the landing only repeats the cast, so the cast shows.
        log += [entry("3", "AI 1 casts Llanowar Elves from hand"), entry("4", "AI 1 puts Llanowar Elves from stack onto the Battlefield")]
        XCTAssertEqual(ArenaActionStripPlan.newest(in: log, after: "2", viewerName: "Caleb"),
                       .init(entryID: "3", text: "AI 1 casts Llanowar Elves"))
        // Your own action after theirs: still nothing new of theirs.
        log.append(entry("5", "Caleb casts Opt"))
        XCTAssertNil(ArenaActionStripPlan.newest(in: log, after: "4", viewerName: "Caleb"))
        // A log replaced under the board (a resumed game) starts over silently.
        XCTAssertNil(ArenaActionStripPlan.newest(in: [entry("x", "AI 1 casts Opt")], after: "5", viewerName: "Caleb"))
    }
}
