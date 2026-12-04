import MagicMobileOnDevice
import XCTest
@testable import MagicMobile

/// The online Commander Draft room (DraftRoom.swift) on a fake relay hub, with the web's cases (test/draftRoom.test.ts):
/// a host and a guest fill the room, AI drafters take the empty seat, progress and Ready travel both ways, the host hears
/// "everyone is ready" once and passes the game table's code on, a person who drops mid-draft becomes an AI drafter, and a
/// closing host still sends the code first. Plus the lobby's deck check for the engine's "draft" format. No network.
@MainActor
final class DraftRoomTests: XCTestCase {
    @MainActor private final class Hub {
        var relays: [String: HubRelay] = [:]
        var order: [String] = []

        func peers() -> [RelayPeer] { order.compactMap { relays[$0] }.map { RelayPeer(id: $0.id, name: $0.name, connected: true) } }

        func roster() {
            let peers = peers()
            for id in order { relays[id]?.onRoster?(peers, false) }
        }

        func deliver(from: String, to: String, data: Data) {
            Task { @MainActor in self.relays[to]?.onPacket?(data, from) }
        }

        func gone(_ id: String) {
            relays[id] = nil
            order.removeAll { $0 == id }
            Task { @MainActor in
                for relay in self.relays.values { relay.onDisconnect?(id) }
                self.roster()
            }
        }
    }

    @MainActor private final class HubRelay: DraftRoomRelay {
        let hub: Hub
        let id: String
        var name = ""
        var localPeerID: String?
        var removed: [String] = []
        var onPacket: (@MainActor @Sendable (Data, String) -> Void)?
        var onDisconnect: (@MainActor @Sendable (String) -> Void)?
        var onError: (@MainActor @Sendable (String) -> Void)?
        var onRoster: (([RelayPeer], Bool) -> Void)?

        init(_ hub: Hub, _ id: String) { self.hub = hub; self.id = id }

        var peers: [RelayPeer] { hub.peers() }
        func createTable(seats: Int) async throws -> (code: String, hostKey: String) { ("DRF234", "secret") }
        func connect(code: String, name: String, hostKey: String?) {
            self.name = name
            localPeerID = id
            hub.relays[id] = self
            hub.order.append(id)
            hub.roster()
        }
        func send(_ data: Data, to authenticatedPeerID: String) throws { hub.deliver(from: id, to: authenticatedPeerID, data: data) }
        func remove(_ peerID: String) { removed.append(peerID) }
        func disconnect() {
            if hub.relays[id] === self { hub.gone(id) }
            onPacket = nil; onDisconnect = nil; onError = nil; onRoster = nil
        }
    }

    private let settings = DraftRoomSettings(seed: 4242, players: 3, rules: [], timer: true, aiFill: true)

    private func flush() async { for _ in 0..<40 { await Task.yield() } }

    private func hostAndGuest(players: Int = 3, aiFill: Bool = true) async -> (Hub, DraftRoom, DraftRoom) {
        let hub = Hub()
        let host = DraftRoom { HubRelay(hub, "peer-host") }
        let guest = DraftRoom { HubRelay(hub, "peer-webby") }
        var options = settings
        options.players = players
        options.aiFill = aiFill
        await host.host(name: "Caleb", settings: options)
        guest.join(code: "drf234", name: "Webby")
        await flush()
        return (hub, host, guest)
    }

    func testFillsTheRoomAndStartsWithAnAIDrafterInTheEmptySeat() async {
        let (_, host, guest) = await hostAndGuest()
        XCTAssertEqual(host.code, "DRF234")
        XCTAssertEqual(guest.code, "DRF234")
        XCTAssertEqual(guest.stage, .lobby)
        XCTAssertEqual(guest.seats.map(\.name), ["Caleb", "Webby"])
        XCTAssertEqual(guest.mySeat, 1)

        host.start()
        await flush()
        XCTAssertEqual(host.stage, .drafting)
        XCTAssertEqual(guest.stage, .drafting)
        XCTAssertEqual(guest.seats.count, 3)
        XCTAssertEqual(guest.seats[2].seat, 2)
        XCTAssertTrue(guest.seats[2].ai)
        XCTAssertTrue(guest.seats[2].ready)
        XCTAssertEqual(guest.seats[2].name, AIPersonas.personasFor(seed: 4242, count: 3)[2].name)
        XCTAssertEqual(guest.settings, host.settings)
    }

    func testStartsWithoutAIOnlyWhenTwoPeopleAreThere() async {
        let hub = Hub()
        let alone = DraftRoom { HubRelay(hub, "peer-host") }
        var options = settings
        options.aiFill = false
        await alone.host(name: "Caleb", settings: options)
        alone.start()
        XCTAssertEqual(alone.stage, .lobby)

        let (_, host, guest) = await hostAndGuest(aiFill: false)
        host.start()
        await flush()
        XCTAssertEqual(guest.seats.map(\.ai), [false, false])
        XCTAssertEqual(host.settings?.players, 2)
    }

