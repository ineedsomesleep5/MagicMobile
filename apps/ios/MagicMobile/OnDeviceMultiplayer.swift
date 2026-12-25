import Foundation
import MagicMobileOnDevice

struct OnDeviceMultiplayerAISeatDescriptor {
    let deck: MagicMobileOnDevice.JSONValue
    let skill: Int

    init(deck: MagicMobileOnDevice.JSONValue, skill: Int) {
        self.deck = deck
        self.skill = skill
    }
}

/// IDs come exclusively from GKMatch.players and GKLocalPlayer, never packet fields.
struct OnDeviceMultiplayerLobby {
    enum HandshakeFailure: Error, LocalizedError {
        case differentBuild
        case differentSettings
        var errorDescription: String? {
            switch self {
            case .differentBuild: return "Players have different MagicMobile builds. Update every device to the same build and try again."
            case .differentSettings: return "The host’s AI settings changed or a peer did not confirm them. Start a new match."
            }
        }
    }
    let peerIDs: [String]
    let localPeerID: String
    /// A guest replaces its candidate settings only after a valid offer from the authenticated host.
    private(set) var aiSettings: MagicMobileOnDevice.JSONValue
    private(set) var acceptedHostSettings: Bool
    var hostID: String { peerIDs[0] }
    private(set) var submissions: [String: MagicMobileOnDevice.JSONValue] = [:]
    var isReady: Bool { submissions.count == peerIDs.count }

    init(peerIDs: [String], localPeerID: String, aiSeats: [OnDeviceMultiplayerAISeatDescriptor] = []) throws {
        guard (2...4).contains(peerIDs.count), Set(peerIDs).count == peerIDs.count,
              peerIDs.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 256 }), peerIDs.contains(localPeerID) else {
            throw EngineError.invalidMessage("Game Center must connect 2–4 distinct authenticated players.")
        }
        self.peerIDs = peerIDs.sorted()
        self.localPeerID = localPeerID
        self.aiSettings = try Self.makeAISettings(seats: aiSeats, humanCount: peerIDs.count)
        self.acceptedHostSettings = localPeerID == peerIDs.sorted()[0]
    }

    static func makeAISettings(seats: [OnDeviceMultiplayerAISeatDescriptor], humanCount: Int) throws -> MagicMobileOnDevice.JSONValue {
        let value: MagicMobileOnDevice.JSONValue = .object([
            "count": .integer(Int64(seats.count)),
            "seats": .array(seats.map { .object(["deck": $0.deck, "skill": .integer(Int64($0.skill))]) })
        ])
        try validateAISettings(value, humanCount: humanCount)
        return value
    }

    static func validateAISettings(_ value: MagicMobileOnDevice.JSONValue, humanCount: Int) throws {
        guard let fields = value.object, Set(fields.keys) == ["count", "seats"],
              let count = fields["count"]?.integer, let seats = fields["seats"]?.array,
              count == Int64(seats.count), (2...4).contains(humanCount), humanCount + seats.count <= 4 else {
            throw EngineError.invalidMessage("A Game Center match needs 2–4 total human and AI seats, with AI skill from 1–10.")
        }
        for seat in seats {
            guard let fields = seat.object, Set(fields.keys) == ["deck", "skill"],
                  let deck = fields["deck"], let skill = fields["skill"]?.integer,
                  (1...10).contains(skill) else { throw EngineError.invalidMessage("Invalid AI seat deck or skill.") }
            try validateSubmission(.object(["name": .string("AI"), "deck": deck]))
        }
    }

    func seatID(for authenticatedPeerID: String) throws -> String {
        guard let index = peerIDs.firstIndex(of: authenticatedPeerID) else { throw EngineError.unboundPeer }
        return "player\(index + 1)"
    }

    func verifyHandshake(_ value: MagicMobileOnDevice.JSONValue, from authenticatedPeerID: String,
                         identity: BuildIdentity, epoch: UUID?) throws -> UUID {
        _ = try seatID(for: authenticatedPeerID)
        guard let fields = value.object, let type = fields["type"]?.string,
              ["offer", "submission", "start"].contains(type) else { throw EngineError.incompatibleBuild }
        let keys: Set<String> = type == "submission" ? ["type", "epoch", "build", "roster", "aiSettings", "player"] :
            type == "start" ? ["type", "epoch", "build", "roster", "aiSettings", "matchId", "seatNames", "roll"] : ["type", "epoch", "build", "roster", "aiSettings"]
        guard Set(fields.keys) == keys,
              value["roster"] == .array(peerIDs.map(MagicMobileOnDevice.JSONValue.string)),
              let epochString = value["epoch"]?.string, let incomingEpoch = UUID(uuidString: epochString),
              epoch.map({ $0 == incomingEpoch }) ?? (type == "offer") else { throw EngineError.incompatibleBuild }
        if type == "submission" {
            guard localPeerID == hostID, authenticatedPeerID != hostID else { throw EngineError.unboundPeer }
        } else {
            guard localPeerID != hostID, authenticatedPeerID == hostID else { throw EngineError.unboundPeer }
        }
        guard let build = value["build"]?.object,
              Set(build.keys) == ["protocolVersion", "upstreamCommit", "catalogueHash", "adapterVersion"],
              build["protocolVersion"]?.integer != nil,
              build["upstreamCommit"]?.string != nil, build["catalogueHash"]?.string != nil,
              build["adapterVersion"]?.string != nil else { throw EngineError.incompatibleBuild }
        guard let proposedSettings = value["aiSettings"] else { throw EngineError.incompatibleBuild }
        try Self.validateAISettings(proposedSettings, humanCount: peerIDs.count)
        if type == "submission" {
            guard let player = value["player"] else { throw EngineError.incompatibleBuild }
            try Self.validateSubmission(player)
        } else if type == "start" {
            guard let matchID = value["matchId"]?.string, UUID(uuidString: matchID) != nil else {
                throw EngineError.incompatibleBuild
            }
            let names = try Self.validatedSeatNames(value["seatNames"], totalSeats: peerIDs.count + (proposedSettings["seats"]?.array?.count ?? 0))
            guard let roll = value["roll"] else { throw EngineError.incompatibleBuild }
            _ = try OnDeviceStartingRoll(roll, seatIDs: (1...names.count).map { "player\($0)" })
        }
        // Only a well-formed handshake from the expected authenticated peer and
        // current epoch may end the lobby with an actionable mismatch explanation.
        guard value["build"] == identity.json else { throw HandshakeFailure.differentBuild }
        if type != "offer" || acceptedHostSettings {
            guard acceptedHostSettings, proposedSettings == aiSettings else { throw HandshakeFailure.differentSettings }
        }
        return incomingEpoch
    }

    mutating func acceptHostOffer(_ value: MagicMobileOnDevice.JSONValue) throws {
        guard localPeerID != hostID, let settings = value["aiSettings"] else { throw EngineError.unboundPeer }
        if acceptedHostSettings && settings != aiSettings { throw HandshakeFailure.differentSettings }
        aiSettings = settings
        acceptedHostSettings = true
    }

    var hostAISeatSummary: String {
        guard let seats = aiSettings["seats"]?.array, !seats.isEmpty else { return "Host chose no AI seats." }
        let details = seats.enumerated().map { index, seat in
            let title = seat["deck"]?["name"]?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let safeTitle = !title.isEmpty && !title.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
                ? title : "selected deck"
            return "AI \(index + 1): \(safeTitle), skill \(seat["skill"]?.integer ?? 0)"
        }
        return "Host chose \(seats.count) AI seat\(seats.count == 1 ? "" : "s"): \(details.joined(separator: "; "))."
    }

    /// Complete once every authenticated human has submitted a deck.
    var seatNames: [String: String] {
        guard isReady else { return [:] }
        let humans: [(String, String)] = peerIDs.enumerated().compactMap { index, peer in
            guard let name = submissions[peer]?["name"]?.string else { return nil }
            return ("player\(index + 1)", name)
        }
        guard humans.count == peerIDs.count else { return [:] }
        let bots: [(String, String)] = (aiSettings["seats"]?.array ?? []).enumerated().map { index, _ in
            ("player\(peerIDs.count + index + 1)", "AI \(index + 1)")
        }
        return Self.uniqueSeatNames(humans + bots)
    }

    private static func uniqueSeatNames(_ seats: [(String, String)]) -> [String: String] {
        let trimmed = seats.map { $0.1.trimmingCharacters(in: .whitespacesAndNewlines) }
        let key: (String) -> String = { $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")) }
        let counts = Dictionary(trimmed.map { (key($0), 1) }, uniquingKeysWith: +)
        let suffixed: (String, String) -> String = { name, seatID in
            let suffix = " (\(seatID))"
            return String(name.prefix(40 - suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines) + suffix
        }
        var names = seats.enumerated().map { index, seat in
            counts[key(trimmed[index]), default: 0] > 1 ? suffixed(trimmed[index], seat.0) : trimmed[index]
        }
        if Set(names.map(key)).count != names.count {
            names = seats.enumerated().map { index, seat in suffixed(trimmed[index], seat.0) }
        }
        return Dictionary(uniqueKeysWithValues: zip(seats.map { $0.0 }, names))
    }

    static func validatedSeatNames(_ value: MagicMobileOnDevice.JSONValue?, totalSeats: Int) throws -> [String: String] {
        guard let fields = value?.object, fields.count == totalSeats,
              Set(fields.keys) == Set((1...totalSeats).map { "player\($0)" }) else { throw EngineError.incompatibleBuild }
        var names: Set<String> = []
        var result: [String: String] = [:]
        for (seatID, nameValue) in fields {
            guard let name = nameValue.string, !name.isEmpty, name == name.trimmingCharacters(in: .whitespacesAndNewlines),
                  name.count <= 40, !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
                throw EngineError.incompatibleBuild
            }
            let key = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            guard names.insert(key).inserted else { throw EngineError.incompatibleBuild }
            result[seatID] = name
        }
        return result
    }

    static func validateSubmission(_ value: MagicMobileOnDevice.JSONValue) throws {
        guard try value.encoded().count <= 64 * 1024,
              let fields = value.object, Set(fields.keys) == ["name", "deck"],
              let name = fields["name"]?.string, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name.count <= 40, !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              let deck = fields["deck"]?.object,
              Set(deck.keys).isSubset(of: ["name", "main", "commanders", "companions", "format"]),
              // A Commander Draft table's decks play in the engine's "draft" format (DraftRoom); nothing else may be named.
              deck["format"] == nil || deck["format"]?.string == "draft",
              let main = deck["main"]?.array, let commanders = deck["commanders"]?.array else {
            throw EngineError.invalidMessage("Invalid player name or resolved deck. Names must contain 1–40 characters.")
        }
        if let name = deck["name"], name.string == nil || (name.string?.count ?? 0) > 200 {
            throw EngineError.invalidMessage("Invalid deck name.")
        }
        if let companions = deck["companions"], companions.array == nil {
            throw EngineError.invalidMessage("Invalid companion list.")
        }
        // Resource bounds only; XMage owns Commander legality, including special deck sizes.
        let rows = main + commanders + (deck["companions"]?.array ?? [])
        guard rows.count <= 2000 else { throw EngineError.messageTooLarge }
        var total: Int64 = 0
        for row in rows {
            guard let fields = row.object,
                  Set(fields.keys).isSubset(of: ["name", "setCode", "collectorNumber", "count"]),
                  let count = fields["count"]?.integer, (1...2000).contains(count),
                  let set = fields["setCode"]?.string, !set.isEmpty, set.utf8.count <= 64,
                  let number = fields["collectorNumber"]?.string, !number.isEmpty, number.utf8.count <= 64 else {
                throw EngineError.invalidMessage("Deck must contain resolved compiled printings.")
            }
            if let name = fields["name"], name.string == nil || (name.string?.utf8.count ?? 0) > 512 {
                throw EngineError.invalidMessage("Invalid printing name.")
            }
            total += count
            guard total <= 2000 else { throw EngineError.messageTooLarge }
        }
    }

    /// Public commander names from a validated submission, for the match room.
    static func commanderNames(_ submission: MagicMobileOnDevice.JSONValue?) -> [String] {
        (submission?["deck"]?["commanders"]?.array ?? []).compactMap { $0["name"]?.string }
            .filter { !$0.isEmpty && $0.count <= 200 && !$0.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) }
    }

    /// Host → guests: who has readied up (submitted a deck) and their commanders.
    func readyPacket(epoch: UUID) throws -> MagicMobileOnDevice.JSONValue {
        guard localPeerID == hostID else { throw EngineError.unboundPeer }
        let players: [MagicMobileOnDevice.JSONValue] = peerIDs.compactMap { peer in
            guard let submission = submissions[peer] else { return nil }
            return .object(["id": .string(peer),
                            "commanders": .array(Self.commanderNames(submission).map(MagicMobileOnDevice.JSONValue.string))])
        }
        return .object(["type": .string("ready"), "epoch": .string(epoch.uuidString), "players": .array(players)])
    }

    /// Guest side: only the authenticated host's well-formed roster for this lobby.
    func acceptReadyPacket(_ value: MagicMobileOnDevice.JSONValue, from authenticatedPeerID: String) throws -> [String: [String]] {
        guard localPeerID != hostID, authenticatedPeerID == hostID,
              let fields = value.object, Set(fields.keys) == ["type", "epoch", "players"],
              let players = fields["players"]?.array, players.count <= peerIDs.count else { throw EngineError.unboundPeer }
        var result: [String: [String]] = [:]
        for player in players {
            guard let row = player.object, Set(row.keys) == ["id", "commanders"],
                  let id = row["id"]?.string, peerIDs.contains(id), result[id] == nil,
                  let commanders = row["commanders"]?.array, commanders.count <= 4 else { throw EngineError.unboundPeer }
            let names = commanders.compactMap(\.string)
            guard names.count == commanders.count,
                  names.allSatisfy({ !$0.isEmpty && $0.count <= 200 && !$0.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) })
            else { throw EngineError.unboundPeer }
            result[id] = names
        }
        return result
    }

    var submittedPeers: Set<String> { Set(submissions.keys) }

    mutating func submit(_ value: MagicMobileOnDevice.JSONValue, from authenticatedPeerID: String) throws {
        _ = try seatID(for: authenticatedPeerID)
        try Self.validateSubmission(value)
        if let previous = submissions[authenticatedPeerID], previous != value {
            throw EngineError.invalidMessage("A player changed their submitted lobby deck.")
        }
        submissions[authenticatedPeerID] = value
    }

    func configuration() throws -> MagicMobileOnDevice.JSONValue {
        guard localPeerID == hostID, isReady else { throw EngineError.invalidMessage("The host is waiting for every player’s deck.") }
        let names = seatNames
        guard names.count == peerIDs.count + (aiSettings["seats"]?.array?.count ?? 0) else { throw EngineError.unboundPeer }
        let humans = try peerIDs.map { peer -> MagicMobileOnDevice.JSONValue in
            guard let submitted = submissions[peer], let deck = submitted["deck"] else {
                throw EngineError.unboundPeer
            }
            let seatID = try seatID(for: peer)
            guard let resolvedName = names[seatID] else { throw EngineError.unboundPeer }
            return .object(["seatId": .string(seatID), "controller": .string("human"), "name": .string(resolvedName), "deck": deck])
        }
        guard let aiSeats = aiSettings["seats"]?.array else { throw EngineError.incompatibleBuild }
        let ais: [MagicMobileOnDevice.JSONValue] = try aiSeats.enumerated().map { index, seat in
            guard let deck = seat["deck"], let skill = seat["skill"] else { throw EngineError.incompatibleBuild }
            let seatID = "player\(peerIDs.count + index + 1)"
            guard let resolvedName = names[seatID] else { throw EngineError.unboundPeer }
            return .object(["seatId": .string(seatID), "controller": .string("ai"),
                            "name": .string(resolvedName), "deck": deck, "aiSkill": skill])
        }
        return .object(["seats": .array(humans + ais)])
    }
}

