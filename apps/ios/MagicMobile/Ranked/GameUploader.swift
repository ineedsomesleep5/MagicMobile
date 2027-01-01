import Foundation

/// Sends this phone's finished games to the profile server (mm_record_game), so other players can see them on
/// the profile. The phone's own record is the source of truth: a game counts as sent once the server confirmed
/// it, and any recent game that is not yet confirmed is tried again whenever the app is open and online. That
/// covers going offline mid-session, a server that does not record games yet (the migration comes separately) and
/// the games played before there was a profile name. Sending never blocks play and never throws.
@MainActor
final class GameUploader {
    /// The newest games considered each time: older ones stay on the phone.
    static let window = 60
    /// At most this many go in one pass (the server allows 100 an hour).
    static let perPass = 40
    private static let keep = 400

    private let fileURL: URL?
    private var sent: [String]
    private var running = false

    init(directory: URL?, file: String = "uploaded-games.json") {
        fileURL = directory?.appendingPathComponent(file)
        sent = fileURL.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
    }

    /// The same place as the profile record: Application Support/Profile for the shipped app, a temporary folder for tests and previews.
    static let shared = GameUploader(directory: directory)
    /// The same queue for the games' facts (mm_game_facts).
    static let facts = GameUploader(directory: directory, file: "uploaded-facts.json")

    private static let directory: URL = {
        let testing = NSClassFromString("XCTestCase") != nil
        let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let preview = FileManager.default.temporaryDirectory.appendingPathComponent("Profile-Preview-Uploads-\(UUID().uuidString)", isDirectory: true)
        guard OnDeviceAppConfiguration.entryPoint == .embedded, !testing, let support else { return preview }
        return support.appendingPathComponent("Profile", isDirectory: true)
    }()

    /// The recent games the server hasn't confirmed, oldest first. `matches` is newest first, like the record.
    func pending(in matches: [MatchRecord]) -> [MatchRecord] {
        let confirmed = Set(sent)
        return matches.prefix(Self.window).filter { !confirmed.contains($0.id.uuidString) }.reversed()
    }

    /// Sends what is pending, oldest first, and stops at the first game that could not be sent for now.
    /// Returns how many the server confirmed. A pass already running makes this one a no-op.
    @discardableResult
    func flush(matches: [MatchRecord], send: (MatchRecord) async -> GameUploadResult) async -> Int {
        guard !running else { return 0 }
        running = true
        defer { running = false }
        var confirmed = 0
        for match in pending(in: matches).prefix(Self.perPass) {
            switch await send(match) {
            case .sent: sent.append(match.id.uuidString); confirmed += 1
            case .rejected: sent.append(match.id.uuidString)
            case .retryLater, .unavailable:
                save()
                return confirmed
            }
        }
        save()
        return confirmed
    }

    private func save() {
        guard let fileURL else { return }
        if sent.count > Self.keep { sent.removeFirst(sent.count - Self.keep) }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(sent).write(to: fileURL, options: .atomic)
        } catch {
            // A failed save only means a few games are sent again; the server stores each once.
        }
    }
}

/// What one finished game says about how the game plays (mm_game_facts; docs/GAME_DATA.md): the AI it met, how it ended and what the
/// player's deck leans on, so Ranked and Quick Match can be tuned from real games. No card names but the commander's, no deck list,
/// nobody's name. Kept with the game only while the server's `gameFacts` switch is on. Android: GameUploader.kt; web: gameFacts.ts.
struct GameFacts: Codable, Equatable, Sendable {
    enum Ending: String, Codable, Sendable { case combat, drain, commander, poison, decked, effect, conceded, left }

    /// The app build that played it.
    var build: Int?
    /// Quick Match's level; nil for Advanced and other modes.
    var level: String?
    var ended: Ending?
    var wentFirst: Bool?
    var mulligans: Int?
    var life: Int?
    var foeLife: Int?
    var aiDeck: String?
    /// The revision of the ai-decks.json in play.
    var deckFile: Int?
    var aiPower: Double?
    var aiMistakes: Int?
    var style: DeckStyle?

    /// The side that lost, as the last snapshot shows it.
    struct Loser: Equatable, Sendable {
        var life: Int, poison = 0, commanderDamage = 0
        var library: Int
        var gone = false
    }

    /// `inCombat`: the game's last step was a combat step.
    static func ending(outcome: RankOutcome, left: Bool, conceded: Bool, inCombat: Bool, loser: Loser?) -> Ending? {
        if outcome == .draw { return nil }
        if outcome == .loss, left { return .left }
        if outcome == .loss, conceded { return .conceded }
        guard let loser else { return nil }
        if loser.poison >= 10 { return .poison }
        if loser.commanderDamage >= 21 { return .commander }
        if loser.life <= 0 { return inCombat ? .combat : .drain }
        if loser.library == 0 { return .decked }
        return loser.gone ? .conceded : .effect
    }

