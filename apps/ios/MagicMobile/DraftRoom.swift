import Combine
import Foundation

/// An online Commander Draft (Caleb, 2026-12-03): friends draft the 13 packs together over the table relay, each from the
/// same seed and their own seat (PackDraft), so no cards travel; the room only carries who sits where, how far everyone
/// has drafted and who is ready. The host's phone is the room: it seats people in join order, starts the draft (AI
/// drafters fill the empty seats when the host allows it), turns a player who leaves into an AI drafter, and once every
/// person is ready it opens the game table and sends its code. The game itself is an ordinary relay table with the drafted
/// decks in the engine's "draft" format. Web: table/draftRoom.ts, the same packets (`v` 1).
enum DraftRoomWire {
    static let version = 1
}

struct DraftRoomSettings: Equatable, Sendable {
    var seed: Int
    var players: Int
    var rules: [PackDraft.HouseRule]
    var timer: Bool
    var aiFill: Bool
}

/// A seat at the draft: a person (their relay peer) or an AI drafter. `pack` is the pack they are on (13 when done).
struct DraftRoomSeat: Equatable, Sendable {
    var seat: Int
    var name: String
    var peer: String?
    var ai: Bool
    var pack: Int
    var ready: Bool
    var connected: Bool
}

/// What the room needs from the table relay (RelayTransport; a fake hub in tests).
@MainActor
protocol DraftRoomRelay: AnyObject {
    var localPeerID: String? { get }
    var peers: [RelayPeer] { get }
    var onPacket: (@MainActor @Sendable (Data, String) -> Void)? { get set }
    var onDisconnect: (@MainActor @Sendable (String) -> Void)? { get set }
    var onError: (@MainActor @Sendable (String) -> Void)? { get set }
    var onRoster: ((_ peers: [RelayPeer], _ full: Bool) -> Void)? { get set }
    func createTable(seats: Int) async throws -> (code: String, hostKey: String)
    func connect(code: String, name: String, hostKey: String?)
    func send(_ data: Data, to authenticatedPeerID: String) throws
    func remove(_ peerID: String)
    func disconnect()
}

@MainActor
final class DraftRoom: ObservableObject {
    enum Stage: Equatable { case opening, lobby, drafting, failed }

    @Published private(set) var stage: Stage = .opening
    @Published private(set) var hosting = false
    @Published private(set) var code: String?
    @Published private(set) var settings: DraftRoomSettings?
    @Published private(set) var seats: [DraftRoomSeat] = []
    /// This phone's seat once it is seated.
    @Published private(set) var mySeat: Int?
    /// The game table's code, once the host opens it.
    @Published private(set) var tableCode: String?
    @Published private(set) var error: String?

    /// Host: every person is ready; open the game table and call `announceTable`.
    var onAllReady: (() -> Void)?

    private let makeRelay: () -> DraftRoomRelay
    private var relay: DraftRoomRelay?
    private var hostPeer: String?
    private var started = false
    private var allReadySent = false
    private var closing = false

    init(makeRelay: @escaping () -> DraftRoomRelay) {
        self.makeRelay = makeRelay
    }

    var localPeer: String? { relay?.localPeerID }
    /// People (not AI) still at the draft.
    var people: [DraftRoomSeat] { seats.filter { !$0.ai && $0.connected } }

    private func fail(_ message: String) {
        error = message
        stage = .failed
    }

    func host(name: String, settings: DraftRoomSettings) async {
        let relay = makeRelay()
        self.relay = relay
        hosting = true; self.settings = settings; seats = []; error = nil; stage = .opening
        let table: (code: String, hostKey: String)
        do { table = try await relay.createTable(seats: settings.players) } catch { fail(error.localizedDescription); return }
        guard self.relay === relay else { return }
        relay.onRoster = { [weak self] _, _ in self?.hostRoster() }
        relay.onPacket = { [weak self] data, from in self?.hostPacket(data, from: from) }
        relay.onDisconnect = { [weak self] peer in self?.hostGone(peer) }
        relay.onError = { [weak self] message in self?.fail(message) }
        relay.connect(code: table.code, name: name, hostKey: table.hostKey)
        code = table.code
        stage = .lobby
    }