struct OnDeviceMultiplayerEndpoint {
    let client: EngineClient
    let matchID: String
    let seatID: String
    let isHost: Bool
    /// Pass to `OnDeviceSession.attach(table:)`: revision notices and "Waiting for <host>…".
    let table: OnDeviceTableLink
}

/// A host request that got no answer in time. The request may still run on the host, so only
/// polls and hello, which change nothing, are retried automatically.
struct OnDeviceHostUnavailable: LocalizedError, Equatable {
    var errorDescription: String? { "The host did not answer in time. Keep every player’s app in the foreground." }
}

/// One seat at a relay table, as the relay reports it.
struct RelayPeer: Equatable, Sendable {
    let id: String
    let name: String
    let connected: Bool
}

/// What the apps say to the cross-play relay besides packets (services/table-relay/README.md).
enum RelayWire {
    /// Offered on every table socket; the relay answers with it.
    static let socketProtocol = "magicmobile.1"

    /// The host key or resume token travels as a subprotocol, so it never appears in the socket URL.
    static func socketProtocols(hostKey: String?, resume: String?) -> [String] {
        [socketProtocol] + (hostKey.map { ["magicmobile.key.\($0)"] } ?? []) + (resume.map { ["magicmobile.resume.\($0)"] } ?? [])
    }

    /// What to show when the relay does not open a table: its own message, else a plain one.
    static func createFailureMessage(status: Int?, message: String?) -> String {
        if let message = message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty { return message }
        return status == 429 ? "You opened several tables in the last minute. Wait a minute, then try again."
            : "The table service could not open a table. Try again."
    }

    /// The host turns a joiner away; the relay honors it only while the table is still filling.
    static func removeFrame(peerID: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: ["t": "remove", "id": peerID], options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}

/// A relay table that is still filling: who has joined, in seat order.
struct RelayWaitingSeat: Equatable, Identifiable {
    let id: String
    let name: String
    let connected: Bool
    let isHost: Bool
    let isLocal: Bool
    /// Only the host may remove a joiner, and only until the table is full: then every phone opens the match room.
    let removable: Bool

    static func seats(peers: [RelayPeer], localPeerID: String?, full: Bool) -> [RelayWaitingSeat] {
        let sorted = peers.sorted { $0.id < $1.id }
        guard let hostID = sorted.first?.id else { return [] }
        return sorted.map { peer in
            RelayWaitingSeat(id: peer.id, name: peer.name, connected: peer.connected, isHost: peer.id == hostID,
                             isLocal: peer.id == localPeerID, removable: localPeerID == hostID && !full && peer.id != hostID)
        }
    }
}

#if DEBUG
import os

/// Debug-only table traffic log (subsystem com.calebfeliciano.magicmobile, category table).
enum OnDeviceTableLog {
    static let logger = Logger(subsystem: "com.calebfeliciano.magicmobile", category: "table")
}
#endif

/// Host → guest: "the game moved to `revision`; poll when you can." Tiny, idempotent and safe to
/// drop: a guest that misses one still polls on its heartbeat, and nothing ever queues for it.
enum OnDeviceRevisionNotice {
    static func packet(epoch: UUID, revision: Int64) -> MagicMobileOnDevice.JSONValue {
        .object(["type": .string("revision"), "epoch": .string(epoch.uuidString), "revision": .integer(revision)])
    }

    /// The announced revision of a notice whose epoch the caller already checked.
    static func revision(from value: MagicMobileOnDevice.JSONValue) throws -> Int64 {
        guard let fields = value.object, Set(fields.keys) == ["type", "epoch", "revision"],
              fields["type"]?.string == "revision", let revision = fields["revision"]?.integer, revision >= 0 else {
            throw EngineError.invalidMessage("Invalid revision notice.")
        }
        return revision
    }
}

/// Correlations bind replies to their authenticated sender, epoch and original sequence.
/// The engine command's requestId is forwarded unchanged, including on caller retries.
@MainActor
final class OnDeviceRemoteEngineTransport: EngineTransport {
    typealias SendPacket = @MainActor @Sendable (Data, String) throws -> Void
    private struct Pending {
        let sequence: UInt64
        let continuation: CheckedContinuation<MagicMobileOnDevice.JSONValue, Error>
        let timeout: Task<Void, Never>
    }
    private let hostID: String, matchID: String, seatID: String
    private let epoch: UUID, send: SendPacket, timeoutNanoseconds: UInt64
    private var sequence: UInt64 = 0
    private var pending: [UUID: Pending] = [:]
    private var closed = false
    private var ready = false

    init(hostID: String, matchID: String, seatID: String, epoch: UUID,
         timeoutNanoseconds: UInt64 = 15_000_000_000, send: @escaping SendPacket) {
        self.hostID = hostID; self.matchID = matchID; self.seatID = seatID
        self.epoch = epoch; self.timeoutNanoseconds = timeoutNanoseconds; self.send = send
    }

    func hello(identity: BuildIdentity) async throws {
        let result = try await exchange(operation: "hello", payload: identity.json)
        guard result["seatId"]?.string == seatID, result["build"] == identity.json else { throw EngineError.incompatibleBuild }
        ready = true
    }

