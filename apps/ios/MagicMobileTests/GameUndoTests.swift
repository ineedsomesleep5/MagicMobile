import XCTest
import MagicMobileOnDevice
@testable import MagicMobile

/// Undo (GameUndo): which plays become steps, and a session put back to an earlier save. The engine here is a script that
/// saves and restores like the real one; RealCheckpointTests proves the real one's restores.
@MainActor
final class GameUndoTests: XCTestCase {
    private var directory: URL!
    private var checkpoint: URL { directory.appendingPathComponent("game.checkpoint") }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("undo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: directory) }

    private func files() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.appendingPathComponent(GameUndo.folder).path)) ?? []).sorted()
    }
    /// The engine's write: a new file renamed over the old name.
    private func write(_ text: String) throws { try Data(text.utf8).write(to: checkpoint, options: .atomic) }
    private func saved(_ sequence: Int64, turn: Int64 = 1, millis: Int64 = 40) -> EngineCheckpoint {
        EngineCheckpoint(sequence: sequence, savedAtMillis: 1, turn: turn, bytes: 10, writeMillis: millis)
    }

    func testEachPlayIsAStepAndAutomaticPassesAreNot() async throws {
        let undo = GameUndo()
        XCTAssertFalse(undo.shouldSave(promptID: "a"), "Off until a game that may be undone starts")
        undo.begin(checkpoint: checkpoint)
        XCTAssertTrue(undo.shouldSave(promptID: "a"))
        XCTAssertFalse(undo.shouldSave(promptID: "a"), "Once for each decision")
        try write("before forest"); undo.saved(promptID: "a", checkpoint: saved(1))
        undo.answered(promptID: "a", label: "Play Forest", automatic: false)
        XCTAssertTrue(undo.shouldSave(promptID: "b"))
        try write("before ring"); undo.saved(promptID: "b", checkpoint: saved(2))
        undo.answered(promptID: "b", label: "Tap Forest", automatic: false)
        // The engine saves once per priority: the spell cast from that mana goes back with it.
        undo.answered(promptID: "c", label: "Cast Sol Ring", automatic: false)
        XCTAssertTrue(undo.shouldSave(promptID: "d"))
        try write("their upkeep"); undo.saved(promptID: "d", checkpoint: saved(3, turn: 2))
        undo.answered(promptID: "d", label: "Pass priority", automatic: true)
        XCTAssertEqual(undo.choices().map(\.label), ["Tap Forest +1", "Play Forest"])
        XCTAssertEqual(files().count, 2, "The automatic pass's save is gone")

        XCTAssertTrue(undo.shouldSave(promptID: "e"))
        try write("now"); undo.saved(promptID: "e", checkpoint: saved(4, turn: 2))
        var restored = ""
        let step = try await undo.undo { url in restored = try String(contentsOf: url, encoding: .utf8); XCTAssertEqual(url, self.checkpoint) }
        XCTAssertEqual(step.label, "Tap Forest +1")
        XCTAssertEqual(restored, "before ring", "A later save never changes an earlier step's file")
        XCTAssertEqual(undo.choices().map(\.label), ["Play Forest"])
        XCTAssertTrue(undo.shouldSave(promptID: "b2"), "The decision is asked again, and saved again")

        undo.end()
        XCTAssertTrue(undo.choices().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent(GameUndo.folder).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: checkpoint.path), "The game's own save is not undo's to delete")
    }

    func testGoingBackSeveralPlaysDropsEverythingAfter() async throws {
        let undo = GameUndo(); undo.begin(checkpoint: checkpoint)
        for (index, name) in ["one", "two", "three"].enumerated() {
            _ = undo.shouldSave(promptID: name)
            try write(name); undo.saved(promptID: name, checkpoint: saved(Int64(index + 1)))
            undo.answered(promptID: name, label: name, automatic: false)
        }
        let two = try XCTUnwrap(undo.choices().first { $0.label == "two" })
        var restored = ""
        _ = try await undo.undo(two.id) { restored = try String(contentsOf: $0, encoding: .utf8) }
        XCTAssertEqual(restored, "two")
        XCTAssertEqual(undo.choices().map(\.label), ["one"])
        XCTAssertEqual(files().count, 1)
        await XCTAssertThrowsAsync(GameUndoError.nothingToUndo) { _ = try await undo.undo(two.id) { _ in } }
    }

    func testAFailedRestoreLeavesTheGameWhereItWas() async throws {
        let undo = GameUndo(); undo.begin(checkpoint: checkpoint)
        _ = undo.shouldSave(promptID: "a")
        try write("earlier"); undo.saved(promptID: "a", checkpoint: saved(1)); undo.answered(promptID: "a", label: "Play Forest", automatic: false)
        _ = undo.shouldSave(promptID: "b")
        try write("now"); undo.saved(promptID: "b", checkpoint: saved(2))
        var tried: [String] = []
        await XCTAssertThrowsAsync(GameUndoError.couldNotUndo) {
            _ = try await undo.undo { url in
                let text = try String(contentsOf: url, encoding: .utf8); tried.append(text)
                if text == "earlier" { throw EngineError.rejected(code: "checkpoint_corrupt", message: "") }
            }
        }
        XCTAssertEqual(tried, ["earlier", "now"])
        XCTAssertFalse(undo.isBusy)
        // With no save of the present either, the game can't go on and says so.
        await XCTAssertThrowsAsync(GameUndoError.gameLost) {
            _ = try await undo.undo { _ in throw EngineError.rejected(code: "checkpoint_corrupt", message: "") }
        }
    }

    /// A phone that writes slowly saves less often, so the engine never spends more than its share on it.
    func testASlowPhoneSavesLessOftenAndStepsAreBounded() throws {
        let undo = GameUndo(); undo.begin(checkpoint: checkpoint)
        XCTAssertTrue(undo.shouldSave(promptID: "a", now: 100))
        try write("a"); undo.saved(promptID: "a", checkpoint: saved(1, turn: 3, millis: 300), now: 100)
        undo.answered(promptID: "a", label: "a", automatic: false)
        let paid = 0.2 / GameUndo.writeShare
        XCTAssertFalse(undo.shouldSave(promptID: "b", now: 100 + paid - 0.1))
        undo.answered(promptID: "b", label: "b", automatic: false)
        XCTAssertEqual(undo.steps.map(\.label), ["a +1"], "A play from a decision with no save goes back with the one before it")
        XCTAssertTrue(undo.shouldSave(promptID: "c", now: 100 + paid))
        try write("c"); undo.saved(promptID: "c", checkpoint: saved(2, turn: 3, millis: GameUndo.quickWrite), now: 100 + paid)
        XCTAssertTrue(undo.shouldSave(promptID: "d", now: 100 + paid), "A quick write costs nothing")
        undo.answered(promptID: "c", label: "c", automatic: false)
        for index in 0..<40 {
            _ = undo.shouldSave(promptID: "p\(index)")
            try write("p"); undo.saved(promptID: "p\(index)", checkpoint: saved(Int64(index + 2), turn: Int64(5 + index)))
            undo.answered(promptID: "p\(index)", label: "p\(index)", automatic: false)
        }
        XCTAssertEqual(undo.steps.count, GameUndo.limit)
        XCTAssertEqual(files().count, GameUndo.limit)
        XCTAssertFalse(GameUndoRules.allows(mode: .ranked))
        XCTAssertTrue(GameUndoRules.allows(mode: .quick)); XCTAssertTrue(GameUndoRules.allows(mode: nil))
    }

    /// The whole path: a live session, saves asked for while the player thinks, two plays, and both taken back.
    func testASessionGoesBackToAnEarlierDecision() async throws {
        let poll = try fixture("2p-priority")
        let engine = UndoEngine(poll: poll.raw, checkpoint: checkpoint)
        let session = OnDeviceSession(), undo = GameUndo()
        let client = EngineClient(transport: engine)
        undo.begin(checkpoint: checkpoint)
        let driver = GameUndoDriver(history: undo, session: session) {
            try await client.requestCheckpoint(matchID: poll.matchID, waitMillis: 0)
        }
        try await session.attach(client: client, matchID: poll.matchID, seatID: poll.seatID, close: {})
        func pass(_ label: String) async throws {
            let shown = try XCTUnwrap(session.snapshot), prompt = try XCTUnwrap(shown.promptEnvelopeV2)
            try await session.send(GameCommand(type: "pass_priority", gameId: poll.matchID, playerId: try XCTUnwrap(shown.viewerPlayerId),
                                               promptId: prompt.id, messageId: prompt.messageId,
                                               expectedBridgeRevision: shown.bridgeRevision), label: label, actionID: label)
        }
        func wait(for id: String) async throws {
            for _ in 0..<400 where session.snapshot?.promptEnvelopeV2?.id != id || session.isWorking { try await Task.sleep(for: .milliseconds(5)) }
            XCTAssertEqual(session.snapshot?.promptEnvelopeV2?.id, id)
        }
        try await wait(for: "0-0")
        for _ in 0..<400 where undo.current == nil { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(undo.current?.promptID, "0-0")
        try await pass("Play Forest")
        try await wait(for: "0-1")
        // Answered before the first look: the last look before the answer still catches the save.
        await engine.saveAtOnce()
        try await Task.sleep(for: .milliseconds(10))
        try await pass("Cast Sol Ring")
        try await wait(for: "0-2")
        XCTAssertEqual(undo.choices().map(\.label), ["Cast Sol Ring", "Play Forest"])

        let first = try XCTUnwrap(undo.choices().last)
        let step = try await driver.takeBack(first.id) { url in try await engine.restore(url) }
        XCTAssertEqual(step.label, "Play Forest")
        XCTAssertEqual(session.matchID, poll.matchID)
        XCTAssertEqual(session.snapshot?.promptEnvelopeV2?.id, "1-0", "The first decision is asked again, with a new token")
        XCTAssertFalse(session.isWorking); XCTAssertFalse(session.isClosing)
        XCTAssertTrue(undo.choices().isEmpty)
        XCTAssertEqual(session.snapshot?.log.last?.message, "You took back a play.")
        // And the game goes on from there.
        try await pass("Play Island")
        try await wait(for: "1-1")
        XCTAssertEqual(undo.choices().map(\.label).count, 1)

        await engine.failRestores()
        for _ in 0..<400 where undo.current == nil { try await Task.sleep(for: .milliseconds(5)) }
        let island = try XCTUnwrap(undo.choices().first)
        await XCTAssertThrowsAsync(GameUndoError.gameLost) { _ = try await driver.takeBack(island.id) { url in try await engine.restore(url) } }
        XCTAssertFalse(session.isWorking, "A game that can't be put back can still be left")
        driver.stop()
        try await session.close()
    }

    func testFastAndRelaxedChangeOnlyWhatTheOthersDo() {
        let theirs = BoardFXEvent.spellCast(stackID: "s", name: "Path to Exile", controllerID: "b", tint: .white, weight: .spell)
        let mine = BoardFXEvent.spellCast(stackID: "m", name: "Path to Exile", controllerID: "a", tint: .white, weight: .spell)
        func seconds(_ event: BoardFXEvent, _ speed: GameSpeed) -> Double {
            BoardFXScheduler.schedule([event], level: .full, pace: .arena, viewerID: "a", speed: speed)[0].duration
        }
        XCTAssertEqual(seconds(theirs, .standard), 1.6, accuracy: 0.001)
        XCTAssertEqual(seconds(theirs, .fast), 0.8, accuracy: 0.001)
        XCTAssertEqual(seconds(theirs, .relaxed), 2.4, accuracy: 0.001)
        XCTAssertEqual(seconds(mine, .relaxed), seconds(mine, .fast), accuracy: 0.001)
        XCTAssertEqual(GameSpeed.resolved("hyper"), .standard)
    }

    func testACardReportSaysWhatWasOnTheTable() throws {
        let poll = try fixture("2p-priority")
        let snapshot = try OnDeviceSnapshotAdapter.snapshot(poll, expectedSeatID: poll.seatID, log: [])
        let table = CardReport.table(snapshot, engine: "0ca4e5bd559aa63649d8")
        XCTAssertTrue(table.hasPrefix("Turn \(snapshot.turn)"), table)
        XCTAssertTrue(table.contains("engine 0ca4e5bd55"), table)
        XCTAssertTrue(table.contains("\nMe (") && table.contains("\nOpponent 1 ("), table)
        for player in snapshot.players { XCTAssertFalse(table.contains(player.displayName ?? "\u{0}"), "No player names in a report") }
        XCTAssertNil(CardReport().message(table: table), "A report is about a card")
        XCTAssertNil(CardReport(card: "Sol Ring", problem: .other).message(table: table), "Something else needs a word")
        let report = CardReport(card: "Sol Ring", problem: .wrongEffect, note: " Made one mana. ")
        XCTAssertEqual(try XCTUnwrap(report.message(table: "T")), "Card: Sol Ring\nProblem: wrongEffect\nMade one mana.\nT")
        XCTAssertEqual(CardReport(card: "Sol Ring", includesTable: false).message(table: "T"), "Card: Sol Ring\nProblem: noTrigger")
        XCTAssertNotNil(FeedbackDraft.params(kind: "bug", message: try XCTUnwrap(report.message(table: table)), contact: "", platform: "ios",
                                             version: "0.1.1", build: "88", device: "iPhone"))
    }

    private func fixture(_ name: String) throws -> MatchPoll {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle(for: Self.self)
        #endif
        let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "json", subdirectory: "OnDevice"))
        return try MatchPoll(try MagicMobileOnDevice.JSONValue.decode(Data(contentsOf: url)))
    }

    private func XCTAssertThrowsAsync(_ expected: GameUndoError, _ body: () async throws -> Void, line: UInt = #line) async {
        do { try await body(); XCTFail("Expected \(expected)", line: line) }
        catch { XCTAssertEqual(error as? GameUndoError, expected, line: line) }
    }
}

