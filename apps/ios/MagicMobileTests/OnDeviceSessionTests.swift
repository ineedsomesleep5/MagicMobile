import XCTest
import MagicMobileOnDevice
@testable import MagicMobile

final class OnDeviceSessionTests: XCTestCase {
    @MainActor
    func testManualTapWaitsForPollAndNeverRetargetsChangedPrompt() async throws {
        for changed in [false, true] {
            let poll = try fixture("2p-priority")
            let transport = SessionFixtureTransport(poll: poll.raw)
            let session = OnDeviceSession()
            try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                     seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true, close: {})
            let action = try XCTUnwrap(session.snapshot?.legalActions?.first(where: { $0.type == "pass_priority" }))
            if changed {
                var next = poll.raw.object!; var prompt = next["prompt"]!.object!
                prompt["promptId"] = .string("replacement-priority")
                prompt["revision"] = .integer(poll.prompt!.revision + 1)
                next["prompt"] = .object(prompt); next["revision"] = .integer(poll.revision + 1)
                await transport.replacePoll(.object(next))
            }
            session.endTurn()
            let gate = await transport.suspendNextPoll()
            let refresh = Task { try await session.refresh() }
            await gate.waitUntilEntered()
            let send = Task { try await session.send(action: action) }
            // Bounded wait lets the manual task reach its suspended-poll barrier.
            for _ in 0..<100 {
                if session.isWorking { break }
                try await Task.sleep(for: .milliseconds(5))
            }
            XCTAssertTrue(session.isWorking, "Manual tap must wait, not reject an in-flight poll")
            XCTAssertFalse(session.isAutoPassing)
            let before = await transport.responses()
            XCTAssertTrue(before.isEmpty)
            await gate.release()
            try await refresh.value
            do {
                try await send.value
                if changed { XCTFail("Retargeted changed prompt") }
            } catch {
                if !changed { XCTFail("Valid manual tap rejected: \(error)") }
            }
            let sent = await transport.responses()
            XCTAssertEqual(sent.count, changed ? 0 : 1)
            if !changed {
                XCTAssertEqual(sent.first?["command"]?["promptId"]?.string, poll.prompt?.id)
                XCTAssertEqual(sent.first?["command"]?["promptRevision"]?.integer, poll.prompt?.revision)
            }
            let overlap = await transport.maximumConcurrentRequests()
            XCTAssertEqual(overlap, 1)
            XCTAssertFalse(session.isWorking)
            try await session.close()
        }
    }

    /// A land with two mana abilities: the player picks one in the app, XMage then asks
    /// "which ability", and the session answers with the same ability ID without showing it.
    @MainActor
    func testChosenAbilityAnswersXMageFollowUpOnceWithTheSameID() async throws {
        for offered in [true, false] {
            let poll = try fixture("2p-priority")
            var raw = try XCTUnwrap(poll.raw.object)
            var root = try XCTUnwrap(poll.snapshot?.object)
            var view = try XCTUnwrap(root["gameView"]?.object)
            let source = try XCTUnwrap(view["canPlayObjects"]?["objects"]?.object?.keys.sorted().first)
            let colorless = UUID().uuidString, green = UUID().uuidString
            view["canPlayObjects"] = .object(["objects": .object([source: .object([
                "basicManaAbilities": .array([.object(["id": .string(colorless), "value": .string("{T}: Add {C}."), "manaAbility": .bool(true)])]),
                "other": .array([.object(["id": .string(green), "value": .string("{T}: Add {G}. Spend this mana only to cast a crea..."),
                                          "manaAbility": .bool(true)])])])])])
            root["gameView"] = .object(view); raw["snapshot"] = .object(root)
            let transport = SessionFixtureTransport(poll: .object(raw))
            // After the activation, XMage asks which ability; after that answer, priority returns.
            var ask = raw
            let candidates: [MagicMobileOnDevice.JSONValue] = [
                .object(["id": .string(colorless), "label": .string("{T}: Add {C}."), "sourceId": .string(source)]),
                .object(["id": .string(offered ? green : UUID().uuidString), "label": .string("{T}: Add {G}."), "sourceId": .string(source)]),
            ]
            ask["prompt"] = .object(["kind": .string("CHOOSE_ABILITY"), "promptId": .string("ability-prompt"), "revision": .integer(12),
                                     "responseTypes": .array([.string("uuid")]), "submitted": .bool(false), "min": .integer(1), "max": .integer(1),
                                     "payload": .object(["abilities": .array(candidates), "message": .string("Choose ability")])])
            ask["revision"] = .integer(poll.revision + 1)
            var after = raw
            after["revision"] = .integer(poll.revision + 2)
            after["prompt"] = .null
            await transport.queuePollsAfterResponses([.object(ask), .object(after)])
            let session = OnDeviceSession()
            try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                     seatID: poll.seatID, autoPoll: false, close: {})
            let mana = session.snapshot?.legalActions?.filter { $0.type == "make_mana" && $0.sourceInstanceId == source } ?? []
            XCTAssertEqual(Set(mana.compactMap(\.abilityId)), [colorless, green], "one offer per ability")
            let pick = try XCTUnwrap(mana.first { $0.abilityId == green })
            try await session.send(action: pick)
            for _ in 0..<200 {
                let count = await transport.responses().count
                if (offered && count >= 2) || (!offered && session.snapshot?.promptEnvelopeV2?.abilities != nil) { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            let sent = await transport.responses()
            if offered {
                XCTAssertEqual(sent.count, 2, "activation plus one automatic ability answer")
                XCTAssertEqual(sent.last?["command"]?["promptId"]?.string, "ability-prompt")
                XCTAssertEqual(sent.last?["command"]?["answer"]?["value"]?.string, green)
                XCTAssertNil(session.snapshot?.promptEnvelopeV2?.abilities, "the follow-up never reaches the screen")
            } else {
                XCTAssertEqual(sent.count, 1, "no exact match: the player answers XMage's prompt")
                XCTAssertEqual(session.snapshot?.promptEnvelopeV2?.abilities?.count, 2)
            }
            try await waitUntilIdle(session)
            try await session.close()
        }
    }

    /// An MDFC offers "play land" and "cast". After the player picks the land in the app,
    /// XMage still asks "which ability" and names the land half as the row's source.
    /// The session answers with the same ability ID and the question never reaches the screen.
    @MainActor
    func testMDFCLandChoiceAnswersXMageFollowUpNamingTheHalfCard() async throws {
        let poll = try fixture("2p-priority")
        var raw = try XCTUnwrap(poll.raw.object)
        var root = try XCTUnwrap(poll.snapshot?.object)
        var view = try XCTUnwrap(root["gameView"]?.object)
        let source = try XCTUnwrap(view["canPlayObjects"]?["objects"]?.object?.keys.sorted().first)
        let landAbility = UUID().uuidString, spellAbility = UUID().uuidString
        let landHalf = UUID().uuidString, spellHalf = UUID().uuidString
        view["canPlayObjects"] = .object(["objects": .object([source: .object([
            "basicPlayAbilities": .array([.object(["id": .string(landAbility), "value": .string("Play Old-Growth Grove"), "manaAbility": .bool(false)])]),
            "other": .array([.object(["id": .string(spellAbility), "value": .string("Cast Revitalizing Repast"),
                                      "manaAbility": .bool(false), "spellAbility": .bool(true)])])])])])
        root["gameView"] = .object(view); raw["snapshot"] = .object(root)
        let transport = SessionFixtureTransport(poll: .object(raw))
        var ask = raw
        ask["prompt"] = .object(["kind": .string("CHOOSE_ABILITY"), "promptId": .string("mdfc-prompt"), "revision": .integer(12),
                                 "responseTypes": .array([.string("uuid")]), "submitted": .bool(false), "min": .integer(1), "max": .integer(1),
                                 "payload": .object(["abilities": .array([
                                    .object(["id": .string(spellAbility), "label": .string("Cast Revitalizing Repast"), "sourceId": .string(spellHalf)]),
                                    .object(["id": .string(landAbility), "label": .string("Play Old-Growth Grove"), "sourceId": .string(landHalf)]),
                                 ]), "message": .string("Choose spell or ability to play")])])
        ask["revision"] = .integer(poll.revision + 1)
        var after = raw
        after["revision"] = .integer(poll.revision + 2)
        after["prompt"] = .null
        await transport.queuePollsAfterResponses([.object(ask), .object(after)])
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                 seatID: poll.seatID, autoPoll: false, close: {})
        let offers = session.snapshot?.legalActions?.filter { $0.sourceInstanceId == source } ?? []
        XCTAssertEqual(offers.first { $0.type == "cast_spell" }?.abilityId, spellAbility)
        let land = try XCTUnwrap(offers.first { $0.type == "play_land" })
        XCTAssertEqual(land.abilityId, landAbility)
        try await session.send(action: land)
        for _ in 0..<200 where await transport.responses().count < 2 { try await Task.sleep(for: .milliseconds(10)) }
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 2, "play plus one automatic ability answer")
        XCTAssertEqual(sent.last?["command"]?["promptId"]?.string, "mdfc-prompt")
        XCTAssertEqual(sent.last?["command"]?["answer"]?["value"]?.string, landAbility)
        XCTAssertNil(session.snapshot?.promptEnvelopeV2?.abilities, "the second question never reaches the screen")
        try await waitUntilIdle(session)
        try await session.close()
    }

    @MainActor
    func testCancelledManualWaitReleasesResponseSlotWithoutSending() async throws {
        let poll = try fixture("2p-priority")
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                 seatID: poll.seatID, autoPoll: false, close: {})
        let action = try XCTUnwrap(session.snapshot?.legalActions?.first(where: { $0.type == "pass_priority" }))
        let gate = await transport.suspendNextPoll()
        let refresh = Task { try await session.refresh() }
        await gate.waitUntilEntered()
        let send = Task { try await session.send(action: action) }
        for _ in 0..<100 {
            if session.isWorking { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertTrue(session.isWorking)
        send.cancel()
        do { try await send.value; XCTFail("Cancelled tap sent") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertFalse(session.isWorking)
        let before = await transport.responses()
        XCTAssertTrue(before.isEmpty)
        await gate.release()
        try await refresh.value
        try await session.send(action: action)
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 1)
        let overlap = await transport.maximumConcurrentRequests()
        XCTAssertEqual(overlap, 1)
        try await session.close()
    }

    @MainActor
    func testRetryWaitsForPollAndPreservesExactRequest() async throws {
        for consumed in [false, true] {
            let poll = try fixture()
            let transport = SessionFixtureTransport(poll: poll.raw, responseFailures: [URLError(.timedOut)])
            let session = OnDeviceSession()
            try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                     seatID: poll.seatID, autoPoll: false, close: {})
            let command = GameCommand(type: "answer_yes_no", gameId: poll.matchID, playerId: session.snapshot!.viewerID,
                                      promptId: poll.prompt!.id, messageId: Int(poll.prompt!.revision), confirmed: false)
            do { try await session.send(command, label: "Keep", actionID: "keep"); XCTFail() } catch { }
            if consumed { await transport.consumePrompt() }
            let gate = await transport.suspendNextPoll()
            let refresh = Task { try await session.refresh() }
            await gate.waitUntilEntered()
            let retry = Task { try await session.retryPending() }
            for _ in 0..<100 {
                if session.isWorking { break }
                try await Task.sleep(for: .milliseconds(5))
            }
            XCTAssertTrue(session.isWorking)
            await gate.release()
            try await refresh.value
            do { try await retry.value; if consumed { XCTFail("Retried consumed prompt") } }
            catch { if !consumed { XCTFail("Valid retry rejected: \(error)") } }
            let sent = await transport.responses()
            XCTAssertEqual(sent.count, consumed ? 1 : 2)
            if sent.count == 2 { XCTAssertEqual(sent[0]["command"], sent[1]["command"]) }
            let overlap = await transport.maximumConcurrentRequests()
            XCTAssertEqual(overlap, 1)
            try await session.close()
        }
    }

    @MainActor
    func testAutoPassIsOptInAndStopBeforeSchedulingSendsNothing() async throws {
        let poll = try fixture("2p-priority")
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                 seatID: poll.seatID, autoPoll: false, close: {})
        XCTAssertFalse(session.canEndTurn)
        XCTAssertFalse(session.canEndTurnSkippingResponses)
        XCTAssertFalse(session.canSkipToMyTurn)
        session.endTurnSkippingResponses(); session.skipToMyTurn()
        XCTAssertFalse(session.isAutoPassing)
        session.endTurn()
        XCTAssertFalse(session.isAutoPassing)
        try await session.close()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                 seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true, close: {})
        XCTAssertTrue(session.canEndTurn)
        session.endTurn(); XCTAssertTrue(session.isAutoPassing)
        session.stopAutoPass()
        try await Task.sleep(for: .milliseconds(350))
        let sent = await transport.responses()
        XCTAssertTrue(sent.isEmpty)
        XCTAssertFalse(session.isAutoPassing)
        XCTAssertFalse(session.autoPassStatus.isEmpty)
        try await session.close()
    }

    /// Smart auto-pass: a main phase with lands to play stops at the default stop; without the
    /// stop, or with nothing to play, the seat passes that exact prompt once.
    @MainActor
    func testSmartPassStopsAtPhaseStopsAndPassesRoutinePriorityOnce() async throws {
        let poll = try fixture("2p-priority")
        var bare = poll.raw.object!
        var root = bare["snapshot"]!.object!; var view = root["gameView"]!.object!
        view["canPlayObjects"] = .object(["objects": .object([:])])
        root["gameView"] = .object(view); bare["snapshot"] = .object(root)
        let cases: [(MagicMobileOnDevice.JSONValue, OnDeviceSmartPass.Settings?, Int)] = [
            (poll.raw, nil, 0),
            (.object(bare), .init(enabled: false), 0),
            (poll.raw, .init(), 0),
            (poll.raw, .init(enabled: true, stops: []), 1),
            (.object(bare), .init(), 1)
        ]
        for (raw, settings, expected) in cases {
            let transport = SessionFixtureTransport(poll: raw)
            let session = OnDeviceSession()
            try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                     seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true,
                                     smartPass: settings, close: {})
            if expected > 0 { try await waitForResponses(expected, transport: transport) }
            try await Task.sleep(for: .milliseconds(200))
            try await session.refresh()
            try await waitUntilIdle(session)
            let sent = await transport.responses()
            XCTAssertEqual(sent.count, expected, "\(String(describing: settings))")
            if expected > 0 {
                XCTAssertEqual(sent[0]["command"]?["promptId"]?.string, poll.prompt?.id)
                XCTAssertEqual(sent[0]["command"]?["answer"], EnginePrompt.answer("boolean", .bool(true)))
            }
            try await session.close()
        }
    }

    /// Smart pass lets the board finish an effect it is showing (an opponent's removal spell) before
    /// passing, and passes that same prompt once the effect is over.
    @MainActor
    func testSmartPassWaitsForTheBoardToFinishShowingAnEffect() async throws {
        let poll = try fixture("2p-priority")
        var bare = poll.raw.object!
        var root = bare["snapshot"]!.object!; var view = root["gameView"]!.object!
        view["canPlayObjects"] = .object(["objects": .object([:])])
        root["gameView"] = .object(view); bare["snapshot"] = .object(root)
        let transport = SessionFixtureTransport(poll: .object(bare))
        let session = OnDeviceSession()
        let hold = BoardPresentationHold()
        session.presentationHold = hold
        hold.record(nil, until: Date().addingTimeInterval(0.8))
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                 seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true,
                                 smartPass: .init(), close: {})
        try await Task.sleep(for: .milliseconds(400))
        let early = await transport.responses()
        XCTAssertTrue(early.isEmpty, "no pass while the board is still showing the effect")
        try await waitForResponses(1, transport: transport)
        try await waitUntilIdle(session)
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 1)
        XCTAssertEqual(sent.first?["command"]?["promptId"]?.string, poll.prompt?.id)
        try await session.close()
    }

    /// The engine is usually ready with the next decision well under a tenth of a second after an answer. The board must
    /// show it promptly, and End Turn must not idle between the player's own steps (each used to cost 0.3 s or more).
    @MainActor
    func testTheNextDecisionShowsSoonAfterAnAnswerAndEndTurnDoesNotIdle() async throws {
        let steps = 8
        for endsTurn in [false, true] {
            let poll = try fixture("2p-priority")
            let transport = StepTransport(poll: poll.raw, thinking: 0.06, steps: steps)
            let session = OnDeviceSession()
            try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID,
                                     allowsSeatScopedAutoYield: true, close: {})
            let start = ProcessInfo.processInfo.systemUptime
            if endsTurn {
                session.endTurn()
                for _ in 0..<1000 where await transport.answered() <= steps { try await Task.sleep(for: .milliseconds(5)) }
                let passed = await transport.answered()
                XCTAssertGreaterThan(passed, steps, session.autoPassStatus)
            }
            for step in 1...steps where !endsTurn {
                do {
                    let shown = try XCTUnwrap(session.snapshot), prompt = try XCTUnwrap(shown.promptEnvelopeV2)
                    try await session.send(GameCommand(type: "pass_priority", gameId: poll.matchID, playerId: try XCTUnwrap(shown.viewerPlayerId),
                                                         promptId: prompt.id, messageId: prompt.messageId,
                                                         expectedBridgeRevision: shown.bridgeRevision), label: "Pass", actionID: "pass-\(step)")
                }
                for _ in 0..<400 where session.snapshot?.promptEnvelopeV2?.id != "step-\(step)" || session.isWorking {
                    try await Task.sleep(for: .milliseconds(5))
                }
                XCTAssertEqual(session.snapshot?.promptEnvelopeV2?.id, "step-\(step)")
            }
            let perStep = (ProcessInfo.processInfo.systemUptime - start) / Double(steps)
            print("PACE endTurn=\(endsTurn) perStep=\(Int(perStep * 1000)) ms polls=\(await transport.pollCount())")
            XCTAssertLessThan(perStep, 0.25)
            // The last answer has reached the engine; the session may still be finishing it, and won't close until it has.
            for _ in 0..<400 where session.isWorking { try await Task.sleep(for: .milliseconds(5)) }
            try await session.close()
        }
    }

    /// Full control (long-press Pass): smart pass stops at every priority until it is turned off or the turn ends,
    /// and a pass it makes is noted in the game log.
    @MainActor
    func testFullControlHoldsSmartPassAndPassesAreLogged() async throws {
        let poll = try fixture("2p-priority")
        var bare = poll.raw.object!
        var root = bare["snapshot"]!.object!; var view = root["gameView"]!.object!
        view["canPlayObjects"] = .object(["objects": .object([:])])
        root["gameView"] = .object(view); bare["snapshot"] = .object(root)
        let transport = SessionFixtureTransport(poll: .object(bare))
        let session = OnDeviceSession()
        session.presentationHold = BoardPresentationHold()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                 seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true,
                                 smartPass: .init(), close: {})
        // Before the board-ingest wait ends: the pass not yet sent is called off.
        session.toggleFullControl()
        XCTAssertTrue(session.isFullControl)
        try await Task.sleep(for: .milliseconds(400))
        let held = await transport.responses()
        XCTAssertTrue(held.isEmpty, "full control let smart pass answer")
        session.toggleFullControl()
        XCTAssertFalse(session.isFullControl)
        try await waitForResponses(1, transport: transport)
        try await waitUntilIdle(session)
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 1)
        try await session.refresh()
        XCTAssertTrue(session.snapshot?.log.contains { $0.message.hasPrefix("Auto-passed:") } == true)
        try await session.close()
    }

    /// Regression: Skip tapped while a poll is in flight used to be disabled for that
    /// instant and silently ignored. It now arms and passes once the poll finishes.
    @MainActor
    func testSkipTappedDuringAnInFlightPollStillArmsAndPassesOnce() async throws {
        let poll = try fixture("2p-priority")
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                 seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true, close: {})
        let gate = await transport.suspendNextPoll()
        let refresh = Task { try await session.refresh() }
        await gate.waitUntilEntered()
        XCTAssertTrue(session.canSkipToMyTurn, "availability must not flicker with the poll loop")
        session.skipToMyTurn()
        XCTAssertTrue(session.isAutoPassing)
        let early = await transport.responses()
        XCTAssertTrue(early.isEmpty, "no pass while the poll is still in flight")
        await gate.release()
        try await refresh.value
        try await waitForResponses(1, transport: transport)
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 1)
        XCTAssertEqual(sent[0]["command"]?["promptId"]?.string, poll.prompt?.id)
        let overlap = await transport.maximumConcurrentRequests()
        XCTAssertEqual(overlap, 1)
        session.stopAutoPass()
        try await waitUntilIdle(session)
        try await session.close()
    }

    @MainActor
    func testExplicitSkippingModesUseSameResponseIdentityAndStopAtNextOwnTurn() async throws {
        for untilMyTurn in [false, true] {
            let poll = try fixture("2p-priority")
            let transport = SessionFixtureTransport(poll: poll.raw)
            let session = OnDeviceSession()
            try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                     seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true, close: {})
            XCTAssertTrue(session.canEndTurnSkippingResponses)
            XCTAssertTrue(session.canSkipToMyTurn)
            if untilMyTurn { session.skipToMyTurn() } else { session.endTurnSkippingResponses() }
            try await waitForResponses(1, transport: transport)
            try await waitUntilIdle(session)
            let sent = await transport.responses()
            XCTAssertEqual(sent.count, 1)
            XCTAssertEqual(sent[0]["command"]?["promptId"]?.string, poll.prompt?.id)
            XCTAssertEqual(sent[0]["command"]?["promptRevision"]?.integer, poll.prompt?.revision)
            XCTAssertEqual(sent[0]["command"]?["answer"], EnginePrompt.answer("boolean", .bool(true)))
            var next = poll.raw.object!
            var root = next["snapshot"]!.object!; var view = root["gameView"]!.object!
            view["turn"] = .integer(view["turn"]!.integer! + 1)
            root["gameView"] = .object(view); next["snapshot"] = .object(root)
            next["revision"] = .integer(poll.revision + 1)
            await transport.replacePoll(.object(next))
            try await session.refresh()
            XCTAssertFalse(session.isAutoPassing)
            let overlap = await transport.maximumConcurrentRequests()
            XCTAssertEqual(overlap, 1)
            try await session.close()
        }
    }

    @MainActor
    func testAutoPassUsesExactIdentityOncePerPrompt() async throws {
        let poll = try fixture("2p-priority")
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                 seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true, close: {})
        session.endTurn()
        try await waitForResponses(1, transport: transport)
        try await Task.sleep(for: .milliseconds(350))
        var sent = await transport.responses()
        XCTAssertEqual(sent.count, 1)
        XCTAssertEqual(sent[0]["viewerId"]?.string, poll.seatID)
        XCTAssertEqual(sent[0]["command"]?["promptId"]?.string, poll.prompt?.id)
        XCTAssertEqual(sent[0]["command"]?["promptRevision"]?.integer, poll.prompt?.revision)
        XCTAssertEqual(sent[0]["command"]?["answer"], EnginePrompt.answer("boolean", .bool(true)))
        var next = poll.raw.object!
        var prompt = poll.raw["prompt"]!.object!
        prompt["promptId"] = .string("next-priority")
        prompt["revision"] = .integer(poll.prompt!.revision + 1)
        next["prompt"] = .object(prompt); next["revision"] = .integer(poll.revision + 1)
        await transport.replacePoll(.object(next))
        try await waitForResponses(2, transport: transport)
        session.stopAutoPass()
        sent = await transport.responses()
        XCTAssertEqual(sent[1]["command"]?["promptId"]?.string, "next-priority")
        XCTAssertNotEqual(sent[0]["command"]?["requestId"], sent[1]["command"]?["requestId"])
        let overlap = await transport.maximumConcurrentRequests()
        XCTAssertEqual(overlap, 1)
        try await waitUntilIdle(session)
        try await session.close()
    }

    @MainActor
    func testAutoPassStopsOnTurnChangeOrMandatoryChoice() async throws {
        for change in ["turn", "choice", "control", "failed"] {
            let poll = try fixture("2p-priority")
            let transport = SessionFixtureTransport(poll: poll.raw)
            let session = OnDeviceSession()
            try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                     seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true, close: {})
            session.endTurn()
            var next = poll.raw.object!
            next["revision"] = .integer(poll.revision + 1)
            if change == "failed" { next["phase"] = .string("failed") }
            else if change == "turn" {
                var root = next["snapshot"]!.object!; var view = root["gameView"]!.object!
                view["turn"] = .integer(2); root["gameView"] = .object(view); next["snapshot"] = .object(root)
            } else {
                var prompt = next["prompt"]!.object!
                if change == "choice" {
                    prompt["kind"] = .string("ASK"); prompt["responseTypes"] = .array([.string("boolean")])
                    prompt["payload"] = .object(["message": .string("Choose"), "required": .bool(true)])
                } else {
                    var payload = prompt["payload"]!.object!; payload["manaPlayerId"] = .string(poll.snapshot!["gameView"]!["players"]!.array!.first!["playerId"]!.string!)
                    prompt["payload"] = .object(payload)
                }
                next["prompt"] = .object(prompt)
            }
            await transport.replacePoll(.object(next))
            try await session.refresh()
            XCTAssertFalse(session.isAutoPassing, change)
            let sent = await transport.responses()
            XCTAssertTrue(sent.isEmpty, change)
            try await session.close()
        }
    }

    @MainActor
    func testBackgroundDuringResponseStopsWithoutPollOverlapOrAutomaticRetry() async throws {
        let poll = try fixture("2p-priority")
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                 seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true, close: {})
        let gate = await transport.suspendNextResponse()
        session.endTurn()
        await gate.waitUntilEntered()
        try await session.refresh()
        let overlap = await transport.maximumConcurrentRequests()
        XCTAssertEqual(overlap, 1)
        session.setForeground(false)
        XCTAssertFalse(session.isAutoPassing)
        await gate.release()
        try await waitUntilIdle(session)
        session.setForeground(true)
        try await session.refresh()
        try await Task.sleep(for: .milliseconds(350))
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 1)
        XCTAssertFalse(session.isAutoPassing)
        try await session.close()
    }

    @MainActor
    func testUncertainAutoPassStopsAndKeepsExactUserRetry() async throws {
        let poll = try fixture("2p-priority")
        let transport = SessionFixtureTransport(poll: poll.raw, responseFailures: [URLError(.timedOut)])
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID,
                                 seatID: poll.seatID, autoPoll: false, allowsSeatScopedAutoYield: true, close: {})
        session.endTurn()
        try await waitForResponses(1, transport: transport)
        try await waitUntilIdle(session)
        XCTAssertFalse(session.isAutoPassing)
        XCTAssertNotNil(session.pendingActionID)
        try await session.retryPending()
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 2)
        XCTAssertEqual(sent[0]["command"], sent[1]["command"])
        XCTAssertFalse(session.isAutoPassing)
        try await session.close()
    }

    @MainActor
    private func waitForResponses(_ count: Int, transport: SessionFixtureTransport) async throws {
        for _ in 0..<400 {
            if await transport.responses().count >= count { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        throw EngineError.invalidMessage("Auto-pass fixture did not respond")
    }

    @MainActor
    private func waitUntilIdle(_ session: OnDeviceSession) async throws {
        for _ in 0..<400 {
            if !session.isWorking { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        throw EngineError.invalidMessage("Auto-pass fixture remained busy")
    }

    @MainActor
    func testRefreshResumesPeriodicPollingAfterTransientFailure() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, close: {})
        await transport.failNextPoll()
        for _ in 0..<200 where session.errorMessage == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotNil(session.errorMessage)
        try await session.refresh()
        XCTAssertNil(session.errorMessage)
        await transport.consumePrompt()
        for _ in 0..<200 where session.snapshot?.bridgeRevision == Int(poll.revision) {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(session.snapshot?.bridgeRevision, Int(poll.revision + 1))
        try await session.close()
    }

    @MainActor
    func testCloseDiscardsOutstandingRefreshWhileShutdownIsPending() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        let shutdown = SessionGate()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, autoPoll: false) {
            await shutdown.wait()
        }
        await transport.consumePrompt()
        let heldPoll = await transport.suspendNextPoll()
        let refresh = Task { try await session.refresh() }
        await heldPoll.waitUntilEntered()
        let close = Task { try await session.close() }
        await shutdown.waitUntilEntered()
        await heldPoll.release()
        try await refresh.value
        XCTAssertEqual(session.snapshot?.bridgeRevision, Int(poll.revision))
        await shutdown.release()
        try await close.value
        XCTAssertNil(session.matchID)
        XCTAssertNil(session.snapshot)
        XCTAssertEqual(session.status, "Ready")
    }

    @MainActor
    func testClosedSessionRefreshCannotReplaceReattachedMatch() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, autoPoll: false, close: {})
        await transport.consumePrompt()
        let heldPoll = await transport.suspendNextPoll()
        let oldRefresh = Task { try await session.refresh() }
        await heldPoll.waitUntilEntered()
        try await session.close()
        XCTAssertNil(session.snapshot)
        let replacement = SessionFixtureTransport(poll: poll.raw)
        try await session.attach(client: EngineClient(transport: replacement), matchID: poll.matchID, seatID: poll.seatID, autoPoll: false, close: {})
        await heldPoll.release()
        try await oldRefresh.value
        XCTAssertEqual(session.matchID, poll.matchID)
        XCTAssertEqual(session.snapshot?.bridgeRevision, Int(poll.revision))
        XCTAssertEqual(session.status, "Live")
        XCTAssertNil(session.errorMessage)
        try await session.close()
    }

    @MainActor
    func testOutOfOrderPollCannotRestoreConsumedPromptOrOlderSnapshot() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, autoPoll: false, close: {})
        let command = GameCommand(type: "answer_yes_no", gameId: poll.matchID, playerId: session.snapshot!.viewerID,
                                  promptId: poll.prompt!.id, messageId: Int(poll.prompt!.revision), confirmed: false,
                                  expectedBridgeRevision: Int(poll.revision))
        try await session.send(command, label: "Keep hand", actionID: "keep")
        XCTAssertEqual(session.pendingActionID, "keep")
        let heldPoll = await transport.suspendNextPoll()
        let olderRefresh = Task { try await session.refresh() }
        await heldPoll.waitUntilEntered()
        await transport.consumePrompt()
        try await session.refresh()
        XCTAssertNil(session.pendingActionID)
        await heldPoll.release()
        try await olderRefresh.value
        XCTAssertEqual(session.snapshot?.bridgeRevision, Int(poll.revision + 1))
        XCTAssertNil(session.pendingActionID)
        let staleCommand = GameCommand(type: "answer_yes_no", gameId: poll.matchID, playerId: session.snapshot!.viewerID,
                                       promptId: poll.prompt!.id, messageId: Int(poll.prompt!.revision), confirmed: false)
        do { try await session.send(staleCommand, label: "Keep hand", actionID: "keep"); XCTFail("Restored consumed prompt") } catch { }
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 1)
        try await session.close()
    }

    @MainActor
    func testSessionRejectsWrongMatchBeforeTransport() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, autoPoll: false, close: {})
        let command = GameCommand(type: "answer_yes_no", gameId: "wrong-match", playerId: session.snapshot!.viewerID,
                                  promptId: poll.prompt!.id, messageId: Int(poll.prompt!.revision), confirmed: false,
                                  expectedBridgeRevision: Int(poll.revision))
        do { try await session.send(command, label: "No", actionID: "no"); XCTFail("Wrong game accepted") }
        catch { }
        let requests = await transport.responses()
        XCTAssertTrue(requests.isEmpty)
        XCTAssertNil(session.pendingActionID)
        try await session.close()
    }

    @MainActor
    func testUncertainResponseRetryReusesRequestIDAndWaitsForConsumption() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw, responseFailures: [URLError(.timedOut)])
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, autoPoll: false, close: {})
        let command = GameCommand(type: "answer_yes_no", gameId: poll.matchID, playerId: session.snapshot!.viewerID,
                                  promptId: poll.prompt!.id, messageId: Int(poll.prompt!.revision), confirmed: false,
                                  expectedBridgeRevision: Int(poll.revision))
        do { try await session.send(command, label: "Keep hand", actionID: "keep"); XCTFail("Expected timeout") }
        catch { }
        XCTAssertEqual(session.pendingActionID, "keep")
        try await session.retryPending()
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 2)
        XCTAssertEqual(sent[0]["command"], sent[1]["command"])
        XCTAssertEqual(session.pendingActionID, "keep")
        await transport.consumePrompt()
        try await session.refresh()
        XCTAssertNil(session.pendingActionID)
        XCTAssertEqual(session.snapshot?.human?.zones.hand.count, 7)
        try await session.close()
    }

    @MainActor
    func testRPCBusyAfterTimeoutRetainsExactResponseForRetry() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw, responseFailures: [
            URLError(.timedOut), EngineError.rejected(code: "rpc_busy", message: "Previous request is outstanding")
        ])
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, autoPoll: false, close: {})
        let command = GameCommand(type: "answer_yes_no", gameId: poll.matchID, playerId: session.snapshot!.viewerID,
                                  promptId: poll.prompt!.id, messageId: Int(poll.prompt!.revision), confirmed: false,
                                  expectedBridgeRevision: Int(poll.revision))
        do { try await session.send(command, label: "Keep hand", actionID: "keep"); XCTFail("Expected timeout") } catch { }
        do { try await session.retryPending(); XCTFail("Expected busy transport") } catch {
            XCTAssertEqual(error as? EngineError, .rejected(code: "rpc_busy", message: "Previous request is outstanding"))
        }
        XCTAssertEqual(session.pendingActionID, "keep")
        XCTAssertEqual(session.snapshot?.bridgeRevision, Int(poll.revision))
        XCTAssertFalse(session.isWorking)
        try await session.retryPending()
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 3)
        XCTAssertNotNil(sent.first?["command"]?["requestId"]?.string)
        XCTAssertTrue(sent.allSatisfy { $0["command"] == sent.first?["command"] })
        XCTAssertEqual(session.pendingActionID, "keep")
        await transport.consumePrompt()
        try await session.refresh()
        XCTAssertNil(session.pendingActionID)
        try await session.close()
    }

    @MainActor
    func testDefiniteEngineRejectionClearsPendingResponse() async throws {
        let poll = try fixture()
        let rejection = EngineError.rejected(code: "stale_prompt", message: "Decision changed")
        let transport = SessionFixtureTransport(poll: poll.raw, responseFailures: [rejection])
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, autoPoll: false, close: {})
        let command = GameCommand(type: "answer_yes_no", gameId: poll.matchID, playerId: session.snapshot!.viewerID,
                                  promptId: poll.prompt!.id, messageId: Int(poll.prompt!.revision), confirmed: false)
        do { try await session.send(command, label: "Keep hand", actionID: "keep"); XCTFail("Expected rejection") } catch {
            XCTAssertEqual(error as? EngineError, rejection)
        }
        XCTAssertNil(session.pendingActionID)
        XCTAssertNil(session.pendingCardID)
        XCTAssertFalse(session.isWorking)
        do { try await session.retryPending(); XCTFail("Retried a rejected response") } catch { }
        let sent = await transport.responses()
        XCTAssertEqual(sent.count, 1)
        try await session.close()
    }

    @MainActor
    func testBusyShutdownRetainsSeatAndSnapshotUntilSuccessfulRetry() async throws {
        let poll = try fixture()
        let client = EngineClient(transport: SessionFixtureTransport(poll: poll.raw))
        let session = OnDeviceSession()
        var closes = 0
        try await session.attach(client: client, matchID: poll.matchID, seatID: poll.seatID, autoPoll: false) {
            closes += 1
            if closes == 1 { throw EngineError.rejected(code: "engine_busy_shutdown", message: "Still closing") }
        }
        do { try await session.close(); XCTFail("Busy shutdown was discarded") } catch { }
        XCTAssertEqual(session.matchID, poll.matchID)
        XCTAssertNotNil(session.snapshot)
        XCTAssertFalse(session.isWorking)
        do { try await session.attach(client: client, matchID: "new", seatID: "other", autoPoll: false, close: {}); XCTFail("Replaced retained match") } catch { }
        try await session.close()
        XCTAssertEqual(closes, 2)
        XCTAssertNil(session.matchID)
        XCTAssertNil(session.snapshot)
    }

    @MainActor
    func testBackgroundPreventsNewAnswers() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, autoPoll: false, close: {})
        session.setForeground(false)
        let command = GameCommand(type: "answer_yes_no", gameId: poll.matchID, playerId: session.snapshot!.viewerID,
                                  promptId: poll.prompt!.id, messageId: Int(poll.prompt!.revision), confirmed: false)
        do { try await session.send(command, label: "No", actionID: "no"); XCTFail("Sent while backgrounded") } catch { }
        let sent = await transport.responses()
        XCTAssertTrue(sent.isEmpty)
        try await session.close()
    }

    @MainActor
    func testCardActionUsesCanonicalPromptAndObjectUUID() async throws {
        let poll = try fixture("2p-priority")
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, autoPoll: false, close: {})
        let action = try XCTUnwrap(session.snapshot?.legalActions?.first { $0.type == "play_land" })
        try await session.send(action: action)
        let sent = await transport.responses()
        XCTAssertEqual(sent.first?["command"]?["promptId"]?.string, poll.prompt?.id)
        XCTAssertEqual(sent.first?["command"]?["promptRevision"]?.integer, poll.prompt?.revision)
        XCTAssertEqual(sent.first?["command"]?["answer"], EnginePrompt.answer("uuid", .string(action.cardInstanceId!)))
        try await session.close()
    }

    // MARK: Phone-hosted tables: revision notices and host retries

    func testGuestPollScheduleFollowsNoticesAnswersAndHeartbeat() {
        typealias Schedule = OnDeviceGuestPollSchedule
        // A host that never announced (an older build) keeps the short timer.
        XCTAssertEqual(Schedule.next(hostAnnounces: false, noticedRevision: -1, appliedRevision: 7, awaitingAnswer: false,
                                     sinceAction: nil, sinceLastPoll: 0.1, spacing: 0.3), .poll(after: 0.3 - 0.1))
        // Caught up: wait for a notice, at most until the heartbeat is due.
        XCTAssertEqual(Schedule.next(hostAnnounces: true, noticedRevision: 7, appliedRevision: 7, awaitingAnswer: false,
                                     sinceAction: nil, sinceLastPoll: 5, spacing: 0.3), .awaitNotice(timeout: Schedule.heartbeat - 5))
        XCTAssertEqual(Schedule.next(hostAnnounces: true, noticedRevision: 7, appliedRevision: 7, awaitingAnswer: false,
                                     sinceAction: nil, sinceLastPoll: Schedule.heartbeat, spacing: 0.3), .poll(after: 0))
        // A newer notice polls, still spaced like the short timer.
        XCTAssertEqual(Schedule.next(hostAnnounces: true, noticedRevision: 9, appliedRevision: 7, awaitingAnswer: false,
                                     sinceAction: nil, sinceLastPoll: 0.1, spacing: 0.3), .poll(after: 0.3 - 0.1))
        XCTAssertEqual(Schedule.next(hostAnnounces: true, noticedRevision: 9, appliedRevision: 7, awaitingAnswer: false,
                                     sinceAction: nil, sinceLastPoll: 2, spacing: 0.3), .poll(after: 0))
        // No poll applied yet: poll.
        XCTAssertEqual(Schedule.next(hostAnnounces: true, noticedRevision: 3, appliedRevision: nil, awaitingAnswer: false,
                                     sinceAction: nil, sinceLastPoll: 0, spacing: 0.3), .poll(after: 0.3))
        // An answer on its way polls promptly, but only for the answer window.
        XCTAssertEqual(Schedule.next(hostAnnounces: true, noticedRevision: 7, appliedRevision: 7, awaitingAnswer: true,
                                     sinceAction: 1, sinceLastPoll: 0.6, spacing: 0.6), .poll(after: 0))
        XCTAssertEqual(Schedule.next(hostAnnounces: true, noticedRevision: 7, appliedRevision: 7, awaitingAnswer: true,
                                     sinceAction: Schedule.answerWindow + 1, sinceLastPoll: 1, spacing: 0.3),
                       .awaitNotice(timeout: Schedule.heartbeat - 1))
        XCTAssertEqual(Schedule.next(hostAnnounces: true, noticedRevision: 7, appliedRevision: 7, awaitingAnswer: false,
                                     sinceAction: 1, sinceLastPoll: 1, spacing: 0.3), .awaitNotice(timeout: Schedule.heartbeat - 1))
    }

    func testLocalPollScheduleSlowsOnlyWhileTheEngineWaitsOnThePlayer() {
        typealias Schedule = OnDeviceLocalPollSchedule
        // A fresh change, or an answer on its way: the short timer.
        XCTAssertEqual(Schedule.interval(idlePolls: 0, awaitingPlayer: false), Schedule.active)
        XCTAssertEqual(Schedule.interval(idlePolls: 2, awaitingPlayer: true), Schedule.active)
        // Unchanged for a few polls (the AI is thinking): the idle timer, however long it takes.
        XCTAssertEqual(Schedule.interval(idlePolls: Schedule.idleAfter, awaitingPlayer: false), Schedule.idle)
        XCTAssertEqual(Schedule.interval(idlePolls: 500, awaitingPlayer: false), Schedule.idle)
        // Waiting on the player: still prompt at first, then only a safety-net poll.
        XCTAssertEqual(Schedule.interval(idlePolls: Schedule.awaitingAfter - 1, awaitingPlayer: true), Schedule.idle)
        XCTAssertEqual(Schedule.interval(idlePolls: Schedule.awaitingAfter, awaitingPlayer: true), Schedule.awaitingPlayer)
        XCTAssertGreaterThan(Schedule.awaitingPlayer, Schedule.idle)
        // A stack resolving right after an answer polls faster, but only while it keeps changing.
        XCTAssertEqual(Schedule.interval(idlePolls: 0, awaitingPlayer: false, stackChain: true), Schedule.chain)
        XCTAssertLessThan(Schedule.chain, Schedule.active)
        XCTAssertEqual(Schedule.interval(idlePolls: Schedule.idleAfter, awaitingPlayer: false, stackChain: true), Schedule.idle)
        // Right after an answer the engine is usually done within a tenth of a second: look again almost at once, even while
        // it has nothing new yet, then ease off to the short and idle timers.
        XCTAssertEqual(Schedule.interval(idlePolls: 9, awaitingPlayer: false, sinceAnswer: 0.2), Schedule.quick)
        XCTAssertEqual(Schedule.interval(idlePolls: 9, awaitingPlayer: false, sinceAnswer: Schedule.quickWindow), Schedule.active)
        XCTAssertEqual(Schedule.interval(idlePolls: 9, awaitingPlayer: false, sinceAnswer: Schedule.settleWindow), Schedule.idle)
        // Once the engine asks this player something there is nothing to hurry for.
        XCTAssertEqual(Schedule.interval(idlePolls: 0, awaitingPlayer: true, sinceAnswer: 0.2), Schedule.active)
        XCTAssertLessThan(Schedule.quick, Schedule.chain)
    }

    func testHostRetryPolicyRetriesOnlyLostHostAnswersAFewTimes() {
        var policy = OnDeviceHostRetryPolicy()
        XCTAssertNil(policy.delay(after: EngineError.invalidMessage("The host is busy. Retry the same action.")))
        XCTAssertNil(policy.delay(after: CancellationError()))
        XCTAssertNil(policy.delay(after: URLError(.timedOut)))
        XCTAssertEqual(policy.delay(after: OnDeviceHostUnavailable()), 1)
        XCTAssertEqual(policy.delay(after: OnDeviceHostUnavailable()), 2)
        XCTAssertEqual(policy.delay(after: OnDeviceHostUnavailable()), 4)
        XCTAssertNil(policy.delay(after: OnDeviceHostUnavailable()), "Give up after a few retries")
        policy.reset()
        XCTAssertEqual(policy.delay(after: OnDeviceHostUnavailable()), 1)
        XCTAssertEqual(OnDeviceHostUnavailable().localizedDescription,
                       "The host did not answer in time. Keep every player’s app in the foreground.")
    }

    @MainActor
    func testHostAnnouncesEachNewRevisionOnce() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let link = OnDeviceTableLink(role: .host, hostName: "Caleb")
        var announced: [Int64] = []
        link.announce = { announced.append($0) }
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID,
                                 autoPoll: false, table: link, close: {})
        try await session.refresh()
        XCTAssertEqual(announced, [poll.revision], "An unchanged revision is announced once")
        await transport.consumePrompt()
        try await session.refresh()
        XCTAssertEqual(announced, [poll.revision, poll.revision + 1])
        let guest = OnDeviceTableLink(role: .guest, hostName: "Caleb")
        guest.announce = { _ in XCTFail("A guest never announces") }
        guest.applied(revision: 99)
        try await session.close()
    }

    @MainActor
    func testGuestPollsOnHostNoticesInsteadOfTheShortTimer() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let link = OnDeviceTableLink(role: .guest, hostName: "Caleb")
        link.noticed(revision: poll.revision)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID,
                                 table: link, close: {})
        try await Task.sleep(for: .milliseconds(1500))
        let quiet = await transport.pollCount()
        // Attach, then one catch-up poll; the 300 ms timer would have polled about six times.
        XCTAssertLessThanOrEqual(quiet, 2)
        await transport.consumePrompt()
        link.noticed(revision: poll.revision + 1)
        for _ in 0..<200 where session.snapshot?.bridgeRevision == Int(poll.revision) {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(session.snapshot?.bridgeRevision, Int(poll.revision + 1), "A notice brings the new state")
        let afterNotice = await transport.pollCount()
        XCTAssertEqual(afterNotice, quiet + 1)
        // A repeated or stale notice does not poll again.
        link.noticed(revision: poll.revision)
        try await Task.sleep(for: .milliseconds(700))
        let settled = await transport.pollCount()
        XCTAssertEqual(settled, afterNotice)
        try await session.close()
    }

    @MainActor
    func testGuestOfAHostWithoutNoticesKeepsTheShortTimer() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID,
                                 table: OnDeviceTableLink(role: .guest, hostName: "Caleb"), close: {})
        try await Task.sleep(for: .milliseconds(1500))
        let count = await transport.pollCount()
        XCTAssertGreaterThanOrEqual(count, 3, "An older host never announces, so its guests keep polling")
        try await session.close()
    }

    @MainActor
    func testGuestPollsPromptlyUntilItsAnswerLands() async throws {
        let poll = try fixture("2p-priority")
        let transport = SessionFixtureTransport(poll: poll.raw)
        let link = OnDeviceTableLink(role: .guest, hostName: "Caleb")
        link.noticed(revision: poll.revision)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID,
                                 table: link, close: {})
        try await Task.sleep(for: .milliseconds(500))
        let action = try XCTUnwrap(session.snapshot?.legalActions?.first(where: { $0.type == "pass_priority" }))
        try await session.send(action: action)
        // XMage queued the answer but the prompt is unchanged: keep asking until it lands.
        let sent = await transport.pollCount()
        try await Task.sleep(for: .milliseconds(1200))
        let prompt = await transport.pollCount()
        XCTAssertGreaterThanOrEqual(prompt - sent, 2)
        await transport.consumePrompt()
        for _ in 0..<200 where session.pendingActionID != nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNil(session.pendingActionID)
        try await Task.sleep(for: .milliseconds(300))
        let landed = await transport.pollCount()
        try await Task.sleep(for: .milliseconds(1200))
        let quiet = await transport.pollCount()
        XCTAssertEqual(quiet, landed, "Once the answer landed, the guest waits for notices again")
        let responses = await transport.responses()
        XCTAssertEqual(responses.count, 1)
        try await session.close()
    }

    @MainActor
    func testGuestWaitsForAnUnansweringHostAndRecoversWithoutResending() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        session.hostRetryDelays = [0.3, 0.3, 0.3]
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID,
                                 table: OnDeviceTableLink(role: .guest, hostName: "Caleb"), close: {})
        await transport.loseHostAnswers(2)
        var sawWaiting = false
        for _ in 0..<300 {
            if session.status == "Waiting for Caleb…" { sawWaiting = true; break }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertTrue(sawWaiting)
        XCTAssertNil(session.errorMessage, "Waiting is not an error yet")
        await transport.consumePrompt()
        for _ in 0..<300 where session.snapshot?.bridgeRevision == Int(poll.revision) {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(session.snapshot?.bridgeRevision, Int(poll.revision + 1))
        XCTAssertNotEqual(session.status, "Waiting for Caleb…")
        XCTAssertNil(session.errorMessage)
        let responses = await transport.responses()
        XCTAssertTrue(responses.isEmpty, "Retries only poll")
        try await session.close()
    }

    @MainActor
    func testGuestGivesUpAfterAFewRetriesWithTheUsualMessage() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        session.hostRetryDelays = [0.05, 0.05, 0.05]
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID,
                                 table: OnDeviceTableLink(role: .guest, hostName: "Caleb"), close: {})
        let before = await transport.pollCount()
        await transport.loseHostAnswers(100)
        for _ in 0..<300 where session.errorMessage == nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(session.status, "Updates interrupted. Refresh to retry.")
        XCTAssertEqual(session.errorMessage, OnDeviceHostUnavailable().localizedDescription)
        try await Task.sleep(for: .milliseconds(300))
        let after = await transport.pollCount()
        XCTAssertEqual(after - before, 4, "One poll and three retries")
        try await session.close()
    }

    @MainActor
    func testLocalSessionDoesNotRetryHostErrors() async throws {
        let poll = try fixture()
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        session.hostRetryDelays = [0.05, 0.05, 0.05]
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID, close: {})
        await transport.loseHostAnswers(1)
        for _ in 0..<200 where session.errorMessage == nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(session.status, "Updates interrupted. Refresh to retry.")
        try await session.close()
    }

    /// A reply identical to the last applied one comes back as that poll, undecoded; any change in the reply or the
    /// request is decoded again.
    func testPollReaderReturnsTheAppliedPollForARepeatedReply() async throws {
        let poll = try fixture("2p-priority")
        let transport = SessionFixtureTransport(poll: poll.raw)
        let reader = OnDevicePollReader(transport: transport)
        let first = try await reader.poll(matchID: poll.matchID, seatID: poll.seatID, after: 0, previous: nil)
        XCTAssertFalse(first.repeated)
        XCTAssertEqual(first.exchange.poll, poll)
        let again = try await reader.poll(matchID: poll.matchID, seatID: poll.seatID, after: 0, previous: first.exchange)
        XCTAssertTrue(again.repeated)
        XCTAssertEqual(again.exchange.poll, poll)
        let otherCursor = try await reader.poll(matchID: poll.matchID, seatID: poll.seatID, after: poll.revision, previous: first.exchange)
        XCTAssertFalse(otherCursor.repeated, "a different request is decoded even when the reply is the same")
        await transport.consumePrompt()
        let changed = try await reader.poll(matchID: poll.matchID, seatID: poll.seatID, after: 0, previous: first.exchange)
        XCTAssertFalse(changed.repeated)
        XCTAssertEqual(changed.exchange.poll.revision, poll.revision + 1)
        XCTAssertNil(changed.exchange.poll.prompt)
        let pollCount = await transport.pollCount()
        XCTAssertEqual(pollCount, 4, "every read still asks the engine")
    }

    @MainActor
    func testSessionWithPollReaderAppliesChangesAndKeepsRepeatedPolls() async throws {
        let poll = try fixture("2p-priority")
        let transport = SessionFixtureTransport(poll: poll.raw)
        let session = OnDeviceSession()
        try await session.attach(client: EngineClient(transport: transport), matchID: poll.matchID, seatID: poll.seatID,
                                 autoPoll: false, pollReader: OnDevicePollReader(transport: transport), close: {})
        let firstRevision = session.snapshot?.bridgeRevision
        XCTAssertNotNil(session.snapshot?.legalActions?.first(where: { $0.type == "pass_priority" }))
        try await session.refresh()
        XCTAssertEqual(session.snapshot?.bridgeRevision, firstRevision)
        await transport.consumePrompt()
        try await session.refresh()
        XCTAssertEqual(session.snapshot?.bridgeRevision, firstRevision.map { $0 + 1 })
        XCTAssertNil(session.snapshot?.legalActions?.first(where: { $0.type == "pass_priority" }))
        try await session.close()
    }

    private func fixture(_ name: String = "2p-initial-player-1") throws -> MatchPoll {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle(for: Self.self)
        #endif
        let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "json", subdirectory: "OnDevice"))
        return try MatchPoll(MagicMobileOnDevice.JSONValue.decode(Data(contentsOf: url)))
    }
}