    func request(_ data: Data) async throws -> Data {
        guard ready, !closed else { throw EngineError.invalidMessage("Multiplayer connection is not ready.") }
        let value = try MagicMobileOnDevice.JSONValue.decode(data)
        guard let fields = value.object, fields["protocol"]?.integer == 1,
              fields["matchId"]?.string == matchID, fields["viewerId"]?.string == seatID,
              let operation = fields["op"]?.string else { throw EngineError.unboundPeer }
        let payload: MagicMobileOnDevice.JSONValue
        switch operation {
        case "poll":
            guard Set(fields.keys) == ["protocol", "op", "matchId", "viewerId", "after"],
                  let after = fields["after"]?.integer, after >= 0 else { throw EngineError.invalidMessage("Invalid remote poll.") }
            payload = .object(["after": .integer(after)])
        case "respond":
            guard Set(fields.keys) == ["protocol", "op", "matchId", "viewerId", "command"], let command = fields["command"] else {
                throw EngineError.invalidMessage("Invalid remote response.")
            }
            payload = command
        case "concede":
            // The host's router concedes only this peer's bound seat.
            guard Set(fields.keys) == ["protocol", "op", "matchId", "viewerId"] else {
                throw EngineError.invalidMessage("Invalid remote concede.")
            }
            payload = .object([:])
        default: throw EngineError.invalidMessage("Only the host may create or close the native match.")
        }
        let result = try await exchange(operation: operation, payload: payload)
        if operation == "poll" {
            guard result["matchId"]?.string == matchID, result["viewerId"]?.string == seatID else { throw EngineError.unboundPeer }
        }
        return try MagicMobileOnDevice.JSONValue.object(["protocol": .integer(1), "ok": .bool(true), "result": result]).encoded()
    }

    private func exchange(operation: String, payload: MagicMobileOnDevice.JSONValue) async throws -> MagicMobileOnDevice.JSONValue {
        try Task.checkCancellation()
        guard !closed, pending.count < 4, sequence < UInt64(Int64.max) else { throw EngineError.invalidMessage("Multiplayer connection is closed or busy.") }
        sequence += 1
        let number = sequence, id = UUID()
        #if DEBUG
        // Debug builds only: lets a cross-play check count how often a guest asks its host.
        OnDeviceTableLog.logger.debug("guest request \(operation, privacy: .public) #\(number)")
        #endif
        let data = try MagicMobileOnDevice.JSONValue.object([
            "type": .string("request"), "id": .string(id.uuidString), "epoch": .string(epoch.uuidString),
            "sequence": .integer(Int64(number)), "operation": .string(operation), "payload": payload
        ]).encoded()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let timeout = Task { @MainActor [weak self, timeoutNanoseconds] in
                    do { try await Task.sleep(nanoseconds: timeoutNanoseconds) } catch { return }
                    self?.finish(id, result: .failure(OnDeviceHostUnavailable()))
                }
                pending[id] = Pending(sequence: number, continuation: continuation, timeout: timeout)
                do { try send(data, hostID) } catch { finish(id, result: .failure(error)) }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.finish(id, result: .failure(CancellationError())) }
        }
    }

    func receive(_ value: MagicMobileOnDevice.JSONValue, from authenticatedPeerID: String) throws {
        guard authenticatedPeerID == hostID else { throw EngineError.unboundPeer }
        guard let fields = value.object,
              Set(fields.keys) == ["type", "id", "epoch", "sequence", "result", "error"],
              fields["type"]?.string == "reply", fields["epoch"]?.string == epoch.uuidString,
              let idString = fields["id"]?.string, let id = UUID(uuidString: idString),
              let sequence = fields["sequence"]?.integer, sequence > 0 else { throw EngineError.incompatibleBuild }
        guard let request = pending[id], request.sequence == UInt64(sequence) else { throw EngineError.replayedMessage }
        if let error = fields["error"]?.object {
            guard Set(error.keys) == ["code", "message"], error["code"]?.string == "busy",
                  let message = error["message"]?.string, message.utf8.count <= 1024,
                  fields["result"] == .null else { throw EngineError.invalidMessage("Invalid remote transport error.") }
            // Unlike a definitive engine rejection, busy must retain Session's pending
            // command and requestId: the original timed-out command may still execute.
            finish(id, result: .failure(EngineError.invalidMessage(message)))
        } else if let error = fields["error"]?.string {
            guard error.utf8.count <= 1024, fields["result"] == .null else { throw EngineError.invalidMessage("Invalid remote error.") }
            finish(id, result: .failure(EngineError.rejected(code: "host_rejected", message: error)))
        } else {
            guard fields["error"] == .null, let result = fields["result"] else { throw EngineError.invalidMessage("Invalid remote result.") }
            try result.validated()
            finish(id, result: .success(result))
        }
    }

    func close() {
        closed = true; ready = false
        for id in Array(pending.keys) { finish(id, result: .failure(CancellationError())) }
    }

    private func finish(_ id: UUID, result: Result<MagicMobileOnDevice.JSONValue, Error>) {
        guard let request = pending.removeValue(forKey: id) else { return }
        request.timeout.cancel()
        request.continuation.resume(with: result)
    }
}

/// One drain per authenticated peer retains arrival order through the router await.
/// Queued + active RPCs share the four-request limit. No sequence gaps are awaited.
@MainActor
final class OnDeviceHostRequestDispatcher {
    private struct Request {
        let id: UUID
        let frame: PeerFrame
    }
    private let router: HostRouter, epoch: UUID, peerIDs: Set<String>
    private let send: @MainActor (MagicMobileOnDevice.JSONValue, String) throws -> Void
    private let onError: @MainActor (String) -> Void
    private var queues: [String: [Request]] = [:]
    private var pending: [String: Set<UUID>] = [:]
    private var workers: [String: Task<Void, Never>] = [:]
    private var closed = false

    init(router: HostRouter, epoch: UUID, peerIDs: Set<String>,
         send: @escaping @MainActor (MagicMobileOnDevice.JSONValue, String) throws -> Void,
         onError: @escaping @MainActor (String) -> Void) {
        self.router = router; self.epoch = epoch; self.peerIDs = peerIDs
        self.send = send; self.onError = onError
    }

    func receive(_ value: MagicMobileOnDevice.JSONValue, from peer: String) throws {
        guard !closed, peerIDs.contains(peer) else { throw EngineError.unboundPeer }
        guard let fields = value.object,
              Set(fields.keys) == ["type", "epoch", "id", "sequence", "operation", "payload"],
              fields["type"]?.string == "request", fields["epoch"]?.string == epoch.uuidString,
              let id = fields["id"]?.string.flatMap(UUID.init(uuidString:)),
              let sequence = fields["sequence"]?.integer, sequence > 0,
              let operation = fields["operation"]?.string, let payload = fields["payload"] else {
            throw EngineError.invalidMessage("Invalid host request.")
        }
        let request = Request(id: id, frame: PeerFrame(epoch: epoch, sequence: UInt64(sequence), operation: operation, payload: payload))
        guard pending[peer]?.contains(id) != true else { throw EngineError.replayedMessage }
        guard (pending[peer]?.count ?? 0) < 4 else {
            reply(to: request, peer: peer, result: .null,
                  error: .object(["code": .string("busy"), "message": .string("The host is busy. Retry the same action.")]))
            return
        }
        pending[peer, default: []].insert(id)
        queues[peer, default: []].append(request)
        if workers[peer] == nil {
            workers[peer] = Task { @MainActor [weak self] in await self?.drain(peer: peer) }
        }
    }

    private func drain(peer: String) async {
        defer { workers[peer] = nil; pending[peer] = nil; queues[peer] = nil }
        while !closed, !Task.isCancelled, queues[peer]?.isEmpty == false {
            let request = queues[peer]!.removeFirst()
            let result: MagicMobileOnDevice.JSONValue, error: MagicMobileOnDevice.JSONValue
            do {
                try Task.checkCancellation()
                result = try await router.handle(request.frame, authenticatedPeerID: peer); error = .null
            } catch let failure {
                result = .null; error = .string(String(failure.localizedDescription.prefix(240)))
            }
            guard !closed, !Task.isCancelled else { return }
            reply(to: request, peer: peer, result: result, error: error)
            pending[peer]?.remove(request.id)
        }
    }

    private func reply(to request: Request, peer: String, result: MagicMobileOnDevice.JSONValue, error: MagicMobileOnDevice.JSONValue) {
        do {
            try send(.object(["type": .string("reply"), "epoch": .string(epoch.uuidString), "id": .string(request.id.uuidString),
                              "sequence": .integer(Int64(request.frame.sequence)), "result": result, "error": error]), peer)
        } catch { onError(error.localizedDescription) }
    }

    func cancel() {
        closed = true; queues.removeAll()
        workers.values.forEach { $0.cancel() }
    }

    func close() async {
        cancel()
        for worker in Array(workers.values) { await worker.value }
    }
}

#if canImport(UIKit) && canImport(GameKit)
import UIKit
import GameKit
import Combine

/// Own at the app root; present authenticationController/matchmakerController in a
/// UIViewControllerRepresentable and forward scene phase changes here.
@MainActor
final class OnDeviceMultiplayer: NSObject, ObservableObject, GKMatchmakerViewControllerDelegate {
    typealias AISeatDescriptor = OnDeviceMultiplayerAISeatDescriptor
    @Published private(set) var authenticationController: UIViewController?
    @Published private(set) var matchmakerController: GKMatchmakerViewController?
    @Published private(set) var endpoint: OnDeviceMultiplayerEndpoint? { didSet { syncClockFeed() } }
    @Published private(set) var status = "Sign in to Game Center to play with friends."
    @Published private(set) var isAuthenticated = false
    @Published private(set) var isConnected = false
    @Published private(set) var isSuspended = false
    @Published private(set) var needsCleanup = false
    @Published private(set) var hostAISeatSummary: String?
    @Published private(set) var seatNames: [String: String] = [:] { didSet { syncClockFeed() } }
    @Published private(set) var startingRoll: OnDeviceStartingRoll?
    @Published private(set) var rollProgress: OnDeviceStartingRollProgress?
    @Published private(set) var hasRolled = false
    @Published private(set) var rollStatus = ""
    /// The pregame room between matchmaking and the first engine snapshot.
    @Published private(set) var room: MatchRoom?
    /// Every seat's table name and public commanders, kept from the room once the match starts
    /// (the versus intro opens before the first snapshot shows the command zones).
    @Published private(set) var tableSeats: [TableSeat] = []
    /// Cross-play tables (the relay): the code to share, and how many seats are taken.
    @Published private(set) var tableCode: String?
    @Published private(set) var seatsTaken = 0
    @Published private(set) var seatsWanted = 0
    /// Who has joined a relay table that is still filling; empty once the match room opens.
    @Published private(set) var waitingSeats: [RelayWaitingSeat] = []
    @Published private(set) var isRelayTable = false
    /// This phone opened the relay table (not a guest).
    @Published private(set) var isHostingRelay = false
    /// The table this phone hosts while seats are open, shared with friends so they can join.
    var openHostedTable: (code: String, openSeats: Int)? {
        guard isHostingRelay, let tableCode, endpoint == nil, !isFailed, seatsWanted > seatsTaken else { return nil }
        return (tableCode, min(3, seatsWanted - seatsTaken))
    }
    @Published private(set) var isFailed = false
    /// The vote to go on without a player who is away (TableLeaveRules), as this phone shows it; nil while nobody is.
    @Published private(set) var continueVote: TableContinueVote?
    /// "Jed left the game.": a player left for good and the others play on. Cleared by the root once shown.
    @Published var tableNotice: String?
    /// The online turn timer's clocks as this phone shows them. The host runs them (`TurnClock`)
    /// and sends each change to the guests in a `clock` packet.
    @Published private(set) var turnClock = TurnClockBoard() { didSet { syncClockFeed() } }
    /// The same clocks for the board's pass-button ring, which observes only this.
    let clockFeed = TurnClockFeed()
    private func syncClockFeed() { clockFeed.update(board: turnClock, localSeat: endpoint?.seatID, seatNames: seatNames) }
    /// A player's quick-chat line: their table name and a fixed emote, never free text.
    var onEmote: ((String, GameEmote) -> Void)?
    private var lastEmoteFrom: [String: Date] = [:]
    /// A player's typed chat line: their table name and the checked text.
    var onChat: ((String, String) -> Void)?
    private var lastChatFrom: [String: Date] = [:]

