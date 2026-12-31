import Foundation
import MagicMobileOnDevice

/// Undo in a solo game against the AI (Caleb, 2026-12-30). The engine already saves a solo game on request at the player's
/// own priority decisions (GameResume.swift, docs/PROTOCOL.md "Save/resume checkpoints"); this keeps the save made before
/// each play as a step back. Taking a play back restores that save in the same engine: hands, libraries, the board and the
/// shuffle are exactly as they were, so a draw can't be rerolled.
///
/// Never in Ranked, a lesson, or a game with other people. The files hold every hand and library, so they stay beside the
/// game's own save and go when the game ends.
struct UndoStep: Equatable, Identifiable {
    let id: Int
    let url: URL
    let turn: Int64
    /// What the player did from here: "Cast Sol Ring", then anything more they did before the next save.
    var plays: [String] = []

    /// "Cast Sol Ring", or "Tap Forest +2".
    var label: String { plays.count > 1 ? "\(plays[0]) +\(plays.count - 1)" : plays.first ?? "" }
}

@MainActor
final class GameUndo: ObservableObject {
    /// Steps kept; the oldest goes first. A save is a few hundred kilobytes.
    static let limit = 30
    /// A write this quick is never felt, so every decision keeps its own step.
    static let quickWrite: Int64 = 100
    /// Past that, the share of a game the engine may spend writing saves: a write that took 300 ms is followed by about seven
    /// seconds before the next. (An iPhone 16 Pro Max writes one in about 25 ms, measured 2026-12-30; an older phone may not.)
    static let writeShare = 0.03

    /// The answered decisions, oldest first; the last is what Undo takes back.
    @Published private(set) var steps: [UndoStep] = []
    @Published private(set) var isBusy = false
    /// The decision on the table, saved but not answered yet.
    private(set) var current: (promptID: String, step: UndoStep)?
    private(set) var isOn = false
    private var directory: URL?
    private var source: URL?
    private var nextID = 0
    private var askedPromptID: String?
    private var lastWriteMillis: Int64 = 0
    /// When the next save may be asked for, on the system's clock.
    private var nextSave: TimeInterval = 0
    private let files = FileManager.default

    /// The plays offered, newest first.
    func choices(_ count: Int = 4) -> [UndoStep] { isOn ? Array(steps.suffix(count).reversed()) : [] }

    /// A solo game that may be undone started. `checkpoint` is where the engine writes its save.
    func begin(checkpoint: URL) {
        end()
        let folder = checkpoint.deletingLastPathComponent().appendingPathComponent(Self.folder, isDirectory: true)
        try? files.removeItem(at: folder)
        guard (try? files.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { return }
        directory = folder; source = checkpoint; isOn = true
    }

    /// The game ended, was left, or can't be undone: every step goes.
    func end() {
        if let directory { try? files.removeItem(at: directory) }
        directory = nil; source = nil; isOn = false; isBusy = false
        if !steps.isEmpty { steps = [] }
        current = nil; askedPromptID = nil; lastWriteMillis = 0; nextSave = 0; nextID = 0
    }

    nonisolated static let folder = "undo"

    /// Whether to ask the engine for a save at this decision: once each, and no sooner than the last write has paid for. A play
    /// from a decision without one joins the step before it.
    func shouldSave(promptID: String, now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        guard isOn, !isBusy, askedPromptID != promptID, current?.promptID != promptID, now >= nextSave else { return false }
        askedPromptID = promptID
        return true
    }

    /// This decision still has no save: worth one last look before its answer goes out.
    func isUnsaved(_ promptID: String) -> Bool { isOn && !isBusy && askedPromptID == promptID && current?.promptID != promptID }

    /// The engine saved the decision still on the table. The file is linked, not copied: the engine's next save replaces the
    /// name, never this one's contents.
    func saved(promptID: String, checkpoint: EngineCheckpoint, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard isOn, !isBusy, current?.promptID != promptID, let directory, let source else { return }
        lastWriteMillis = checkpoint.writeMillis ?? 0
        nextSave = now + Double(max(0, lastWriteMillis - Self.quickWrite)) / 1000 / Self.writeShare
        nextID += 1
        let url = directory.appendingPathComponent("\(nextID).checkpoint")
        guard link(source.path, url.path) == 0 else { return }
        drop(current?.step)
        current = (promptID, UndoStep(id: nextID, url: url, turn: checkpoint.turn))
    }

    /// An answer to an ordinary priority went out. The player's own play becomes a step; a pass the app made for them
    /// doesn't. A play from a decision the engine had not saved (it saves once per priority, so a spell cast after tapping
    /// lands by hand has none) joins the step before it, and goes back with it.
    func answered(promptID: String, label: String, automatic: Bool) {
        guard isOn else { return }
        if let current, current.promptID == promptID {
            self.current = nil
            guard !automatic else { return drop(current.step) }
            var step = current.step
            step.plays = [label]
            steps.append(step)
            while steps.count > Self.limit { drop(steps.removeFirst()) }
        } else if !automatic, !steps.isEmpty {
            steps[steps.count - 1].plays.append(label)
        }
    }

    /// Takes back the play with this step's ID (the last one by default) and everything after it. `restore` puts the engine back to the save at the path it is given (the engine's own save
    /// file, so later saves keep going there). When that save can't be read, the decision on the table is put back instead.
    /// Returns the step taken back.
    func undo(_ id: Int? = nil, restore: (_ checkpoint: URL) async throws -> Void) async throws -> UndoStep {
        guard isOn, !isBusy, let source,
              let index = id.map({ id in steps.firstIndex { $0.id == id } }) ?? steps.indices.last else { throw GameUndoError.nothingToUndo }
        let step = steps[index]
        isBusy = true
        defer { isBusy = false }
        do {
            try place(step.url, at: source)
            try await restore(source)
        } catch {
            guard let current, (try? place(current.step.url, at: source)) != nil else { throw GameUndoError.gameLost }
            do { try await restore(source) } catch { throw GameUndoError.gameLost }
            drop(current.step); self.current = nil; askedPromptID = nil
            throw GameUndoError.couldNotUndo
        }
        steps[index...].forEach(drop)
        steps.removeSubrange(index...)
        drop(current?.step)
        current = nil; askedPromptID = nil; nextSave = 0
        return step
    }

    /// Puts a step's file where the engine reads and writes: linked beside it first, then renamed over it in one move.
    private func place(_ file: URL, at target: URL) throws {
        let temporary = URL(fileURLWithPath: target.path + ".undo")
        try? files.removeItem(at: temporary)
        guard link(file.path, temporary.path) == 0, rename(temporary.path, target.path) == 0 else {
            throw GameUndoError.couldNotUndo
        }
    }

    private func drop(_ step: UndoStep?) {
        if let step { try? files.removeItem(at: step.url) }
    }
}

enum GameUndoError: LocalizedError, Equatable {
    case nothingToUndo, couldNotUndo, gameLost