    /// mm_game_facts's parameters.
    static func report(_ match: MatchRecord) -> [String: Any]? {
        guard let facts = match.facts else { return nil }
        let stamp = ISO8601DateFormatter()
        stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var row: [String: Any] = ["opponents": min(3, max(1, match.opponents.count)), "person": match.vsHuman, "bracket": match.deckBracket]
        func add(_ name: String, _ value: Any?) { if let value { row[name] = value } }
        add("turns", match.turns > 0 ? min(1000, match.turns) : nil)
        add("seconds", match.durationSeconds)
        add("commander", match.commander.map { String($0.prefix(160)) })
        add("ticket", match.rankedTicket?.uuidString)
        add("aiSkill", match.vsHuman ? nil : match.aiSkill)
        add("level", facts.level); add("ended", facts.ended?.rawValue); add("wentFirst", facts.wentFirst); add("mulligans", facts.mulligans)
        add("life", facts.life); add("foeLife", facts.foeLife); add("aiDeck", facts.aiDeck); add("deckFile", facts.deckFile)
        add("aiPower", facts.aiPower); add("aiMistakes", facts.aiMistakes)
        for (name, count) in facts.style?.counts ?? [] { row[name] = count }
        return ["p_client_id": match.id.uuidString, "p_played_at": stamp.string(from: match.date), "p_platform": "ios", "p_build": facts.build ?? NSNull(),
                "p_mode": match.mode.rawValue, "p_result": match.outcome.rawValue, "p_facts": row]
    }
}

/// What a game's facts need from while it is played: who went first, the hands seen and a concession. A game picked up later than its first
/// turn leaves those unknown.
final class GameWatch {
    private(set) var gameID = ""
    private(set) var wentFirst: Bool?
    private var hands = 0
    private var lastHand: String?
    var conceded = false

    var mulligans: Int? { hands == 0 ? nil : hands - 1 }

    /// `viewerActive`: whether the active player is the viewer; XMage names the starting player active while the opening hands are kept.
    /// `hand`: the open mulligan question, by its prompt.
    func note(game: String, turn: Int, viewerActive: Bool?, hand: String?) {
        if game != gameID { gameID = game; wentFirst = nil; hands = 0; lastHand = nil; conceded = false }
        guard turn <= 1 else { return }
        if let viewerActive { wentFirst = viewerActive }
        if let hand, hand != lastHand { lastHand = hand; hands += 1 }
    }

    func note(_ snapshot: GameSnapshot) {
        let prompt = snapshot.promptEnvelopeV2
        let asks = prompt?.confirmation != nil && prompt?.message.localizedCaseInsensitiveContains("mulligan") == true
        note(game: snapshot.id, turn: snapshot.turn, viewerActive: snapshot.activePlayerId.map(snapshot.isViewer), hand: asks ? prompt?.id : nil)
    }

    /// The facts a finished game's last snapshot adds. How it ended and the other side's life are only told for two players.
    func facts(_ snapshot: GameSnapshot?, outcome: RankOutcome, left: Bool) -> GameFacts {
        var facts = GameFacts()
        let known = snapshot.map { $0.id == gameID } ?? false
        if known { facts.wentFirst = wentFirst; facts.mulligans = mulligans }
        let me = snapshot?.players.first { snapshot?.isViewer($0.playerId) == true }
        let foes = snapshot?.players.filter { snapshot?.isViewer($0.playerId) == false } ?? []
        facts.life = me?.life
        var loser: GameFacts.Loser?
        if let snapshot, let me, foes.count == 1, let foe = foes.first {
            facts.foeLife = foe.life
            let (lost, won) = outcome == .win ? (foe, me) : (me, foe)
            let hits = (won.commanders ?? []).compactMap { $0.damageToPlayers?[lost.playerId] } + [won.commanderDamage?[lost.playerId] ?? 0]
            loser = .init(life: lost.life, poison: lost.poison, commanderDamage: hits.max() ?? 0, library: lost.zones.visibleLibraryCount,
                          gone: lost.isOut && !snapshot.isViewer(lost.playerId) && lost.isHuman != false)
        }
        let step = "\(snapshot?.phase ?? "") \(snapshot?.step ?? "")".lowercased()
        facts.ended = GameFacts.ending(outcome: outcome, left: left, conceded: known && conceded, inCombat: step.contains("combat") || step.contains("damage"), loser: loser)
        return facts
    }
}

/// What each deck leans on, kept so the card catalogue is only opened for a deck that is new or changed.
enum DeckStyleStore {
    static let key = "magicmobile.deckStyles"
    private static let most = 60

    static func name(_ deck: DeckList) -> String {
        let rows = ((deck.commander.map { [$0] } ?? []) + deck.entries).map { "\($0.quantity) \($0.cardName) \($0.section)" }.sorted()
        return String(stableHash(rows.joined(separator: "\n")), radix: 36)
    }

    static func kept(_ deck: DeckList, in defaults: UserDefaults = .standard) -> DeckStyle? {
        guard let row = (defaults.dictionary(forKey: key)?[name(deck)] as? [Int]), row.count == 5 else { return nil }
        return DeckStyle(creatures: row[0], tokens: row[1], gear: row[2], cheap: row[3], counterspells: row[4])
    }

    static func keep(_ style: DeckStyle, for deck: DeckList, in defaults: UserDefaults = .standard) {
        var all = defaults.dictionary(forKey: key) ?? [:]
        if all.count >= most { all = [:] }
        all[name(deck)] = style.counts.map(\.1)
        defaults.set(all, forKey: key)
    }

    static func style(of deck: DeckList) async -> DeckStyle? {
        if let style = kept(deck) { return style }
        guard let style = await Task.detached(priority: .userInitiated, operation: { () -> DeckStyle? in
            (try? NativeDeckMetadataCatalogue.bundled()).map { catalogue in DeckStyle.of(deck, card: catalogue.card(named:)) }
        }).value else { return nil }
        keep(style, for: deck)
        return style
    }
}