private actor SessionFixtureTransport: EngineTransport {
    private var poll: MagicMobileOnDevice.JSONValue
    private var sent: [MagicMobileOnDevice.JSONValue] = []
    private var responseFailures: [Error]
    private var shouldFailPoll = false
    private var hostFailures = 0
    private var polls = 0
    private var pollGate: SessionGate?
    private var responseGate: SessionGate?
    private var concurrentRequests = 0
    private var maximumRequests = 0
    private var pollsAfterResponse: [MagicMobileOnDevice.JSONValue] = []
    init(poll: MagicMobileOnDevice.JSONValue, responseFailures: [Error] = []) { self.poll = poll; self.responseFailures = responseFailures }
    func request(_ data: Data) async throws -> Data {
        concurrentRequests += 1; maximumRequests = max(maximumRequests, concurrentRequests)
        defer { concurrentRequests -= 1 }
        let request = try MagicMobileOnDevice.JSONValue.decode(data)
        let result: MagicMobileOnDevice.JSONValue
        if request["op"]?.string == "poll" {
            polls += 1
            if shouldFailPoll { shouldFailPoll = false; throw URLError(.timedOut) }
            if hostFailures > 0 { hostFailures -= 1; throw OnDeviceHostUnavailable() }
            result = poll
            if let gate = pollGate {
                pollGate = nil
                await gate.wait()
            }
        }
        else if request["op"]?.string == "respond" {
            sent.append(request)
            if let gate = responseGate { responseGate = nil; await gate.wait() }
            if !responseFailures.isEmpty { throw responseFailures.removeFirst() }
            if !pollsAfterResponse.isEmpty { poll = pollsAfterResponse.removeFirst() }
            result = .object(["status": .string("queued")])
        } else { throw EngineError.invalidMessage("Unexpected fixture operation") }
        return try MagicMobileOnDevice.JSONValue.object(["protocol": .integer(1), "ok": .bool(true), "result": result]).encoded()
    }
    func responses() -> [MagicMobileOnDevice.JSONValue] { sent }
    func maximumConcurrentRequests() -> Int { maximumRequests }
    func replacePoll(_ value: MagicMobileOnDevice.JSONValue) { poll = value }
    /// The engine state each following response produces, in order.
    func queuePollsAfterResponses(_ values: [MagicMobileOnDevice.JSONValue]) { pollsAfterResponse = values }
    func suspendNextResponse() -> SessionGate { let gate = SessionGate(); responseGate = gate; return gate }
    func failNextPoll() { shouldFailPoll = true }
    /// The next `count` polls get no host answer, as when a relay packet is lost.
    func loseHostAnswers(_ count: Int) { hostFailures = count }
    func pollCount() -> Int { polls }
    func suspendNextPoll() -> SessionGate {
        let gate = SessionGate()
        pollGate = gate
        return gate
    }
    func consumePrompt() {
        var fields = poll.object!
        fields["prompt"] = .null
        fields["revision"] = .integer(poll["revision"]!.integer! + 1)
        poll = .object(fields)
    }
}