    func testHearsEveryoneReadyOnceThenSendsTheGameTablesCode() async {
        let (_, host, guest) = await hostAndGuest()
        var ready = 0
        host.onAllReady = { ready += 1 }
        host.start()
        await flush()

        guest.report(pack: 5, ready: false)
        await flush()
        XCTAssertEqual(host.seats[1].pack, 5)
        XCTAssertFalse(host.seats[1].ready)

        host.report(pack: 13, ready: true)
        await flush()
        XCTAssertEqual(ready, 0)
        guest.report(pack: 13, ready: true)
        await flush()
        XCTAssertEqual(ready, 1)
        guest.report(pack: 13, ready: true)
        await flush()
        XCTAssertEqual(ready, 1)

        host.announceTable("TBL777")
        await flush()
        XCTAssertEqual(guest.tableCode, "TBL777")
    }

    func testEveryoneMayTryReadyAgainWhenTheTableDoesNotOpen() async {
        let (_, host, guest) = await hostAndGuest()
        var ready = 0
        host.onAllReady = { ready += 1 }
        host.start()
        await flush()
        host.report(pack: 13, ready: true)
        guest.report(pack: 13, ready: true)
        await flush()
        host.readyFailed()
        host.report(pack: 13, ready: true)
        await flush()
        XCTAssertEqual(ready, 2)
    }

    func testAPersonWhoLeavesMidDraftBecomesAnAIDrafter() async {
        let (_, host, guest) = await hostAndGuest()
        var ready = 0
        host.onAllReady = { ready += 1 }
        host.start()
        await flush()
        host.report(pack: 13, ready: true)
        guest.leave()
        await flush()
        XCTAssertEqual(host.seats[1].name, "Webby")
        XCTAssertTrue(host.seats[1].ai)
        XCTAssertTrue(host.seats[1].ready)
        XCTAssertEqual(host.people.count, 1)
        XCTAssertEqual(ready, 1)
    }

    func testTurnsAwayPeopleWhoArriveAfterTheDraftStarts() async {
        let (hub, host, _) = await hostAndGuest(players: 2)
        host.start()
        await flush()
        let late = DraftRoom { HubRelay(hub, "peer-late") }
        late.join(code: "DRF234", name: "Late")
        await flush()
        XCTAssertEqual(host.seats.map(\.name), ["Caleb", "Webby"])
        XCTAssertEqual(hub.relays["peer-host"]?.removed.contains("peer-late"), true)
    }

    func testTellsAGuestWhenTheHostLeavesBeforeTheGame() async {
        let (_, host, guest) = await hostAndGuest()
        host.leave()
        await flush()
        XCTAssertEqual(guest.stage, .failed)
    }

    func testAClosingHostStaysUntilTheTablesCodeIsSent() async {
        let (hub, host, guest) = await hostAndGuest()
        host.onAllReady = {}
        host.start()
        await flush()
        host.report(pack: 13, ready: true)
        guest.report(pack: 13, ready: true)
        await flush()
        host.close()
        XCTAssertNotNil(hub.relays["peer-host"])
        host.announceTable("TBL777")
        await flush()
        XCTAssertEqual(guest.tableCode, "TBL777")
    }

    func testClosesAtOnceWhenNothingIsWaitingToBeSent() async {
        let (hub, _, guest) = await hostAndGuest()
        guest.close()
        await flush()
        XCTAssertNil(hub.relays["peer-webby"])
    }

    func testReadsOnlyWellFormedRoomPackets() {
        let seats: [[String: Any]] = [["seat": 0, "name": "Caleb", "peer": "p", "ai": false, "pack": 2, "ready": false, "connected": true]]
        let good: [String: Any] = ["k": "room", "v": 1, "started": true, "seats": seats,
                                   "settings": ["seed": 4242, "players": 3, "rules": ["stax", "nonsense"], "timer": true, "aiFill": true] as [String: Any]]
        let room = DraftRoom.readRoomPacket(good)
        XCTAssertEqual(room?.started, true)
        XCTAssertEqual(room?.seats.map(\.name), ["Caleb"])
        XCTAssertEqual(room?.settings.rules, [.stax])
        var badSeed = good
        badSeed["settings"] = ["seed": "x"]
        XCTAssertNil(DraftRoom.readRoomPacket(badSeed))
        XCTAssertNil(DraftRoom.readRoomPacket("nonsense"))
        // What the host sends reads back the same.
        var wrongVersion = good
        wrongVersion["v"] = 2
        XCTAssertNil(DraftRoom.readRoomPacket(wrongVersion))
    }

    func testLobbyAcceptsADraftedDeckInTheDraftFormatAndNothingElse() throws {
        let row: MagicMobileOnDevice.JSONValue = .object(["name": .string("Sol Ring"), "setCode": .string("C21"),
                                                         "collectorNumber": .string("263"), "count": .integer(1)])
        func submission(_ format: String?) -> MagicMobileOnDevice.JSONValue {
            var deck: [String: MagicMobileOnDevice.JSONValue] = ["main": .array([row]), "commanders": .array([])]
            if let format { deck["format"] = .string(format) }
            return .object(["name": .string("Caleb"), "deck": .object(deck)])
        }
        XCTAssertNoThrow(try OnDeviceMultiplayerLobby.validateSubmission(submission(nil)))
        XCTAssertNoThrow(try OnDeviceMultiplayerLobby.validateSubmission(submission("draft")))
        XCTAssertThrowsError(try OnDeviceMultiplayerLobby.validateSubmission(submission("vintage")))
    }
}