    var errorDescription: String? {
        switch self {
        case .nothingToUndo: return String(localized: "There is nothing to undo.")
        case .couldNotUndo: return String(localized: "That play couldn't be taken back. The game goes on.")
        case .gameLost: return String(localized: "The game couldn't be put back together. Leave it to start another.")
        }
    }
}

/// Keeps the history in step with a live game: asks the engine to save each decision as it comes to the player, notes the
/// plays, and takes them back.
@MainActor
final class GameUndoDriver {
    private let history: GameUndo
    private let session: OnDeviceSession
    /// Asks the engine to save the decision it is parked on, without waiting.
    private let requestSave: () async throws -> EngineCheckpointResult
    private var saving: Task<Void, Never>?
    /// When to look for the save, in milliseconds after the decision came up. The engine writes from its answer wait, which
    /// it checks about every 250 ms. Engine calls run one after another, so none of these waits inside the engine: a tap in
    /// the meantime is never held up.
    static let looks = [60, 280, 200, 300, 500, 900]

    init(history: GameUndo, session: OnDeviceSession, requestSave: @escaping () async throws -> EngineCheckpointResult) {
        self.history = history; self.session = session; self.requestSave = requestSave
        session.undoHooks = .init(
            waiting: { [weak self] prompt, _ in self?.save(prompt.id) },
            // The last look before the answer goes out, for a play made faster than the first ones.
            answering: { [weak self] prompt in
                guard let self, self.history.isUnsaved(prompt.id) else { return }
                _ = await self.keepSave(prompt.id)
            },
            answered: { [weak self] prompt, label, automatic in
                self?.saving?.cancel()
                self?.history.answered(promptID: prompt.id, label: label, automatic: automatic)
            })
    }

    func stop() {
        saving?.cancel(); saving = nil
        session.undoHooks = nil
    }

    private func save(_ promptID: String) {
        guard history.shouldSave(promptID: promptID) else { return }
        saving?.cancel()
        saving = Task { [weak self] in
            for wait in Self.looks {
                try? await Task.sleep(for: .milliseconds(wait))
                guard let self, !Task.isCancelled, self.session.isWaiting(on: promptID) else { return }
                if await self.keepSave(promptID) { return }
            }
        }
    }

    /// True once there is nothing more to wait for: the decision is saved and kept, or it can't be saved.
    private func keepSave(_ promptID: String) async -> Bool {
        guard let result = try? await requestSave() else { return true }
        switch result {
        case .saved(let checkpoint):
            // The engine says "saved" only of the decision it is parked on, which is this one while it is unanswered.
            if session.isWaiting(on: promptID) { history.saved(promptID: promptID, checkpoint: checkpoint) }
            return true
        case .waitingForEngine: return false
        case .waitingForPlayer, .failed, .over, .unavailable: return true
        }
    }

    /// Takes back a play and everything after it. `rewind` puts the engine back to the save at the path it is given and
    /// returns the match's ID. When the play can't be taken back, the game goes on where it was and this throws.
    func takeBack(_ id: Int, rewind: @escaping (_ checkpoint: URL) async throws -> String) async throws -> UndoStep {
        saving?.cancel()
        do {
            let step = try await history.undo(id) { [session] checkpoint in
                try await session.rewind { try await rewind(checkpoint) }
            }
            try await session.resumeAfterRewind()
            return step
        } catch GameUndoError.couldNotUndo {
            try await session.resumeAfterRewind()
            throw GameUndoError.couldNotUndo
        }
    }
}

/// The decisions worth a step back: this seat's own ordinary priority, not yet answered.
enum GameUndoRules {
    static func saves(_ prompt: EnginePrompt?) -> Bool {
        guard let prompt, !prompt.submitted else { return false }
        return isPriority(prompt)
    }

    static func isPriority(_ prompt: EnginePrompt) -> Bool {
        prompt.kind == "SELECT" && prompt.payload["selectMode"]?.string == "priority"
    }

    /// Ranked is the same for everyone, and a lesson plays its recording.
    static func allows(mode: PlayMode?) -> Bool { mode != .ranked }
}