/// An engine that takes `thinking` seconds after each answer before it asks for the next step's priority.
private actor StepTransport: EngineTransport {
    private var poll: [String: MagicMobileOnDevice.JSONValue]
    private let prompt: [String: MagicMobileOnDevice.JSONValue]
    private let thinking: TimeInterval, steps: Int
    private var step = 0, polls = 0, answers = 0
    init(poll: MagicMobileOnDevice.JSONValue, thinking: TimeInterval, steps: Int) {
        self.poll = poll.object!; prompt = poll["prompt"]!.object!; self.thinking = thinking; self.steps = steps
    }
    func request(_ data: Data) async throws -> Data {
        let request = try MagicMobileOnDevice.JSONValue.decode(data)
        var result = MagicMobileOnDevice.JSONValue.object(["status": .string("queued")])
        if request["op"]?.string == "poll" { polls += 1; result = .object(poll) } else {
            answers += 1
            show(nil)
            Task { try? await Task.sleep(for: .seconds(thinking)); ready() }
        }
        return try MagicMobileOnDevice.JSONValue.object(["protocol": .integer(1), "ok": .bool(true), "result": result]).encoded()
    }
    func pollCount() -> Int { polls }
    func answered() -> Int { answers }
    private func ready() { step += 1; if step <= steps { show("step-\(step)") } }
    private func show(_ id: String?) {
        let revision = MagicMobileOnDevice.JSONValue.integer(poll["revision"]!.integer! + 1)
        poll["revision"] = revision
        guard let id else { poll["prompt"] = .null; return }
        var next = prompt
        next["promptId"] = .string(id); next["revision"] = revision
        poll["prompt"] = .object(next)
    }
}

private actor SessionGate {
    private var blocked: CheckedContinuation<Void, Never>?
    private var entered: CheckedContinuation<Void, Never>?

    func wait() async {
        await withCheckedContinuation { continuation in
            blocked = continuation
            entered?.resume(); entered = nil
        }
    }

    func waitUntilEntered() async {
        guard blocked == nil else { return }
        await withCheckedContinuation { entered = $0 }
    }

    func release() {
        blocked?.resume(); blocked = nil
    }
}