    /// Game Center tables share the whole app build; relay tables share `relayIdentity` across iPhone and Android.
    private var identity: BuildIdentity
    private let gameCenterIdentity: BuildIdentity
    private let makeHostEngine: @MainActor () async throws -> EngineClient
    private let closeHostEngine: @MainActor (EngineClient) async throws -> Void
    private var transport: (any TablePacketTransport)?
    private var remote: OnDeviceRemoteEngineTransport?
    /// This seat's link to its session: the host announces revisions, a guest hears them.
    private var tableLink: OnDeviceTableLink?
    private var router: HostRouter?
    private var lobby: OnDeviceMultiplayerLobby?
    private var submission: MagicMobileOnDevice.JSONValue?
    private var epoch: UUID?
    /// The game's voice channel (VoiceChatRules) once it has an epoch; nil before.
    var voiceChannel: String? { VoiceChatRules.channel(epoch: epoch?.uuidString) }
    private var hostEngine: EngineClient?
    private var nativeMatchID: String?
    private var startup: Task<Void, Never>?
    private var hostDispatcher: OnDeviceHostRequestDispatcher?
    private var lobbyTimer: Task<Void, Never>?
    private var suspendedPeers: Set<String> = []
    /// Players whose relay connection dropped; they may still resume their seat.
    private var relayAwayPeers: Set<String> = []
    /// Players who left for good: their seat was conceded and the game goes on without them (TableLeaveRules).
    private var gonePeers: Set<String> = []
    /// Host only: when each paused player went away, and the seats that voted to go on without them.
    private var awaySince: [String: TimeInterval] = [:]
    private var continueVoters: [String: Set<String>] = [:]
    private var lastVotePacket: String?
    private var presenceSequence: Int64 = 0
    private var suspensionRevision: UInt64 = 0
    private var peerPresenceSequences: [String: Int64] = [:]
    private var requestedPlayerCount = 2
    private var requestedAISeats: [AISeatDescriptor] = []
    private var rollTimer: Task<Void, Never>?
    /// Host only: every human seat's decision clock, the task that runs it, and each seat's latest read.
    private var hostClock = TurnClock()
    private var clockTask: Task<Void, Never>?
    private var clockReads: [String: (revision: Int64, at: TimeInterval)] = [:]
    private var clockDirty = false
    private var closing = false
    private var failed = false
    private var generation = UUID()
    private var localReady = false
    private var playerNames: [String: String] = [:]
    /// Guests learn readiness from the host's roster packets.
    private var reportedReady: [String: [String]] = [:]
    private var authenticationHandlerInstalled = false
    private var userRequestedSignIn = false
    private var pendingSignInController: UIViewController?

    struct TableSeat: Equatable, Identifiable {
        let id: String
        let name: String
        let commanders: [String]
        let isLocal: Bool
    }

    struct MatchRoom: Equatable {
        struct Player: Equatable, Identifiable {
            let id: String
            let name: String
            let isHost: Bool
            let isLocal: Bool
            let isReady: Bool
            let commanders: [String]
        }
        let players: [Player]
        let localReady: Bool
        let aiSummary: String?
    }

    init(identity: BuildIdentity,
         makeHostEngine: @escaping @MainActor () async throws -> EngineClient,
         closeHostEngine: @escaping @MainActor (EngineClient) async throws -> Void) {
        self.identity = identity; self.gameCenterIdentity = identity
        self.makeHostEngine = makeHostEngine; self.closeHostEngine = closeHostEngine
        super.init()
        clockFeed.askMoreTime = { [weak self] in self?.requestMoreTime() }
    }

    /// "More time" on this seat's running decision (TurnClock.moreTime). The host applies it to its own clock; a guest
    /// asks the host with `{"type":"moreTime","epoch"}`, which an older host or Android drops, and the rope runs out as before.
    func requestMoreTime() {
        guard let lobby, let epoch, let seat = endpoint?.seatID else { return }
        if lobby.localPeerID == lobby.hostID {
            guard nativeMatchID != nil, hostClock.moreTime(seat: seat, now: ProcessInfo.processInfo.systemUptime) else { return }
            publishHostClock()
        } else {
            try? send(.object(["type": .string("moreTime"), "epoch": .string(epoch.uuidString)]), to: lobby.hostID)
        }
    }

    /// A human tap advances only that authenticated seat. The host owns the
    /// already-shared result and broadcasts the next visible step to everyone.
    func rollStartingPlayer() throws {
        guard let lobby, let epoch, let endpoint, let progress = rollProgress,
              isConnected, !isSuspended, progress.nextSeatID == endpoint.seatID else {
            throw EngineError.invalidMessage("Wait for your turn to roll.")
        }
        guard !hasRolled else { return }
        if lobby.localPeerID == lobby.hostID {
            try advanceHumanRoll(from: lobby.localPeerID, index: progress.revealedCount)
        } else {
            try send(.object(["type": .string("rollStep"), "epoch": .string(epoch.uuidString),
                              "index": .integer(Int64(progress.revealedCount))]), to: lobby.hostID)
            hasRolled = true
            rollStatus = "Sharing your roll with everyone…"
        }
    }

    private func advanceHumanRoll(from peer: String, index: Int) throws {
        guard let lobby, lobby.localPeerID == lobby.hostID,
              let progress = rollProgress, index == progress.revealedCount else {
            throw EngineError.replayedMessage
        }
        let seatID = try lobby.seatID(for: peer)
        var next = progress
        _ = try next.advance(seatID: seatID, automated: false)
        try shareRollAdvance(index: index)
        rollProgress = next
        updateRollStatus()
    }

    /// Called by the host's roll presentation after the preceding die settles.
    func advanceAISeatIfNeeded() throws {
        guard let lobby, lobby.localPeerID == lobby.hostID, isConnected, !isSuspended,
              let progress = rollProgress, let seatID = progress.nextSeatID,
              !progress.humanSeatIDs.contains(seatID) else { return }
        var next = progress
        let index = try next.advance(seatID: seatID, automated: true)
        try shareRollAdvance(index: index)
        rollProgress = next
        updateRollStatus()
    }

    private func shareRollAdvance(index: Int) throws {
        guard let epoch else { throw EngineError.unboundPeer }
        try broadcast(.object(["type": .string("rollAdvance"), "epoch": .string(epoch.uuidString),
                               "index": .integer(Int64(index))]))
    }

    private func updateRollStatus() {
        if let next = rollProgress?.nextSeatID {
            rollStatus = "Waiting for \(seatNames[next] ?? "the next player") to roll."
            if isConnected { beginRollTimer() }
        } else {
            rollStatus = "Starting player decided by D20."
            rollTimer?.cancel(); rollTimer = nil
        }
    }