    func join(code: String, name: String) {
        let relay = makeRelay()
        self.relay = relay
        hosting = false; self.code = code.uppercased(); seats = []; error = nil; stage = .opening
        relay.onPacket = { [weak self] data, from in self?.guestPacket(data, from: from) }
        relay.onDisconnect = { [weak self] peer in
            guard let self, peer == self.hostPeer, self.tableCode == nil else { return }
            self.fail(String(localized: "The host left the draft."))
        }
        relay.onError = { [weak self] message in self?.fail(message) }
        relay.connect(code: code.uppercased(), name: name, hostKey: nil)
    }

    // MARK: Host

    private func hostRoster() {
        guard let relay, let settings else { return }
        let local = relay.localPeerID
        if started {
            // Late joiners are turned away; a returning person keeps their seat.
            for peer in relay.peers where !seats.contains(where: { $0.peer == peer.id }) { relay.remove(peer.id) }
            seats = seats.map { seat in
                guard let peer = seat.peer else { return seat }
                var next = seat
                next.connected = relay.peers.contains { $0.id == peer && $0.connected } || peer == local
                return next
            }
        } else {
            seats = relay.peers.prefix(settings.players).enumerated().map { index, peer in
                DraftRoomSeat(seat: index, name: peer.name, peer: peer.id, ai: false, pack: 0, ready: false,
                              connected: peer.connected || peer.id == local)
            }
            mySeat = seats.first { $0.peer == local }?.seat
        }
        broadcast()
    }

    /// Host: the draft begins with the people here; AI drafters take the empty seats when allowed.
    func start() {
        guard hosting, let settings, let relay, !started else { return }
        let people = seats.filter { !$0.ai }
        guard people.count >= 2 || settings.aiFill else { return }
        let players = settings.aiFill ? settings.players : max(2, people.count)
        let personas = AIPersonas.personasFor(seed: settings.seed, count: players)
        let filled = (0..<players).map { seat -> DraftRoomSeat in
            if seat < people.count { var person = people[seat]; person.seat = seat; return person }
            return DraftRoomSeat(seat: seat, name: seat < personas.count ? personas[seat].name : String(localized: "Drafter \(seat + 1)"),
                                 peer: nil, ai: true, pack: 0, ready: true, connected: true)
        }
        started = true
        var next = settings
        next.players = players
        self.settings = next
        seats = filled
        mySeat = filled.first { $0.peer == relay.localPeerID }?.seat
        stage = .drafting
        broadcast()
    }