/// TEST-ONLY: decisions "life-step". A save is written a moment after it is asked for, as the engine's idle wait does, and a
/// restore starts a new life at the saved step with its revisions from the start.
private actor UndoEngine: EngineTransport {
    private let base: [String: MagicMobileOnDevice.JSONValue]
    private let checkpoint: URL
    private var life = 0, step = 0, revision: Int64, sequence: Int64 = 0
    private var savedStep: Int?, armed = false, immediate = false, broken = false

    init(poll: MagicMobileOnDevice.JSONValue, checkpoint: URL) {
        base = poll.object!; self.checkpoint = checkpoint; revision = poll["revision"]!.integer!
    }
    func saveAtOnce() { immediate = true; savedStep = nil; armed = false }
    func failRestores() { broken = true }

    func restore(_ url: URL) throws -> String {
        guard !broken else { throw EngineError.rejected(code: "checkpoint_corrupt", message: "") }
        step = Int(String(decoding: try Data(contentsOf: url), as: UTF8.self))!
        life += 1; revision = 1; savedStep = nil; armed = false
        return base["matchId"]!.string!
    }

    private func write() throws {
        try Data("\(step)".utf8).write(to: checkpoint, options: .atomic)
        sequence += 1; savedStep = step; armed = false
    }

    func request(_ data: Data) async throws -> Data {
        let request = try MagicMobileOnDevice.JSONValue.decode(data)
        let result: MagicMobileOnDevice.JSONValue
        switch request["op"]?.string {
        case "checkpoint":
            // Armed by the first request, written by the next one; at once when told to.
            if savedStep != step, armed || immediate { try write() }
            if savedStep == step {
                result = .object(["state": .string("saved"), "checkpoint": .object([
                    "sequence": .integer(sequence), "savedAtMillis": .integer(1), "turn": .integer(1), "bytes": .integer(1), "writeMillis": .integer(5)])])
            } else { armed = true; result = .object(["state": .string("pending"), "waitingFor": .string("engine")]) }
        case "poll":
            var poll = base, prompt = base["prompt"]!.object!
            poll["revision"] = .integer(revision)
            // A restored match's mailbox starts empty: none of the old match's events come back.
            if life > 0 { poll["events"] = .array([]) }
            prompt["promptId"] = .string("\(life)-\(step)"); prompt["revision"] = .integer(revision)
            poll["prompt"] = .object(prompt)
            result = .object(poll)
        default:
            step += 1; revision += 1
            result = .object(["status": .string("queued")])
        }
        return try MagicMobileOnDevice.JSONValue.object(["protocol": .integer(1), "ok": .bool(true), "result": result]).encoded()
    }
}