    private func beginRollTimer() {
        rollTimer?.cancel()
        let token = generation
        rollTimer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(300))
            guard let self, !Task.isCancelled, self.generation == token,
                  self.isConnected, self.rollProgress?.isComplete == false else { return }
            self.fail("Starting roll timed out. Leave and start a new match.")
        }
    }

    /// Called quietly at launch: GameKit signs in with the phone's Game Center account
    /// without any UI. The sign-in sheet appears only after the player taps Sign in.
    func authenticate(userInitiated: Bool = true) {
        isAuthenticated = GKLocalPlayer.local.isAuthenticated
        if userInitiated {
            userRequestedSignIn = true
            if let pending = pendingSignInController {
                pendingSignInController = nil
                authenticationController = pending
                return
            }
        }
        // Installing the handler again asks GameKit to retry after a cancelled sheet.
        guard !authenticationHandlerInstalled || (userInitiated && !isAuthenticated) else { return }
        authenticationHandlerInstalled = true
        GKLocalPlayer.local.authenticateHandler = { [weak self] controller, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let controller, !self.userRequestedSignIn {
                    self.pendingSignInController = controller
                } else {
                    self.authenticationController = controller
                    if controller == nil { self.pendingSignInController = nil }
                }
                self.isAuthenticated = GKLocalPlayer.local.isAuthenticated
                if !self.isRelayTable, let lobby = self.lobby, GKLocalPlayer.local.gamePlayerID != lobby.localPeerID {
                    self.fail("The Game Center account changed. Leave this match before starting another.")
                } else if !self.isAuthenticated, self.transport is GameKitTransport {
                    self.fail("Game Center signed out. Leave this match before starting another.")
                } else if let error {
                    self.status = error.localizedDescription
                } else if self.isAuthenticated, self.transport == nil, !self.isRelayTable {
                    self.status = "Game Center is ready. Every player must keep the app in the foreground."
                }
            }
        }
    }

    @discardableResult
    func makeMatchmaker(playerCount: Int, name: String, deck: MagicMobileOnDevice.JSONValue,
                        aiSeats: [AISeatDescriptor] = []) throws -> GKMatchmakerViewController {
        guard GKLocalPlayer.local.isAuthenticated else { throw EngineError.invalidMessage("Sign in to Game Center first.") }
        guard (2...4).contains(playerCount), transport == nil, hostEngine == nil, startup == nil,
              endpoint == nil, matchmakerController == nil, !closing else { throw EngineError.invalidMessage("Leave the current match before matchmaking again.") }
        let value: MagicMobileOnDevice.JSONValue = .object(["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "deck": deck])
        try OnDeviceMultiplayerLobby.validateSubmission(value)
        _ = try OnDeviceMultiplayerLobby.makeAISettings(seats: aiSeats, humanCount: playerCount)
        let request = GKMatchRequest()
        request.minPlayers = playerCount; request.maxPlayers = playerCount; request.defaultNumberOfPlayers = playerCount
        guard let controller = GKMatchmakerViewController(matchRequest: request) else { throw EngineError.invalidMessage("Game Center matchmaking is unavailable.") }
        controller.matchmakerDelegate = self
        identity = gameCenterIdentity; isRelayTable = false
        requestedPlayerCount = playerCount; requestedAISeats = aiSeats; submission = value
        failed = false; generation = UUID()
        matchmakerController = controller
        status = "Finding \(playerCount) players in Game Center…"
        return controller
    }

    nonisolated func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        Task { @MainActor [weak self] in
            guard let self, viewController === self.matchmakerController else { return }
            viewController.dismiss(animated: true)
            self.matchmakerController = nil; self.submission = nil; self.requestedAISeats = []; self.status = "Matchmaking cancelled."
        }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, viewController === self.matchmakerController else { return }
            viewController.dismiss(animated: true)
            self.matchmakerController = nil; self.submission = nil; self.requestedAISeats = []; self.status = error.localizedDescription
        }
    }

    nonisolated func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        Task { @MainActor [weak self] in
            guard let self else { match.disconnect(); return }
            self.foundMatch(match, controller: viewController)
        }
    }

    private func foundMatch(_ match: GKMatch, controller viewController: GKMatchmakerViewController) {
        guard viewController === matchmakerController else { match.disconnect(); return }
        viewController.dismiss(animated: true); matchmakerController = nil
        do {
            guard match.expectedPlayerCount == 0, match.players.count + 1 == requestedPlayerCount,
                  submission != nil else { throw EngineError.invalidMessage("Game Center has not connected the complete roster.") }
            let localID = GKLocalPlayer.local.gamePlayerID
            var names = Dictionary(match.players.map { ($0.gamePlayerID, $0.displayName) }, uniquingKeysWith: { first, _ in first })
            names[localID] = GKLocalPlayer.local.displayName
            try beginLobby(peerIDs: match.players.map(\.gamePlayerID) + [localID], localID: localID, names: names,
                           transport: GameKitTransport(match: match))
        } catch {
            match.disconnect(); fail(error.localizedDescription)
        }
    }


    /// The match room, once every player is connected (Game Center's roster or a full relay table).
    private func beginLobby(peerIDs: [String], localID: String, names: [String: String], transport: any TablePacketTransport) throws {
        let roster = try OnDeviceMultiplayerLobby(peerIDs: peerIDs, localPeerID: localID, aiSeats: requestedAISeats)
        // Nobody's deck counts until that player taps Ready in the match room.
        if roster.hostID == localID { epoch = UUID() }
        lobby = roster
        localReady = false; reportedReady = [:]
        playerNames = names
        updateRoom()
        hostAISeatSummary = roster.hostID == localID ? roster.hostAISeatSummary : nil
        self.transport = transport
        let token = generation
        transport.onPacket = { [weak self] packet, peer in
            guard let self, self.generation == token, !self.failed, !self.closing else { return }
            do { try self.receive(packet, from: peer) }
            catch let error as OnDeviceMultiplayerLobby.HandshakeFailure {
                if case .differentSettings = error {
                    if self.lobby?.localPeerID == self.lobby?.hostID, let epoch = self.epoch {
                        try? self.broadcast(Self.settingsRejection(epoch: epoch.uuidString))
                    } else if let value = try? MagicMobileOnDevice.JSONValue.decode(packet),
                              let incomingEpoch = value["epoch"]?.string {
                        try? self.send(Self.settingsRejection(epoch: incomingEpoch), to: peer)
                    }
                }
                self.fail(error.localizedDescription)
            }
            catch { /* Reject malformed, stale or unauthorized packets without ending the match. */ }
        }
        transport.onDisconnect = { [weak self] peer in
            guard let self, self.generation == token, !self.closing else { return }
            // Once the game is on, a guest who leaves is conceded and the others play on; only the host's engine can't move.
            if self.endpoint != nil, let lobby = self.lobby, peer != lobby.hostID {
                self.playerLeft(peer)
                return
            }
            self.fail(self.isRelayTable && self.lobby?.hostID == peer ? "The host left this table."
                      : "A player disconnected. This match cannot reconnect or migrate hosts. Leave and start a new match.")
        }
        transport.onError = { [weak self] message in
            guard let self, self.generation == token, !self.closing else { return }
            self.fail(message)
        }
        status = "Match room: choose your deck, then tap Ready. The game starts when everyone is ready."
        lobbyTimer = Task { @MainActor [weak self] in
            // Repeat the host offer while peers install their delegate and ready up.
            for _ in 0..<600 {
                guard let self, !Task.isCancelled, self.generation == token, !self.failed, self.endpoint == nil else { return }
                if self.startup == nil, self.lobby?.hostID == localID {
                    do {
                        try self.broadcast(self.lobbyPacket(type: "offer"))
                        // Late joiners also learn who is already ready.
                        try self.broadcastReadyRoster()
                    } catch { self.fail(error.localizedDescription); return }
                }
                do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
            }
            self?.fail("The multiplayer lobby timed out. Leave and try matchmaking again.")
        }
    }

    /// Opens a cross-play table on the relay that this phone hosts: `humans` players plus any AI seats.
    func hostRelay(humans: Int, name: String, deck: MagicMobileOnDevice.JSONValue,
                   aiSeats: [AISeatDescriptor], relayIdentity: BuildIdentity) async throws {
        guard transport == nil, hostEngine == nil, startup == nil, endpoint == nil, matchmakerController == nil, !closing else {
            throw EngineError.invalidMessage("Leave the current table before opening another.")
        }
        let value: MagicMobileOnDevice.JSONValue = .object(["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "deck": deck])
        try OnDeviceMultiplayerLobby.validateSubmission(value)
        _ = try OnDeviceMultiplayerLobby.makeAISettings(seats: aiSeats, humanCount: humans)
        identity = relayIdentity; isRelayTable = true
        requestedPlayerCount = humans; requestedAISeats = aiSeats; submission = value
        failed = false; isFailed = false; generation = UUID(); seatsWanted = humans
        status = "Opening a table…"
        let relay = RelayTransport()
        let table = try await relay.createTable(seats: humans)
        tableCode = table.code
        isHostingRelay = true
        attachRelay(relay)
        relay.connect(code: table.code, name: name.trimmingCharacters(in: .whitespacesAndNewlines), hostKey: table.hostKey)
        status = "Share code \(table.code). Waiting for players…"
    }

    /// Joins another player's cross-play table by its code.
    func joinRelay(code: String, name: String, deck: MagicMobileOnDevice.JSONValue, relayIdentity: BuildIdentity) throws {
        guard transport == nil, hostEngine == nil, startup == nil, endpoint == nil, matchmakerController == nil, !closing else {
            throw EngineError.invalidMessage("Leave the current table before joining another.")
        }
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard clean.range(of: "^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$", options: .regularExpression) != nil else {
            throw EngineError.invalidMessage("Table codes have six letters and numbers.")
        }
        let value: MagicMobileOnDevice.JSONValue = .object(["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "deck": deck])
        try OnDeviceMultiplayerLobby.validateSubmission(value)
        identity = relayIdentity; isRelayTable = true
        requestedAISeats = []; submission = value; failed = false; isFailed = false; generation = UUID()
        tableCode = clean
        let relay = RelayTransport()
        attachRelay(relay)
        relay.connect(code: clean, name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        status = "Joining table \(clean)…"
    }

    /// Before the table fills, the relay socket belongs to this object; the lobby takes it over after.
    private func attachRelay(_ relay: RelayTransport) {
        transport = relay
        let token = generation
        relay.onRoster = { [weak self] peers, full in
            guard let self, self.generation == token, !self.failed, !self.closing else { return }
            self.seatsTaken = peers.count
            self.seatsWanted = relay.seats > 0 ? relay.seats : max(self.seatsWanted, peers.count)
            self.waitingSeats = self.lobby == nil && !full ? RelayWaitingSeat.seats(peers: peers, localPeerID: relay.localPeerID, full: full) : []
            if self.lobby == nil {
                if full, let localID = relay.localPeerID {
                    let names = Dictionary(peers.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
                    do { try self.beginLobby(peerIDs: peers.map(\.id), localID: localID, names: names, transport: relay) }
                    catch { self.fail(error.localizedDescription) }
                } else {
                    self.status = "Share code \(self.tableCode ?? ""). Waiting for players (\(peers.count)/\(self.seatsWanted))…"
                }
            } else if let lobby = self.lobby {
                // A dropped phone pauses the match like a backgrounded app, until it returns or the relay gives up on it.
                // Before the match starts, the lobby's repeating offer already covers a brief drop.
                let away = Set(peers.filter { !$0.connected && $0.id != lobby.localPeerID }.map(\.id)).subtracting(self.gonePeers)
                if away != self.relayAwayPeers { self.relayAwayPeers = away; if self.endpoint != nil { self.updateSuspension() } }
            }
        }
        relay.onDisconnect = { [weak self] peer in
            guard let self, self.generation == token, !self.closing, peer != relay.localPeerID else { return }
            self.fail(peer.hasPrefix("p1-") ? "The host left this table." : "A player left. This match cannot continue. Leave and start a new match.")
        }
        relay.onError = { [weak self] message in
            guard let self, self.generation == token, !self.closing else { return }
            self.fail(message)
        }
        relay.onConnectionChanged = { [weak self] connected in
            guard let self, self.generation == token, !self.closing, !self.failed, self.endpoint != nil else { return }
            self.status = connected ? "Connected. Every player must keep the app in the foreground." : "Reconnecting to the table…"
        }
    }

    /// The host turns a joiner away while the table is still filling. The relay confirms it with a
    /// roster without that player; it ignores a removal once the table is full.
    func removeFromTable(_ peerID: String) {
        guard lobby == nil, !failed, !closing, waitingSeats.contains(where: { $0.id == peerID && $0.removable }),
              let relay = transport as? RelayTransport else { return }
        relay.remove(peerID)
    }

    private func lobbyPacket(type: String) throws -> MagicMobileOnDevice.JSONValue {
        guard let lobby, let epoch else { throw EngineError.incompatibleBuild }
        return .object(["type": .string(type), "epoch": .string(epoch.uuidString), "build": identity.json,
                        "roster": .array(lobby.peerIDs.map(MagicMobileOnDevice.JSONValue.string)),
                        "aiSettings": lobby.aiSettings])
    }

    private func receive(_ data: Data, from peer: String) throws {
        guard let lobby else { throw EngineError.unboundPeer }
        _ = try lobby.seatID(for: peer)
        let value = try MagicMobileOnDevice.JSONValue.decode(data)
        guard let fields = value.object, let type = fields["type"]?.string else { throw EngineError.invalidMessage("Invalid multiplayer packet.") }
        if type == "offer" || type == "submission" || type == "start" {
            let incomingEpoch = try lobby.verifyHandshake(value, from: peer, identity: identity, epoch: epoch)
            if type == "offer" {
                guard let submission else { throw EngineError.unboundPeer }
                guard var acceptedLobby = self.lobby else { throw EngineError.unboundPeer }
                try acceptedLobby.acceptHostOffer(value)
                self.lobby = acceptedLobby
                hostAISeatSummary = acceptedLobby.hostAISeatSummary
                epoch = incomingEpoch
                updateRoom()
                if remote == nil, localReady { try sendSubmission(submission, to: peer) }
            } else {
                if type == "submission" {
                    guard let player = value["player"] else { throw EngineError.unboundPeer }
                    try self.lobby?.submit(player, from: peer)
                    try broadcastReadyRoster()
                    updateRoom()
                    if self.lobby?.isReady == true, startup == nil, hostEngine == nil { startHost() }
                } else {
                    guard let matchID = value["matchId"]?.string, UUID(uuidString: matchID) != nil else { throw EngineError.unboundPeer }
                    guard remote == nil else { return }
                    let names = try OnDeviceMultiplayerLobby.validatedSeatNames(value["seatNames"],
                        totalSeats: lobby.peerIDs.count + (lobby.aiSettings["seats"]?.array?.count ?? 0))
                    let seats = (1...names.count).map { "player\($0)" }
                    guard let rawRoll = value["roll"] else { throw EngineError.incompatibleBuild }
                    let result = try OnDeviceStartingRoll(rawRoll, seatIDs: seats)
                    seatNames = names
                    captureTableSeats(names: names)
                    startingRoll = result
                    rollProgress = OnDeviceStartingRollProgress(
                        roll: result, humanSeatIDs: Set((1...lobby.peerIDs.count).map { "player\($0)" }))
                    try startClient(matchID: matchID, epoch: incomingEpoch)
                }
            }
            return
        }
        guard let epoch, value["epoch"]?.string == epoch.uuidString else { throw EngineError.incompatibleBuild }
        guard !gonePeers.contains(peer) else { throw EngineError.unboundPeer }
        switch type {
        case "request":
            guard lobby.localPeerID == lobby.hostID, let hostDispatcher else { throw EngineError.unboundPeer }
            try hostDispatcher.receive(value, from: peer)
        case "reply":
            guard let remote else { throw EngineError.unboundPeer }
            try remote.receive(value, from: peer)
        case "revision":
            guard peer == lobby.hostID, lobby.localPeerID != lobby.hostID, let tableLink else { throw EngineError.unboundPeer }
            let revision = try OnDeviceRevisionNotice.revision(from: value)
            #if DEBUG
            OnDeviceTableLog.logger.debug("host notice revision \(revision)")
            #endif
            tableLink.noticed(revision: revision)
        case "rollStep":
            guard Set(fields.keys) == ["type", "epoch", "index"],
                  lobby.localPeerID == lobby.hostID, nativeMatchID != nil,
                  let index = fields["index"]?.integer, index >= 0, index <= Int.max else {
                throw EngineError.unboundPeer
            }
            try advanceHumanRoll(from: peer, index: Int(index))
        case "rollAdvance":
            guard Set(fields.keys) == ["type", "epoch", "index"],
                  peer == lobby.hostID, lobby.localPeerID != lobby.hostID,
                  let index = fields["index"]?.integer, index >= 0, index <= Int.max,
                  var progress = rollProgress else { throw EngineError.unboundPeer }
            try progress.acceptHostAdvance(index: Int(index))
            rollProgress = progress
            hasRolled = false
            updateRollStatus()
        case "clock":
            guard peer == lobby.hostID, lobby.localPeerID != lobby.hostID else { throw EngineError.unboundPeer }
            let clock = try TurnClockWire.parse(value)
            turnClock = .from(paused: clock.paused, entries: clock.entries, now: ProcessInfo.processInfo.systemUptime)
        case "moreTime":
            // "More time" on the sender's own running decision (TurnClock.moreTime); a request it can't grant is dropped.
            guard Set(fields.keys) == ["type", "epoch"], lobby.localPeerID == lobby.hostID, nativeMatchID != nil else {
                throw EngineError.invalidMessage("Invalid request for more time.")
            }
            if hostClock.moreTime(seat: try lobby.seatID(for: peer), now: ProcessInfo.processInfo.systemUptime) { publishHostClock() }
        case "ready":
            reportedReady = try lobby.acceptReadyPacket(value, from: peer)
            updateRoom()
        case "presence":
            guard Set(fields.keys) == ["type", "epoch", "sequence", "suspended"],
                  let sequence = fields["sequence"]?.integer, sequence > (peerPresenceSequences[peer] ?? 0),
                  let suspended = fields["suspended"]?.bool else { throw EngineError.replayedMessage }
            guard lobby.localPeerID == lobby.hostID || peer == lobby.hostID else { throw EngineError.unboundPeer }
            peerPresenceSequences[peer] = sequence
            if suspended { suspendedPeers.insert(peer) } else { suspendedPeers.remove(peer) }
            updateSuspension()
        case "emote":
            guard Set(fields.keys) == ["type", "epoch", "emote"], nativeMatchID != nil || remote != nil,
                  let raw = fields["emote"]?.string, let emote = GameEmote(rawValue: raw) else {
                throw EngineError.invalidMessage("Invalid emote.")
            }
            // Cosmetic only: a flood from one player is dropped, never an error.
            if let last = lastEmoteFrom[peer], Date().timeIntervalSince(last) < 1.5 { return }
            lastEmoteFrom[peer] = Date()
            let seat = try lobby.seatID(for: peer)
            if let name = seatNames[seat] ?? playerNames[peer] { onEmote?(name, emote) }
        case "chat":
            guard Set(fields.keys) == ["type", "epoch", "text"], nativeMatchID != nil || remote != nil,
                  let raw = fields["text"]?.string, raw.unicodeScalars.count <= TableChatText.maxScalars,
                  let text = TableChatText.sanitize(raw) else {
                throw EngineError.invalidMessage("Invalid chat message.")
            }
            // Cosmetic only: a flood from one player is dropped, never an error.
            if let last = lastChatFrom[peer], Date().timeIntervalSince(last) < 0.5 { return }
            lastChatFrom[peer] = Date()
            let seat = try lobby.seatID(for: peer)
            if let name = seatNames[seat] ?? playerNames[peer] { onChat?(name, text) }
        case "end":
            guard Set(fields.keys) == ["type", "epoch"] else { throw EngineError.invalidMessage("Invalid match ending.") }
            if peer == lobby.hostID { fail("The host ended this match.") }
            else if endpoint != nil { playerLeft(peer) }
            else { fail("A player left. Start a new match to play again.") }
        case "left":
            guard Set(fields.keys) == ["type", "epoch", "seat"], peer == lobby.hostID, lobby.localPeerID != lobby.hostID,
                  let seat = fields["seat"]?.string else { throw EngineError.unboundPeer }
            if seat == endpoint?.seatID { fail(TableLeaveRules.leftBehindMessage); return }
            guard let gone = lobby.peerIDs.first(where: { (try? lobby.seatID(for: $0)) == seat }) else { throw EngineError.unboundPeer }
            markGone(gone)
        case "vote":
            guard peer == lobby.hostID, lobby.localPeerID != lobby.hostID else { throw EngineError.unboundPeer }
            let vote = try TableContinueVote.parse(value, names: seatNames, localSeat: endpoint?.seatID)
            continueVote = vote?.seatID == endpoint?.seatID ? nil : vote
        case "continue":
            guard Set(fields.keys) == ["type", "epoch", "seat"], lobby.localPeerID == lobby.hostID,
                  let seat = fields["seat"]?.string else { throw EngineError.unboundPeer }
            castContinueVote(from: peer, seat: seat)
        case "reject":
            guard Set(fields.keys) == ["type", "epoch", "reason"], fields["reason"]?.string == "aiSettings",
                  peer == lobby.hostID || lobby.localPeerID == lobby.hostID else { throw EngineError.unboundPeer }
            if lobby.localPeerID == lobby.hostID { try? broadcast(Self.settingsRejection(epoch: epoch.uuidString)) }
            fail(OnDeviceMultiplayerLobby.HandshakeFailure.differentSettings.localizedDescription)
        default: throw EngineError.invalidMessage("Unknown multiplayer packet.")
        }
    }

    /// Quick chat to every other player in the running match.
    func sendEmote(_ emote: GameEmote) {
        guard let epoch, nativeMatchID != nil || remote != nil else { return }
        try? broadcast(.object(["type": .string("emote"), "epoch": .string(epoch.uuidString), "emote": .string(emote.rawValue)]))
    }

    /// A typed chat line to every other player in the running match.
    func sendChat(_ text: String) {
        guard let epoch, nativeMatchID != nil || remote != nil, let text = TableChatText.sanitize(text) else { return }
        try? broadcast(.object(["type": .string("chat"), "epoch": .string(epoch.uuidString), "text": .string(text)]))
    }

    /// The local player confirms their deck in the match room. The host counts its own
    /// deck now; a guest sends it to the host (now, or on the host's next offer).
    func markReady(name: String, deck: MagicMobileOnDevice.JSONValue) throws {
        guard var lobby, !localReady, !failed, !closing, endpoint == nil else { return }
        let value: MagicMobileOnDevice.JSONValue = .object(["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines)), "deck": deck])
        try OnDeviceMultiplayerLobby.validateSubmission(value)
        submission = value
        localReady = true
        if lobby.localPeerID == lobby.hostID {
            try lobby.submit(value, from: lobby.localPeerID)
            self.lobby = lobby
            try broadcastReadyRoster()
            if lobby.isReady, startup == nil, hostEngine == nil { startHost() }
        } else if epoch != nil, lobby.acceptedHostSettings {
            try sendSubmission(value, to: lobby.hostID)
        }
        status = lobby.localPeerID == lobby.hostID || epoch != nil
            ? "Ready. Waiting for the other players…" : "Ready. Waiting for the host…"
        updateRoom()
    }

    private func sendSubmission(_ value: MagicMobileOnDevice.JSONValue?, to peer: String) throws {
        guard let value else { throw EngineError.unboundPeer }
        var reply = try lobbyPacket(type: "submission").object!
        reply["player"] = value
        try send(.object(reply), to: peer)
    }

    private func broadcastReadyRoster() throws {
        guard let lobby, let epoch, lobby.localPeerID == lobby.hostID else { return }
        try broadcast(lobby.readyPacket(epoch: epoch))
    }

    private func updateRoom() {
        guard let lobby, endpoint == nil, !failed else { room = nil; return }
        let isHost = lobby.localPeerID == lobby.hostID
        let players = lobby.peerIDs.map { peer -> MatchRoom.Player in
            let local = peer == lobby.localPeerID
            let submitted = lobby.submissions[peer]
            let ready = isHost ? submitted != nil : (local ? localReady : reportedReady[peer] != nil)
            let commanders = submitted.map(OnDeviceMultiplayerLobby.commanderNames)
                ?? (local ? OnDeviceMultiplayerLobby.commanderNames(localReady ? submission : nil) : reportedReady[peer] ?? [])
            return .init(id: peer, name: local ? "You" : (playerNames[peer] ?? "Player"), isHost: peer == lobby.hostID,
                         isLocal: local, isReady: ready, commanders: commanders)
        }
        room = MatchRoom(players: players, localReady: localReady, aiSummary: hostAISeatSummary)
    }

    /// The roster the versus intro shows: humans in seat order, then AI seats.
    private func captureTableSeats(names: [String: String]) {
        guard let lobby else { return }
        let isHost = lobby.localPeerID == lobby.hostID
        let humans = lobby.peerIDs.enumerated().map { index, peer -> TableSeat in
            let local = peer == lobby.localPeerID
            let commanders = isHost ? OnDeviceMultiplayerLobby.commanderNames(lobby.submissions[peer])
                : (local ? OnDeviceMultiplayerLobby.commanderNames(submission) : reportedReady[peer] ?? [])
            let seat = "player\(index + 1)"
            return TableSeat(id: seat, name: names[seat] ?? playerNames[peer] ?? "Player", commanders: commanders, isLocal: local)
        }
        let bots = (lobby.aiSettings["seats"]?.array ?? []).enumerated().map { index, value -> TableSeat in
            let seat = "player\(lobby.peerIDs.count + index + 1)"
            return TableSeat(id: seat, name: names[seat] ?? "AI \(index + 1)",
                             commanders: OnDeviceMultiplayerLobby.commanderNames(value), isLocal: false)
        }
        tableSeats = humans + bots
    }

    private func startHost() {
        guard let lobby, let epoch else { return }
        let token = generation
        startup = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let engine = try await self.makeHostEngine()
                self.hostEngine = engine; self.needsCleanup = true
                try Task.checkCancellation()
                let created = try await engine.create(configuration: lobby.configuration())
                guard let matchID = created["matchId"]?.string, UUID(uuidString: matchID) != nil else { throw EngineError.invalidMessage("The native engine returned an invalid match.") }
                self.nativeMatchID = matchID
                try Task.checkCancellation()
                let router = HostRouter(engine: engine, matchID: matchID, identity: self.identity, epoch: epoch)
                for peer in lobby.peerIDs where peer != lobby.hostID { try await router.bind(authenticatedPeerID: peer, seatID: lobby.seatID(for: peer)) }
                try Task.checkCancellation()
                guard self.generation == token, !self.failed, !self.closing else { return }
                self.router = router
                self.hostDispatcher = OnDeviceHostRequestDispatcher(router: router, epoch: epoch,
                    peerIDs: Set(lobby.peerIDs.filter { $0 != lobby.hostID }), send: { [weak self] value, peer in
                        guard let self, self.generation == token, !self.failed, !self.closing else { return }
                        try self.send(value, to: peer)
                    }, onError: { [weak self] message in
                        guard let self, self.generation == token, !self.closing else { return }
                        self.fail(message)
                    })
                self.suspensionRevision += 1
                await router.setSuspended(!self.suspendedPeers.isEmpty || !self.relayAwayPeers.isEmpty, revision: self.suspensionRevision)
                guard self.generation == token, !self.failed, !self.closing, !Task.isCancelled else { return }
                var start = try self.lobbyPacket(type: "start").object!
                start["matchId"] = .string(matchID)
                let names = lobby.seatNames
                let packetNames: MagicMobileOnDevice.JSONValue = .object(names.mapValues(MagicMobileOnDevice.JSONValue.string))
                _ = try OnDeviceMultiplayerLobby.validatedSeatNames(packetNames,
                    totalSeats: lobby.peerIDs.count + (lobby.aiSettings["seats"]?.array?.count ?? 0))
                let seats = (1...names.count).map { "player\($0)" }
                let result = try OnDeviceStartingRoll.generate(seatIDs: seats)
                start["seatNames"] = packetNames
                start["roll"] = try result.encoded(seatIDs: seats)
                try self.broadcast(.object(start))
                self.seatNames = names
                self.startingRoll = result
                self.rollProgress = OnDeviceStartingRollProgress(
                    roll: result, humanSeatIDs: Set((1...lobby.peerIDs.count).map { "player\($0)" }))
                let hostSeat = try lobby.seatID(for: lobby.localPeerID)
                let link = OnDeviceTableLink(role: .host, hostName: names[hostSeat] ?? "")
                link.announce = { [weak self] revision in self?.announceRevision(revision, token: token) }
                self.tableLink = link
                self.captureTableSeats(names: names)
                self.endpoint = OnDeviceMultiplayerEndpoint(client: engine, matchID: matchID, seatID: hostSeat, isHost: true, table: link)
                self.room = nil
                self.isConnected = true
                self.updateRollStatus()
                self.beginHostClock(engine: engine, matchID: matchID, humans: lobby.peerIDs.count, token: token)
                self.lobbyTimer?.cancel(); self.status = "Connected as host. Every player must keep the app in the foreground."
            } catch is CancellationError { }
            catch { self.fail(error.localizedDescription) }
        }
    }

    private func startClient(matchID: String, epoch: UUID) throws {
        guard let lobby, let transport else { throw EngineError.unboundPeer }
        let seatID = try lobby.seatID(for: lobby.localPeerID)
        let remote = OnDeviceRemoteEngineTransport(hostID: lobby.hostID, matchID: matchID, seatID: seatID, epoch: epoch) { [weak transport] data, peer in
            guard let transport else { throw EngineError.unboundPeer }
            try transport.send(data, to: peer)
        }
        self.remote = remote
        let link = OnDeviceTableLink(role: .guest, hostName: seatNames[try lobby.seatID(for: lobby.hostID)] ?? playerNames[lobby.hostID] ?? "")
        tableLink = link
        let token = generation
        startup = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                // Hello changes nothing on the host, so a lost answer is simply asked again.
                var retries = OnDeviceHostRetryPolicy()
                while true {
                    do { try await remote.hello(identity: self.identity); break }
                    catch {
                        guard let delay = retries.delay(after: error), self.generation == token, !self.failed, !self.closing else { throw error }
                        self.status = link.waitingStatus
                        try await Task.sleep(for: .seconds(delay))
                    }
                }
                guard self.generation == token, !self.failed, !self.closing, !Task.isCancelled else { return }
                self.endpoint = OnDeviceMultiplayerEndpoint(client: EngineClient(transport: remote), matchID: matchID, seatID: seatID,
                                                            isHost: false, table: link)
                self.room = nil
                self.isConnected = true
                self.updateRollStatus()
                self.lobbyTimer?.cancel(); self.status = "Connected. Every player must keep the app in the foreground."
            } catch is CancellationError { }
            catch { self.fail(error.localizedDescription) }
        }
    }

    func onSuspended() { setSuspended(true) }
    func onResumed() { setSuspended(false) }

    func setSuspended(_ suspended: Bool) {
        guard let lobby, !failed, !closing else { return }
        guard endpoint != nil else {
            if suspended { fail("Matchmaking paused. Keep every player’s app in the foreground and start a new match.") }
            return
        }
        if suspended { suspendedPeers.insert(lobby.localPeerID) } else { suspendedPeers.remove(lobby.localPeerID) }
        updateSuspension()
        if lobby.localPeerID != lobby.hostID { sendPresence(suspended, to: lobby.hostID) }
    }

    private func updateSuspension() {
        guard let lobby, !failed, !closing else { return }
        let paused = !suspendedPeers.isEmpty || !relayAwayPeers.isEmpty
        isSuspended = paused
        if !relayAwayPeers.isEmpty {
            // The relay says who dropped; they may still come back within its grace period.
            let names = relayAwayPeers.sorted().map { peer in
                (try? lobby.seatID(for: peer)).flatMap { seatNames[$0] } ?? playerNames[peer] ?? "a player"
            }
            status = "Waiting for \(names.joined(separator: ", "))…"
        } else {
            status = paused ? "Match paused. Every player must return to the foreground." : "Connected. Every player must keep the app in the foreground."
        }
        if lobby.localPeerID == lobby.hostID {
            suspensionRevision += 1
            let revision = suspensionRevision
            if let router { Task { await router.setSuspended(paused, revision: revision) } }
            for peer in lobby.peerIDs where peer != lobby.hostID && !gonePeers.contains(peer) { sendPresence(paused, to: peer) }
        }
    }

    /// Tells each connected guest that the game moved on. Best effort: a guest that misses a
    /// notice polls on its heartbeat, so a failed send never ends the match.
    private func announceRevision(_ revision: Int64, token: UUID) {
        guard generation == token, !failed, !closing, let lobby, let epoch, lobby.localPeerID == lobby.hostID else { return }
        clockDirty = true
        let notice = OnDeviceRevisionNotice.packet(epoch: epoch, revision: revision)
        for peer in lobby.peerIDs where peer != lobby.hostID && !relayAwayPeers.contains(peer) && !gonePeers.contains(peer) {
            try? send(notice, to: peer)
        }
    }

    /// Runs the turn timer on the host for every human seat (`TurnClock`). A seat is read again
    /// when the game moved on, when its clock ran out, and every few seconds regardless.
    private func beginHostClock(engine: EngineClient, matchID: String, humans: Int, token: UUID) {
        stopClock()
        let seats = (1...max(1, humans)).map { "player\($0)" }
        clockTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, self.generation == token, !self.failed, !self.closing, !Task.isCancelled else { return }
                guard await self.tickHostClock(engine: engine, matchID: matchID, seats: seats, token: token) else { return }
            }
        }
    }

    /// One second of the host's clock. False once the game is over.
    private func tickHostClock(engine: EngineClient, matchID: String, seats: [String], token: UUID) async -> Bool {
        updateContinueVote(now: ProcessInfo.processInfo.systemUptime)
        var changed = hostClock.setPaused(isSuspended || rollProgress?.isComplete == false,
                                          now: ProcessInfo.processInfo.systemUptime)
        let due = Set(hostClock.expired(now: ProcessInfo.processInfo.systemUptime).map(\.seat))
        var prompts: [String: MagicMobileOnDevice.EnginePrompt] = [:]
        for seat in seats {
            let now = ProcessInfo.processInfo.systemUptime
            let last = clockReads[seat]
            guard clockDirty || due.contains(seat) || last == nil || now - (last?.at ?? 0) >= 5 else { continue }
            guard let poll = try? await engine.poll(matchID: matchID, seatID: seat, after: last?.revision ?? 0) else { continue }
            guard generation == token, !failed, !closing else { return false }
            clockReads[seat] = (poll.revision, ProcessInfo.processInfo.systemUptime)
            if ["ended", "failed", "closed"].contains(poll.phase) {
                hostClock.clear(); publishHostClock(); return false
            }
            if hostClock.observe(seat: seat, prompt: TurnClock.prompt(poll), now: ProcessInfo.processInfo.systemUptime) { changed = true }
            prompts[seat] = poll.prompt
        }
        clockDirty = false
        for (seat, expired) in hostClock.expired(now: ProcessInfo.processInfo.systemUptime) {
            // Act only on the question this tick just read for that seat.
            guard let prompt = prompts[seat], prompt.id == expired.id, prompt.revision == expired.revision else { continue }
            let answer = TurnClock.defaultAnswer(prompt)
            guard let outcome = hostClock.timeout(seat: seat, prompt: expired, hasDefault: answer != nil,
                                                  now: ProcessInfo.processInfo.systemUptime) else { continue }
            changed = true
            switch outcome {
            case .answer:
                do { _ = try await engine.respond(matchID: matchID, seatID: seat, prompt: prompt, answer: answer ?? .null) }
                catch { hostClock.answerFailed(seat: seat, prompt: expired, now: ProcessInfo.processInfo.systemUptime) }
            case .forfeit:
                try? await engine.concede(matchID: matchID, seatID: seat)
            case .grace:
                break
            }
            guard generation == token, !failed, !closing else { return false }
        }
        if changed { publishHostClock() }
        return true
    }

    /// Shows the host's clocks here and sends them to every connected guest. Best effort, like revision notices.
    private func publishHostClock() {
        let now = ProcessInfo.processInfo.systemUptime
        let entries = hostClock.entries(now: now)
        turnClock = .from(paused: hostClock.paused, entries: entries, now: now)
        guard let lobby, let epoch, lobby.localPeerID == lobby.hostID else { return }
        let packet = TurnClockWire.packet(epoch: epoch.uuidString, paused: hostClock.paused, entries: entries)
        for peer in lobby.peerIDs where peer != lobby.hostID && !relayAwayPeers.contains(peer) && !gonePeers.contains(peer) {
            try? send(packet, to: peer)
        }
    }

    private func stopClock() {
        clockTask?.cancel(); clockTask = nil
        hostClock = TurnClock(); clockReads = [:]; clockDirty = false
        turnClock = TurnClockBoard()
        clockFeed.resetMoreTime()
    }

    private func sendPresence(_ suspended: Bool, to peer: String) {
        guard let epoch, presenceSequence < Int64.max else { return }
        presenceSequence += 1
        do { try send(.object(["type": .string("presence"), "epoch": .string(epoch.uuidString),
                              "sequence": .integer(presenceSequence), "suspended": .bool(suspended)]), to: peer) }
        catch { fail(error.localizedDescription) }
    }

    // MARK: Players who leave (TableLeaveRules)

    /// This phone votes to go on without the player who is away.
    func voteToContinue() {
        guard let vote = continueVote, !vote.voted, let lobby, let epoch, !failed, !closing else { return }
        if lobby.localPeerID == lobby.hostID {
            castContinueVote(from: lobby.hostID, seat: vote.seatID)
        } else {
            try? send(.object(["type": .string("continue"), "epoch": .string(epoch.uuidString), "seat": .string(vote.seatID)]), to: lobby.hostID)
            continueVote = vote.with(voted: true)
        }
    }

    /// A guest left for good (Leave, or the table gave up on their connection). The host concedes their seat and tells
    /// the others; a guest waits for the host's word.
    private func playerLeft(_ peer: String) {
        guard let lobby, peer != lobby.localPeerID, !gonePeers.contains(peer) else { return }
        if lobby.localPeerID == lobby.hostID { retire(peer) } else { markGone(peer) }
    }

    /// Host only: concede the seat, tell everyone (the player too, should they come back), and play on.
    private func retire(_ peer: String) {
        guard let lobby, let epoch, lobby.localPeerID == lobby.hostID, peer != lobby.hostID, !gonePeers.contains(peer),
              let seat = try? lobby.seatID(for: peer) else { return }
        let left: MagicMobileOnDevice.JSONValue = .object(["type": .string("left"), "epoch": .string(epoch.uuidString), "seat": .string(seat)])
        try? send(left, to: peer)
        markGone(peer)
        try? broadcast(left)
        // A seat that leaves during the starting roll rolls where it sat.
        if var progress = rollProgress, progress.nextSeatID == seat, let index = try? progress.advance(seatID: seat, automated: false) {
            try? shareRollAdvance(index: index)
            rollProgress = progress
            updateRollStatus()
        }
        if let engine = hostEngine, let matchID = nativeMatchID {
            Task { try? await engine.concede(matchID: matchID, seatID: seat) }
        }
        clockDirty = true
        updateContinueVote(now: ProcessInfo.processInfo.systemUptime)
    }

    /// Forget a player who left: nothing waits for them, and the table says so once.
    private func markGone(_ peer: String) {
        guard let lobby, !gonePeers.contains(peer) else { return }
        gonePeers.insert(peer)
        suspendedPeers.remove(peer); relayAwayPeers.remove(peer); awaySince[peer] = nil; continueVoters[peer] = nil
        let name = (try? lobby.seatID(for: peer)).flatMap { seatNames[$0] } ?? playerNames[peer] ?? String(localized: "A player")
        tableNotice = TableLeaveRules.leftNotice(name)
        if continueVote.map({ (try? lobby.seatID(for: peer)) == $0.seatID }) == true { continueVote = nil }
        if endpoint != nil { updateSuspension() }
    }

    /// Host only: a vote from `peer` (the host itself included) to go on without the player in `seat`.
    private func castContinueVote(from peer: String, seat: String) {
        guard let lobby, lobby.localPeerID == lobby.hostID,
              let away = lobby.peerIDs.first(where: { (try? lobby.seatID(for: $0)) == seat }), away != peer,
              let voter = try? lobby.seatID(for: peer) else { return }
        continueVoters[away, default: []].insert(voter)
        updateContinueVote(now: ProcessInfo.processInfo.systemUptime)
    }

    /// Host only, every clock tick and on each vote: who is away long enough to vote on, the tally, and the outcome.
    private func updateContinueVote(now: TimeInterval) {
        guard let lobby, let epoch, lobby.localPeerID == lobby.hostID, endpoint != nil, !failed, !closing else { return }
        let paused = suspendedPeers.union(relayAwayPeers).subtracting(gonePeers).subtracting([lobby.hostID])
        for peer in paused where awaySince[peer] == nil { awaySince[peer] = now }
        for peer in awaySince.keys where !paused.contains(peer) { awaySince[peer] = nil; continueVoters[peer] = nil }
        let voters = lobby.peerIDs.filter { !gonePeers.contains($0) && !paused.contains($0) && !suspendedPeers.contains($0) }
        let eligible = Set(voters.compactMap { try? lobby.seatID(for: $0) })
        // The server can turn the vote off (AppConfig "leaveVote"); a player who leaves is still conceded.
        let candidate = !AppConfigStore.shared.current.isOn("leaveVote") ? nil
            : paused.filter { now - (awaySince[$0] ?? now) >= TableLeaveRules.voteAfterSeconds }
                .min { (awaySince[$0] ?? now, $0) < (awaySince[$1] ?? now, $1) }
        var vote: TableContinueVote?
        if let candidate, !eligible.isEmpty, let seat = try? lobby.seatID(for: candidate) {
            let yes = (continueVoters[candidate] ?? []).intersection(eligible)
            if TableLeaveRules.passes(yes: yes.count, eligible: eligible.count) {
                retire(candidate)
                return
            }
            vote = TableContinueVote(seatID: seat, name: seatNames[seat] ?? playerNames[candidate] ?? String(localized: "A player"),
                                     voters: yes.sorted(), needed: eligible.count, voted: false)
        }
        let localSeat = try? lobby.seatID(for: lobby.hostID)
        continueVote = vote.map { $0.with(voted: localSeat.map($0.voters.contains) ?? false) }
        let packet = (vote ?? TableContinueVote.none).packet(epoch: epoch.uuidString)
        let text = (try? packet.encoded()).flatMap { String(data: $0, encoding: .utf8) }
        if text != lastVotePacket {
            lastVotePacket = text
            try? broadcast(packet)
        }
    }

    /// A failed native destroy/close retains both the endpoint and engine for retry.
    func leave() async throws {
        guard !closing else { throw EngineError.invalidMessage("Match shutdown is already in progress.") }
        closing = true
        isConnected = false
        defer { closing = false }
        lobbyTimer?.cancel(); startup?.cancel(); remote?.close()
        hostDispatcher?.cancel()
        if let epoch { try? broadcast(.object(["type": .string("end"), "epoch": .string(epoch.uuidString)])) }
        disconnect()
        await startup?.value
        await hostDispatcher?.close()
        startup = nil
        do {
            if let engine = hostEngine {
                if let matchID = nativeMatchID { try await engine.destroy(matchID: matchID); nativeMatchID = nil }
                try await closeHostEngine(engine)
            }
        } catch {
            status = "Native match shutdown failed. Try Leave again: \(error.localizedDescription)"
            throw error
        }
        generation = UUID(); hostEngine = nil; needsCleanup = false; endpoint = nil; hostAISeatSummary = nil; seatNames = [:]
        rollTimer?.cancel(); rollTimer = nil
        stopClock()
        startingRoll = nil; rollProgress = nil; hasRolled = false; rollStatus = ""; tableSeats = []
        remote = nil; tableLink = nil; router = nil; hostDispatcher = nil; transport = nil; lobby = nil; epoch = nil; submission = nil; requestedAISeats = []
        suspendedPeers.removeAll(); relayAwayPeers.removeAll(); peerPresenceSequences.removeAll(); presenceSequence = 0
        gonePeers.removeAll(); awaySince.removeAll(); continueVoters.removeAll(); lastVotePacket = nil; continueVote = nil; tableNotice = nil
        tableCode = nil; seatsTaken = 0; seatsWanted = 0; waitingSeats = []; isRelayTable = false; isHostingRelay = false; identity = gameCenterIdentity
        suspensionRevision = 0
        matchmakerController?.dismiss(animated: true); matchmakerController = nil
        room = nil; localReady = false; reportedReady = [:]; playerNames = [:]
        failed = false; isFailed = false; isSuspended = false; status = "Match closed."
    }

    private func fail(_ message: String) {
        guard !failed else { return }
        failed = true; isFailed = true; isConnected = false; status = message; seatNames = [:]; room = nil; waitingSeats = []
        continueVote = nil
        rollTimer?.cancel(); rollTimer = nil
        stopClock()
        startingRoll = nil; rollProgress = nil; hasRolled = false; rollStatus = ""; tableSeats = []
        lobbyTimer?.cancel(); startup?.cancel(); remote?.close()
        hostDispatcher?.cancel()
        if let epoch { try? broadcast(.object(["type": .string("end"), "epoch": .string(epoch.uuidString)])) }
        disconnect()
        // The UI keeps its endpoint and explicitly retries leave if native teardown is busy.
    }

    private func disconnect() {
        transport?.onPacket = nil; transport?.onDisconnect = nil; transport?.onError = nil; transport?.onPacketRejected = nil
        transport?.disconnect()
    }

    private func send(_ value: MagicMobileOnDevice.JSONValue, to peer: String) throws {
        guard let transport else { throw EngineError.unboundPeer }
        try transport.send(value.encoded(), to: peer)
    }

    private func broadcast(_ value: MagicMobileOnDevice.JSONValue) throws {
        guard let lobby else { return }
        for peer in lobby.peerIDs where peer != lobby.localPeerID && !gonePeers.contains(peer) { try send(value, to: peer) }
    }

    private static func settingsRejection(epoch: String) -> MagicMobileOnDevice.JSONValue {
        .object(["type": .string("reject"), "epoch": .string(epoch), "reason": .string("aiSettings")])
    }
}
#endif