    private func hostPacket(_ data: Data, from: String) {
        guard let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any], value["k"] as? String == "pick" else { return }
        let pack = max(0, min(PackDraft.packs, Self.integer(value["pack"]) ?? 0))
        let ready = Self.flag(value["ready"]) == true
        seats = seats.map { seat in
            guard seat.peer == from else { return seat }
            var next = seat
            next.pack = pack; next.ready = ready
            return next
        }
        broadcast()
        checkReady()
    }

    /// A person who leaves mid-draft becomes an AI drafter at their seat, from the pack they reached.
    private func hostGone(_ peer: String) {
        guard started else { hostRoster(); return }
        seats = seats.map { seat in
            guard seat.peer == peer else { return seat }
            var next = seat
            next.peer = nil; next.ai = true; next.ready = true; next.connected = true
            return next
        }
        broadcast()
        checkReady()
    }

    private func checkReady() {
        guard hosting, !allReadySent, stage == .drafting else { return }
        let people = seats.filter { !$0.ai }
        if !people.isEmpty, people.allSatisfy(\.ready) {
            allReadySent = true
            onAllReady?()
        }
    }

    /// Host: the game table is open; everyone joins it with their drafted deck.
    func announceTable(_ code: String) {
        tableCode = code
        let local = relay?.localPeerID
        for seat in seats {
            if let peer = seat.peer, peer != local {
                send(["k": "table", "v": DraftRoomWire.version, "code": code], to: peer)
            }
        }
        if closing { leave(after: 4) }
    }

    /// The game table could not open: everyone can try Ready again.
    func readyFailed() {
        allReadySent = false
        if closing { leave() }
    }

    private func broadcast() {
        guard let relay, let packet = roomPacket() else { return }
        let local = relay.localPeerID
        for peer in relay.peers where peer.id != local && peer.connected { send(packet, to: peer.id) }
    }

    /// The room as the host sends it.
    func roomPacket() -> [String: Any]? {
        guard let settings else { return nil }
        return ["k": "room", "v": DraftRoomWire.version, "started": started,
                "settings": ["seed": settings.seed, "players": settings.players, "rules": settings.rules.map(\.rawValue),
                             "timer": settings.timer, "aiFill": settings.aiFill] as [String: Any],
                "seats": seats.map { seat -> [String: Any] in
                    var row: [String: Any] = ["seat": seat.seat, "name": seat.name, "ai": seat.ai, "pack": seat.pack,
                                              "ready": seat.ready, "connected": seat.connected]
                    if let peer = seat.peer { row["peer"] = peer }
                    return row
                }]
    }

    private func send(_ packet: [String: Any], to peer: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: packet) else { return }
        // The relay reports a failed send itself.
        try? relay?.send(data, to: peer)
    }

    // MARK: Guest

    private func guestPacket(_ data: Data, from: String) {
        guard let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let hostPeer, from != hostPeer { return }
        if value["k"] as? String == "table" {
            if let code = value["code"] as? String, code.range(of: "^[A-Z0-9]{4,8}$", options: .regularExpression) != nil { tableCode = code }
            return
        }
        guard let room = Self.readRoomPacket(value) else { return }
        hostPeer = from
        let local = relay?.localPeerID
        let mine = room.seats.first { $0.peer != nil && $0.peer == local }?.seat
        // A guest's own progress is theirs: the host's copy lags a packet behind.
        let own = seats.first { $0.seat == mine }
        seats = room.seats.map { seat in
            guard seat.seat == mine, let own else { return seat }
            var next = seat
            next.pack = own.pack; next.ready = own.ready
            return next
        }
        settings = room.settings
        mySeat = mine
        stage = room.started ? .drafting : .lobby
    }

    /// A room packet from the host, checked field by field (a guest trusts nothing else).
    static func readRoomPacket(_ value: Any?) -> (settings: DraftRoomSettings, seats: [DraftRoomSeat], started: Bool)? {
        guard let value = value as? [String: Any], integer(value["v"]) == DraftRoomWire.version, value["k"] as? String == "room" else { return nil }
        let raw = value["settings"] as? [String: Any] ?? [:]
        guard let seed = integer(raw["seed"]), seed >= 0, seed <= 1 << 32,
              let players = integer(raw["players"]), (2...4).contains(players) else { return nil }
        let rules = (raw["rules"] as? [Any] ?? []).compactMap { ($0 as? String).flatMap(PackDraft.HouseRule.init(rawValue:)) }
        let seats = (value["seats"] as? [Any] ?? []).compactMap { raw -> DraftRoomSeat? in
            guard let row = raw as? [String: Any], let seat = integer(row["seat"]), (0..<players).contains(seat),
                  let name = row["name"] as? String, !name.isEmpty, name.count <= 40 else { return nil }
            return DraftRoomSeat(seat: seat, name: name, peer: row["peer"] as? String, ai: flag(row["ai"]) == true,
                                 pack: max(0, min(PackDraft.packs, integer(row["pack"]) ?? 0)), ready: flag(row["ready"]) == true,
                                 connected: flag(row["connected"]) != false)
        }
        let settings = DraftRoomSettings(seed: seed, players: players, rules: rules, timer: flag(raw["timer"]) != false,
                                         aiFill: flag(raw["aiFill"]) != false)
        return (settings, seats, flag(value["started"]) == true)
    }

    // MARK: Everyone

    /// Your progress: the pack you are on, and whether your deck is ready to play.
    func report(pack: Int, ready: Bool) {
        guard let mine = mySeat else { return }
        seats = seats.map { seat in
            guard seat.seat == mine else { return seat }
            var next = seat
            next.pack = pack; next.ready = ready
            return next
        }
        if hosting {
            broadcast()
            checkReady()
        } else if let hostPeer {
            send(["k": "pick", "v": DraftRoomWire.version, "pack": pack, "ready": ready], to: hostPeer)
        }
    }

    /// Leaves once nothing is left to send. The draft closes as the game opens, but a host still opening the game table
    /// has to pass its code on first (announceTable), so the room stays a moment longer.
    func close() {
        guard hosting, allReadySent else { leave(); return }
        closing = true
        onAllReady = nil
        leave(after: tableCode == nil ? 60 : 4)
    }

    private func leave(after seconds: Double) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            self?.leave()
        }
    }

    func leave() {
        relay?.disconnect()
        relay = nil
    }

    // MARK: Reading JSON

    /// A whole JSON number (booleans are not numbers here).
    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        guard double.rounded() == double, abs(double) <= 1e10 else { return nil }
        return Int(double)
    }

    private static func flag(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }
}
