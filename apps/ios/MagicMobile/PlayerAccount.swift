import Foundation
import Security

/// The rules shared with Android (PlayerAccount.kt; parity/chat-cases.json checks both).
enum PlayerAccountRules {
    /// 3–20 letters, digits or underscores; unique ignoring case on the server.
    static func isValidUsername(_ name: String) -> Bool {
        (3...20).contains(name.count) && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
    }

    /// What the player reads for a server error code (the mm_* functions raise these).
    static func message(for code: String) -> String {
        switch code {
        case "username_taken": return String(localized: "That name is taken. Try another.")
        case "invalid_username": return String(localized: "Use 3–20 letters, numbers or underscores.")
        case "not_found": return String(localized: "No player has that name.")
        case "self": return String(localized: "That's you.")
        case "no_username": return String(localized: "Choose your name first.")
        case "too_many_requests": return String(localized: "You have too many friend requests waiting.")
        case "too_many_reports": return String(localized: "You've sent a lot of reports. Try again later.")
        case "too_many_feedback": return String(localized: "You've sent a few notes already. Try again in a little while.")
        case "invalid_feedback": return String(localized: "Write a note first, up to 4,000 characters.")
        case "not_signed_in": return String(localized: "This app isn't signed in yet. Open it online and try again.")
        case "not_friends": return String(localized: "You can only message friends.")
        case "invalid_message": return String(localized: "Write something first (500 characters at most).")
        case "too_many_messages": return String(localized: "You're sending messages fast. Wait a moment and try again.")
        case "anonymous_provider_disabled", "anonymous_disabled": return String(localized: "Profiles aren't available right now. You can still play.")
        case "feature_unavailable": return String(localized: "That part of the profile server isn't ready yet. Try again after the next update.")
        case "invalid_visibility": return String(localized: "Choose Public, Friends only or Private.")
        case "too_many_games": return String(localized: "You've played a lot of games. Your game history catches up later.")
        case "offline": return String(localized: "You're offline. Profiles and friends come back when you reconnect.")
        case "provider_disabled", "manual_linking_disabled", "validation_failed":
            return String(localized: "Signing in isn't switched on yet. Try again after the next update.")
        case "sign_in_cancelled": return String(localized: "Sign-in cancelled.")
        default: return String(localized: "Something went wrong. Try again.")
        }
    }

    /// A friend request's result, as the player reads it.
    static func requestResult(_ result: String, username: String) -> String {
        switch result {
        case "accepted": return String(localized: "You and \(username) are now friends.")
        case "already_friends": return String(localized: "You're already friends with \(username).")
        default: return String(localized: "Friend request sent to \(username).")
        }
    }
}

/// One row of mm_friends(): a friend, or a request either way.
struct PlayerFriend: Identifiable, Equatable, Decodable {
    let id: UUID
    let username: String
    let relation: String
    let online: Bool
    let lastSeenAt: Date?
    let platform: String?
    let hostingCode: String?
    let hostingOpenSeats: Int?

    enum CodingKeys: String, CodingKey {
        case id, username, relation, online, platform
        case lastSeenAt = "last_seen_at", hostingCode = "hosting_code", hostingOpenSeats = "hosting_open_seats"
    }

    var isFriend: Bool { relation == "friend" }
    var isIncoming: Bool { relation == "incoming" }
    var isOutgoing: Bool { relation == "outgoing" }

    func with(relation: String) -> PlayerFriend {
        PlayerFriend(id: id, username: username, relation: relation, online: relation == "friend" ? online : false, lastSeenAt: lastSeenAt,
                     platform: platform, hostingCode: hostingCode, hostingOpenSeats: hostingOpenSeats)
    }
    /// A table this online friend is hosting with a seat still open.
    var joinableCode: String? {
        guard isFriend, online, let code = hostingCode, (hostingOpenSeats ?? 0) > 0 else { return nil }
        return TableJoinLink.normalized(code)
    }

    static func decodeList(_ data: Data) throws -> [PlayerFriend] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: text) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(text)"))
        }
        return try decoder.decode([PlayerFriend].self, from: data)
    }
}

/// Another player's public ranked card (mm_profile_card).
struct PlayerProfileCard: Equatable, Decodable {
    let username: String
    let season: String?
    let rankStep: Int?
    let pips: Int?
    let peakStep: Int?
    let wins: Int?
    let losses: Int?
    let title: String?
    let favoriteCommander: String?

    /// This season's place, or nil when unranked or from an earlier season.
    var position: RankPosition? {
        guard let rankStep, season == RankLadder.season(for: Date()) else { return nil }
        return .published(step: rankStep, pips: pips ?? 0)
    }
}

/// What opening another player's profile came to.
enum PublicProfileResult: Equatable {
    case profile(PublicProfile)
    /// No such player, or one that blocked you (or whom you blocked): the server says the same for both.
    case notFound
    /// The server doesn't have public profiles yet.
    case unavailable
    case failed(String)
}

/// What sending a finished game to the profile server came to.
enum GameUploadResult: Equatable {
    /// Stored, or already there.
    case sent
    /// Offline, rate limited or not signed in: try again later.
    case retryLater
    /// The server refused this game for good; sending it again would fail the same way.
    case rejected
    /// The server doesn't record games yet, or there is no profile name: nothing to retry now.
    case unavailable
}

/// The player's instant profile: an anonymous Supabase account made on first use, a unique
/// username used at every table, friends with presence, and the table the player hosts.
/// Games never depend on it: offline, the app keeps the typed name and plays as before.
@MainActor
final class PlayerAccount: ObservableObject {
    enum Phase: Equatable { case idle, loading, ready, unavailable }

    static let shared = PlayerAccount()

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var username: String?
    @Published private(set) var friends: [PlayerFriend] = []
    @Published private(set) var blocked: [String] = []
    /// Friends' ranked standings by username (mm_friend_ranks), for their badges.
    @Published private(set) var friendRanks: [String: RankPosition] = [:]
    /// Who may open this player's profile (mm_profile). `visibilityKnown` is false on a server that predates the setting.
    @Published private(set) var visibility: ProfileVisibility = .public
    @Published private(set) var visibilityKnown = false
    /// False once the server has said it has no player search / public profiles yet: the screens fall back gently.
    @Published private(set) var searchAvailable = true
    @Published private(set) var profilesAvailable = true
    /// Unread messages from friends: the badge on the Friends button.
    @Published private(set) var unreadMessages = 0
    /// False on a server without friend messages yet.
    @Published private(set) var messagesAvailable = true
    @Published var notice: String?
    /// Google or Apple sign-ins on this account; empty while the profile lives only on this phone (anonymous).
    @Published private(set) var linkedIdentities: [LinkedIdentity] = []
    @Published private(set) var isSigningIn = false
    /// This player's awards, best first (mm_my_awards).
    @Published private(set) var awards: [Award] = []
    /// The Trophies shelf's server rows (mm_trophies): every trophy, with `awardedAt` on the ones this player holds.
    @Published private(set) var trophies: [Award] = []
    /// Goes up when the server has told what it counts for the season pass (ServerPass).
    @Published private(set) var passRevision = 0
    /// Runs after each refresh while the app is open: the app sends games that could not be sent before.
    var afterRefresh: (() async -> Void)?

    /// The code of the table this player hosts while it still has open seats (shared with friends).
    var hosting: (code: String, openSeats: Int)? {
        didSet { if hosting?.code != oldValue?.code || hosting?.openSeats != oldValue?.openSeats { Task { await heartbeat() } } }
    }

    /// Players online now and the public tables with a seat open (mm_lobby); nil until the server answers.
    @Published private(set) var lobby: TableLobby?
    /// The table this player lists in the table browser (mm_table_publish), sent again every 30 s.
    private(set) var listing: TableListing?

    private let api: SupabaseLite
    private var heartbeatTask: Task<Void, Never>?
    private var listingTask: Task<Void, Never>?
    /// The server has no table browser yet (its migration isn't live): the lobby and listings stay quiet until the next
    /// launch instead of asking again and again.
    private var tableBrowserMissing = false

    init(api: SupabaseLite = SupabaseLite()) { self.api = api }

    /// The profile is reachable but has no name yet: the app asks for one before the menus (NameGateView). False offline,
    /// while loading and with the profile server unavailable, so a player is never locked out of playing.
    var needsName: Bool { phase == .ready && username == nil }
    var onlineFriendCount: Int { friends.filter { $0.isFriend && $0.online }.count }
    var incomingCount: Int { friends.filter(\.isIncoming).count }

    #if DEBUG
    /// The fixture account's conversations, changed as the player sends.
    private var fixtureMessages: [String: [FriendMessage]] = [:]

    /// Development fixtures (SocialFixtures): a signed-in account with friends, instead of the server.
    private func applyFixtureAccount() {
        fixtureMessages = SocialFixtures.messages()
        unreadMessages = fixtureMessages.values.joined().filter { !$0.fromMe && !$0.read }.count
        phase = .ready
        username = SocialFixtures.ownName
        trophies = SocialFixtures.trophies()
        friends = SocialFixtures.startingFriends()
        friendRanks = Dictionary(uniqueKeysWithValues: friends.compactMap { friend in SocialFixtures.rank(friend.username).map { (friend.username, $0) } })
        visibilityKnown = true
        lobby = SocialFixtures.lobby
        if SocialFixtures.signedIn { linkedIdentities = [LinkedIdentity(provider: "google", email: "player@gmail.com")] }
    }

    /// The friend actions on the fixture: they change the local list the way the server would.
    private func fixturePerform(_ function: String, _ params: [String: Any]) {
        switch function {
        case "mm_respond_friend":
            guard let id = (params["p_requester"] as? String).flatMap(UUID.init(uuidString:)), let index = friends.firstIndex(where: { $0.id == id }) else { return }
            if params["p_accept"] as? Bool == true { friends[index] = friends[index].with(relation: "friend") } else { friends.remove(at: index) }
        case "mm_remove_friend":
            if let id = (params["p_other"] as? String).flatMap(UUID.init(uuidString:)) { friends.removeAll { $0.id == id } }
        case "mm_block":
            if let name = params["p_username"] as? String { friends.removeAll { $0.username == name }; if !blocked.contains(name) { blocked.append(name) } }
        case "mm_unblock":
            if let name = params["p_username"] as? String { blocked.removeAll { $0 == name } }
        default: break
        }
    }
    #endif

    /// Signs in (making the anonymous account on first use) and loads the profile. Safe to call often.
    func start() async {
        guard phase != .loading else { return }
        #if DEBUG
        if SocialFixtures.isActive { applyFixtureAccount(); return }
        #endif
        // UI tests and previews never make accounts on the real server.
        guard !HowToPlayLaunch.isAutomated(arguments: ProcessInfo.processInfo.arguments,
                                           environment: ProcessInfo.processInfo.environment) else {
            phase = .unavailable; notice = PlayerAccountRules.message(for: "offline"); return
        }
        phase = .loading
        do {
            let data = try await api.rpc("mm_profile")
            let profile = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            username = profile?["username"] as? String
            if let raw = profile?["visibility"] as? String, let known = ProfileVisibility(rawValue: raw) {
                visibility = known; visibilityKnown = true
            }
            phase = .ready
            linkedIdentities = (try? await api.linkedIdentities()) ?? linkedIdentities
            await refresh()
        } catch {
            phase = .unavailable
            notice = PlayerAccountRules.message(for: SupabaseLite.code(of: error))
        }
    }

    func claim(_ name: String) async -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard PlayerAccountRules.isValidUsername(trimmed) else {
            notice = PlayerAccountRules.message(for: "invalid_username"); return false
        }
        do {
            _ = try await api.rpc("mm_claim_username", ["p_username": trimmed])
            username = trimmed
            notice = nil
            await heartbeat()
            return true
        } catch {
            notice = PlayerAccountRules.message(for: SupabaseLite.code(of: error)); return false
        }
    }

    /// Keeps the profile with a Google or Apple account. The first time, the sign-in joins this phone's account, so its
    /// name, friends and rank stay. If that Google or Apple account already has a profile (another phone), this phone
    /// switches to it.
    func signIn(provider: String, idToken: String, nonce: String?) async {
        guard !isSigningIn else { return }
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            do {
                try await api.signIn(idToken: idToken, provider: provider, nonce: nonce, link: true)
            } catch where SupabaseLite.code(of: error) == "identity_already_exists" {
                try await api.signIn(idToken: idToken, provider: provider, nonce: nonce, link: false)
            }
            phase = .idle
            await start()
            notice = nil
        } catch {
            notice = PlayerAccountRules.message(for: SupabaseLite.code(of: error))
        }
    }

    /// Signs out of Google or Apple on this phone. The profile stays on the account; this phone starts a fresh one
    /// until the player signs in again.
    func signOut() async {
        api.forgetSession()
        username = nil; friends = []; blocked = []; friendRanks = [:]; linkedIdentities = []; awards = []; trophies = []; unreadMessages = 0
        visibility = .public; visibilityKnown = false
        phase = .idle
        await start()
    }

    func refresh() async {
        guard phase == .ready else { return }
        #if DEBUG
        if SocialFixtures.isActive { return }
        #endif
        do {
            friends = try PlayerFriend.decodeList(try await api.rpc("mm_friends"))
            let rows = try JSONSerialization.jsonObject(with: try await api.rpc("mm_blocked")) as? [[String: Any]] ?? []
            blocked = rows.compactMap { $0["username"] as? String }
        } catch {
            notice = PlayerAccountRules.message(for: SupabaseLite.code(of: error))
        }
        // Messages are extra too: a server without them leaves the badge off.
        if let data = try? await api.rpc("mm_message_unread"),
           let count = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? Int {
            unreadMessages = count
        }
        // Ranks are extra: a server without them leaves the badges off.
        if let data = try? await api.rpc("mm_friend_ranks"),
           let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            let season = RankLadder.season(for: Date())
            friendRanks = Dictionary(rows.compactMap { row -> (String, RankPosition)? in
                guard let name = row["username"] as? String, let step = row["rank_step"] as? Int, let pips = row["pips"] as? Int,
                      row["season"] as? String == season else { return nil }
                return (name, RankPosition.published(step: step, pips: pips))
            }, uniquingKeysWith: { first, _ in first })
        }
    }

    /// The ranked queue, once the player has a profile name.
    var rankedQueue: RankedQueueService? { phase == .ready && username != nil ? SupabaseRankedQueue(api: api) : nil }

    /// Friend challenges, once the player has a profile name.
    var challenges: FriendChallengeService? { phase == .ready && username != nil ? SupabaseFriendChallenges(api: api) : nil }

    /// Deck sync's server calls (docs/DECK_SYNC.md) over this account's client.
    var deckSyncAPI: DeckSyncAPI { SupabaseDeckSync(api: api) }

    /// Card picture sync's server calls (docs/CARD_ART_SYNC.md) over this account's client.
    var cardArtSyncAPI: CardArtSyncAPI { SupabaseCardArtSync(api: api) }

    /// The signed-in profile's id that deck sync keeps its record for; nil until the account is ready, and on fixtures.
    func deckSyncProfile() async -> String? {
        guard phase == .ready else { return nil }
        #if DEBUG
        if SocialFixtures.isActive { return nil }
        #endif
        return try? await api.userID()
    }

    /// The server's ticket for a ranked AI game and the seed the engine plays it with (mm_ranked_ai_start2). `ai` is the
    /// AI the server tuned for this game (ranked_ai_tuning); nil from servers before that tuning, when the tier's bundled
    /// values apply.
    struct RankedAITicket: Equatable {
        let id: UUID
        let seed: Int64
        var ai: RankedAITuning?
    }

    /// One ranked game's AI as the server tuned it: skill, deliberate-mistake chance and the AI deck's Power target.
    struct RankedAITuning: Equatable {
        let skill: Int
        let mistakePercent: Int
        let power: Double
        /// The player has been winning very fast: bring a deck that answers theirs (docs/RANKED_MODEL.md, "Fast decks").
        var counter = false
    }

    /// Starts a ranked game against the AI on the server, so its result counts there. Nil offline or without a
    /// profile name: that game then counts on this phone only. Waits at most `timeout`, since the game waits for it.
    func startRankedAIGame(deckBracket: Int, timeout: Duration = .seconds(4)) async -> RankedAITicket? {
        guard phase == .ready, username != nil else { return nil }
        let api = api
        return await withTaskGroup(of: RankedAITicket?.self) { group in
            group.addTask {
                guard let data = try? await api.rpc("mm_ranked_ai_start2", ["p_deck_bracket": deckBracket]) else { return nil }
                return Self.rankedAITicket(data)
            }
            group.addTask { try? await Task.sleep(for: timeout); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// `{"id": uuid, "seed": "<64-bit decimal>", "aiSkill": 3, "aiMistakePercent": 8, "aiPower": 5.63}` (the seed is
    /// text: JSON numbers lose precision past 2^53). The AI fields count only together and in the engine's ranges.
    nonisolated static func rankedAITicket(_ data: Data) -> RankedAITicket? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = (object["id"] as? String).flatMap(UUID.init(uuidString:)),
              let seed = (object["seed"] as? String).flatMap(Int64.init) else { return nil }
        var ticket = RankedAITicket(id: id, seed: seed)
        if let skill = object["aiSkill"] as? Int, (1...10).contains(skill),
           let mistakes = object["aiMistakePercent"] as? Int, (0...100).contains(mistakes),
           let power = object["aiPower"] as? Double, power.isFinite {
            ticket.ai = RankedAITuning(skill: skill, mistakePercent: mistakes, power: power, counter: object["counter"] as? Bool ?? false)
        }
        return ticket
    }

    /// Sends finished ranked AI games, then takes the server's standing (seeding it once from this phone when the
    /// server has none yet). Quiet on failure: the phone's own count stands until the next try.
    func syncRank(_ record: PlayerRecordStore) async {
        guard phase == .ready, username != nil else { return }
        for pending in record.pendingRankedResults {
            do {
                let data: Data
                if pending.seeded == true {
                    // The game record backs the result; without one a win settles as unverified. A record kept on this phone
                    // but unreadable for now (the phone is locked) waits for the next sync rather than going without it.
                    if let file = pending.recordFile, record.gameRecordIsKept(named: file), record.gameRecord(named: file) == nil { continue }
                    let record = pending.recordFile.flatMap(record.gameRecord(named:)).flatMap { try? JSONSerialization.jsonObject(with: $0) }
                    data = try await api.rpc("mm_ranked_ai_result2", ["p_game": pending.ticket.uuidString, "p_result": pending.outcome.rawValue,
                                                                     "p_record": record ?? NSNull()])
                } else {
                    data = try await api.rpc("mm_ranked_ai_result", ["p_game": pending.ticket.uuidString, "p_result": pending.outcome.rawValue])
                }
                record.resolvePendingRankedResult(pending.ticket)
                if let standing = try? RankedStanding.parse(data) {
                    record.settleRanked(ticket: pending.ticket, settlement: standing.settlement, check: standing.check, change: standing.change,
                                        points: standing.points)
                    record.adopt(standing)
                }
            } catch {
                // A ticket the server doesn't know never will be; anything else waits for the next sync.
                if SupabaseLite.code(of: error) == "not_found" { record.resolvePendingRankedResult(pending.ticket) }
            }
        }
        guard let data = try? await api.rpc("mm_ranked_standing"), var standing = try? RankedStanding.parse(data) else { return }
        let local = record.rank
        if !standing.seeded, local.position > .start || local.wins + local.losses > 0,
           let seeded = try? await api.rpc("mm_ranked_seed", ["p_points": local.position.points, "p_peak_points": local.peak.points,
                                                             "p_wins": local.wins, "p_losses": local.losses]),
           let parsed = try? RankedStanding.parse(seeded) {
            standing = parsed
        }
        record.adopt(standing)
    }

    /// Shares the title and favourite commander with friends. The server keeps the rank itself and ignores the
    /// rank numbers sent here (they stay for older servers). Quiet on failure.
    func publishRank(_ rank: RankState, stats: PlayerStats, title: Achievement?, commander: String?) async {
        guard phase == .ready, username != nil else { return }
        _ = try? await api.rpc("mm_ranked_publish", [
            "p_season": rank.season, "p_rank_step": rank.position.step, "p_pips": rank.position.pips,
            "p_peak_step": rank.peak.step, "p_wins": rank.wins, "p_losses": rank.losses,
            "p_title": title?.title ?? NSNull(), "p_favorite_commander": commander ?? NSNull()])
    }

    // MARK: Messages between friends

    /// Just the unread count (checked more often during a game).
    func refreshUnread() async {
        #if DEBUG
        if SocialFixtures.isActive { return }
        #endif
        guard phase == .ready, username != nil, messagesAvailable else { return }
        do {
            let data = try await api.rpc("mm_message_unread")
            if let count = (try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? Int { unreadMessages = count }
        } catch {
            if SupabaseLite.code(of: error) == "feature_unavailable" { messagesAvailable = false }
        }
    }

    /// Conversations with friends, newest first; nil offline or on a server without messages.
    func conversations() async -> [MessageConversation]? {
        #if DEBUG
        if SocialFixtures.isActive {
            return fixtureMessages.compactMap { name, messages in
                messages.last.map { MessageConversation(username: name, unread: messages.filter { !$0.fromMe && !$0.read }.count, last: $0) }
            }.sorted { $0.last.id > $1.last.id }
        }
        #endif
        guard phase == .ready, username != nil else { return nil }
        do {
            let list = try FriendMessageRules.parseConversations(try await api.rpc("mm_message_conversations"))
            messagesAvailable = true
            return list
        } catch {
            if SupabaseLite.code(of: error) == "feature_unavailable" { messagesAvailable = false }
            return nil
        }
    }

    /// A page of a conversation (the newest, or the messages before `before`). Reading the newest marks theirs read.
    func thread(with name: String, before: Int64? = nil) async throws -> MessageThread {
        #if DEBUG
        if SocialFixtures.isActive {
            let all = fixtureMessages[name] ?? []
            if before == nil {
                fixtureMessages[name] = all.map { $0.fromMe || $0.read ? $0 : FriendMessage(id: $0.id, body: $0.body, sentAt: $0.sentAt, fromMe: false, read: true) }
                unreadMessages = fixtureMessages.values.joined().filter { !$0.fromMe && !$0.read }.count
            }
            return MessageThread(username: name, messages: (fixtureMessages[name] ?? []).filter { before == nil || $0.id < before! }, hasMore: false)
        }
        #endif
        let thread = try FriendMessageRules.parseThread(try await api.rpc("mm_message_thread", ["p_username": name, "p_before": before.map { NSNumber(value: $0) } ?? NSNull(), "p_limit": 50]))
        if before == nil, let data = try? await api.rpc("mm_message_unread"),
           let count = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? Int {
            unreadMessages = count
        }
        return thread
    }

    /// Sends a message to a friend; nil (with a notice) when it couldn't be sent.
    func sendMessage(to name: String, _ raw: String) async -> FriendMessage? {
        guard let body = FriendMessageRules.sanitize(raw) else { return nil }
        #if DEBUG
        if SocialFixtures.isActive {
            let next = (fixtureMessages.values.joined().map(\.id).max() ?? 0) + 1
            let message = FriendMessage(id: next, body: body, sentAt: Date(), fromMe: true, read: false)
            fixtureMessages[name, default: []].append(message)
            return message
        }
        #endif
        do {
            return try FriendMessageRules.parseMessage(try await api.rpc("mm_message_send", ["p_username": name, "p_body": body]))
        } catch {
            notice = PlayerAccountRules.message(for: SupabaseLite.code(of: error))
            return nil
        }
    }

    /// The season leaderboard (mm_ranked_leaderboard), or nil offline or without a profile name.
    func rankedLeaderboard(_ scope: RankedLeaderboard.Scope, limit: Int = 50) async -> RankedLeaderboard? {
        #if DEBUG
        if SocialFixtures.isActive { return SocialFixtures.leaderboard(scope, own: username ?? SocialFixtures.ownName, limit: limit) }
        #endif
        guard phase == .ready, username != nil,
              let data = try? await api.rpc("mm_ranked_leaderboard", ["p_scope": scope.rawValue, "p_limit": limit]) else { return nil }
        return try? RankedLeaderboard.parse(data)
    }

    /// Another player's ranked card, or nil when they have none (or can't be seen).
    func profileCard(_ username: String) async -> PlayerProfileCard? {
        guard phase == .ready, let data = try? await api.rpc("mm_profile_card", ["p_username": username]) else { return nil }
        return try? JSONDecoder().decode(PlayerProfileCard.self, from: data)
    }

    /// Players whose name starts with `prefix` (at least two letters; the server returns nothing for less). Throws
    /// CancellationError when a newer search replaced this one.
    func search(_ prefix: String) async throws -> [PlayerSearchResult] {
        guard phase == .ready, let text = PlayerSearchRules.normalized(prefix) else { return [] }
        #if DEBUG
        if SocialFixtures.isActive { return SocialFixtures.search(text, friends: friends) }
        #endif
        do {
            let results = try PlayerSearchResult.parse(try await api.rpc("mm_search_players", ["p_prefix": text]))
            try Task.checkCancellation()
            searchAvailable = true
            return results
        } catch {
            if SupabaseLite.isCancellation(error) || Task.isCancelled { throw CancellationError() }
            if SupabaseLite.code(of: error) == "feature_unavailable" { searchAvailable = false }
            throw error
        }
    }

    /// Another player's profile (or your own, as others see it).
    func publicProfile(_ name: String) async -> PublicProfileResult {
        guard phase == .ready else { return .failed(PlayerAccountRules.message(for: "offline")) }
        #if DEBUG
        if SocialFixtures.isActive { return SocialFixtures.publicProfile(name, friends: friends, own: username) }
        #endif
        do {
            let profile = try PublicProfile.parse(try await api.rpc("mm_public_profile", ["p_username": name]))
            profilesAvailable = true
            return .profile(profile)
        } catch {
            let code = SupabaseLite.code(of: error)
            if code == "feature_unavailable" { profilesAvailable = false; return .unavailable }
            if code == "not_found" { return .notFound }
            return .failed(PlayerAccountRules.message(for: code))
        }
    }

    /// Who may open this player's profile. Quiet about a server that doesn't have the setting yet.
    @discardableResult
    func setVisibility(_ next: ProfileVisibility) async -> Bool {
        #if DEBUG
        if SocialFixtures.isActive { visibility = next; visibilityKnown = true; return true }
        #endif
        guard phase == .ready, username != nil else { return false }
        do {
            _ = try await api.rpc("mm_set_visibility", ["p_visibility": next.rawValue])
            visibility = next; visibilityKnown = true
            notice = nil
            return true
        } catch {
            let code = SupabaseLite.code(of: error)
            if code == "feature_unavailable" { visibilityKnown = false }
            notice = PlayerAccountRules.message(for: code)
            return false
        }
    }

    /// A bug or a feature idea (mm_send_feedback). Attaches this build and the phone. Returns a code
    /// FeedbackDraft.notice shows. Signed out, or not online yet, it returns "offline" and stores nothing.
    /// A username is not required: an anonymous account is enough, as with a freeze report.
    func sendFeedback(kind: String, message: String, contact: String) async -> String {
        guard phase == .ready else { return "offline" }
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        let device = "\(DeviceModel.identifier) · \(DeviceModel.system)"
        guard let params = FeedbackDraft.params(kind: kind, message: message, contact: contact, platform: "ios", version: version, build: build, device: device) else {
            return "invalid_feedback"
        }
        do {
            _ = try await api.rpc("mm_send_feedback", params)
            return "sent"
        } catch {
            return SupabaseLite.code(of: error)
        }
    }

    /// Sends a freeze report the player chose to send (docs/FREEZE_LOG.md); false when it couldn't go now. Never throws.
    func sendDiagnostic(kind: String, report: String) async -> Bool {
        guard phase == .ready else { return false }
        let info = Bundle.main.infoDictionary
        let params: [String: Any] = [
            "p_platform": "ios", "p_app_version": String((info?["CFBundleShortVersionString"] as? String ?? "").prefix(40)),
            "p_build": String((info?["CFBundleVersion"] as? String ?? "").prefix(40)), "p_kind": kind,
            "p_report": String(report.prefix(65_000))]
        do {
            _ = try await api.rpc("mm_send_diagnostic", params)
            return true
        } catch { return false }
    }

    /// The server's settings for this build (mm_app_config): the menu's notice, card-name fixes and feature switches. Best
    /// effort: the last copy stays when this fails.
    /// A voice chat token for one seat of one game (the agora-token edge function; VoiceRoom).
    func voiceToken(channel: String, account seat: String) async throws -> (appId: String, token: String) {
        try await api.voiceToken(channel: channel, account: seat)
    }

    func refreshAppConfig() async {
        guard phase == .ready else { return }
        let build = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
        guard let data = try? await api.rpc("mm_app_config", ["p_platform": "ios", "p_build": build]) else { return }
        AppConfigStore.shared.store(data)
        if let config = AppConfig.parse(data) { Task.detached(priority: .utility) { await AIDeckUpdates.refresh(config) } }
    }

    /// The news (mm_news, docs/NEWS.md), asked for at most hourly however often this runs. The last copy stays when it fails.
    func refreshNews() async {
        guard phase == .ready else { return }
        await NewsFeedStore.shared.refresh { try await api.rpc("mm_news") }
    }

    /// Quiet about a server without awards: the profile just shows none.
    func refreshAwards() async {
        guard phase == .ready, let data = try? await api.rpc("mm_my_awards"),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        awards = Award.parse(rows)
        if let data = try? await api.rpc("mm_trophies"),
           let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            trophies = Award.parse(rows)
        }
    }

    /// The season pass as the server counts it, for every device of this player (ServerPass). Quiet about a server that doesn't count it yet.
    func refreshPass() async {
        guard phase == .ready, let name = username, let data = try? await api.rpc("mm_my_pass"), let seasons = ServerPass.parse(data) else { return }
        ServerPass().take(seasons, player: name.lowercased())
        passRevision += 1
    }

    /// Its ceremony has played, here and on the player's other devices.
    func markAwardSeen(_ award: Award) {
        awards = awards.map { var seen = $0; if seen.id == award.id { seen.seen = true }; return seen }
        Task { _ = try? await api.rpc("mm_awards_seen", ["p_ids": [award.id]]) }
    }

    func recordGame(_ match: MatchRecord) async -> GameUploadResult {
        guard phase == .ready, username != nil else { return .unavailable }
        #if DEBUG
        if SocialFixtures.isActive { return .sent }
        #endif
        let stamp = ISO8601DateFormatter()
        stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var params: [String: Any] = [
            "p_client_id": match.id.uuidString, "p_played_at": stamp.string(from: match.date), "p_mode": match.mode.rawValue,
            "p_result": match.outcome.rawValue, "p_deck_name": String(match.deckName.prefix(80)),
            "p_commanders": match.commander.map { [String($0.prefix(160))] } ?? [], "p_colors": match.colors,
            "p_opponents": match.opponents.prefix(3).map { opponent -> [String: Any] in
                ["name": String(opponent.name.prefix(60)), "commander": opponent.commander.map { String($0.prefix(160)) } ?? NSNull(), "ai": opponent.isAI]
            }]
        if match.turns > 0 { params["p_turns"] = min(1000, match.turns) }
        if let seconds = match.durationSeconds, seconds > 0 { params["p_duration_seconds"] = min(86_400, seconds) }
        if let change = match.rankChange { params["p_rank_points"] = change.after.points }
        do {
            _ = try await api.rpc("mm_record_game", params)
            return .sent
        } catch {
            switch SupabaseLite.code(of: error) {
            case "feature_unavailable", "no_username": return .unavailable
            case "invalid_game": return .rejected
            default: return .retryLater
            }
        }
    }

    /// Sends one game's heat numbers (GamePerformanceEntry.report), on the same terms as the game itself.
    func recordHeat(_ report: [String: Any]) async -> GameUploadResult {
        guard phase == .ready, username != nil else { return .unavailable }
        #if DEBUG
        if SocialFixtures.isActive { return .sent }
        #endif
        do {
            _ = try await api.rpc("mm_game_heat", report)
            return .sent
        } catch {
            switch SupabaseLite.code(of: error) {
            case "feature_unavailable", "no_username": return .unavailable
            case "invalid_report": return .rejected
            default: return .retryLater
            }
        }
    }

    /// Sends what one game says about how it plays (GameFacts), on the same terms as the game itself.
    func recordFacts(_ match: MatchRecord) async -> GameUploadResult {
        guard phase == .ready, username != nil else { return .unavailable }
        guard let report = GameFacts.report(match) else { return .rejected }
        #if DEBUG
        if SocialFixtures.isActive { return .sent }
        #endif
        do {
            _ = try await api.rpc("mm_game_facts", report)
            return .sent
        } catch {
            switch SupabaseLite.code(of: error) {
            case "feature_unavailable", "no_username": return .unavailable
            case "invalid_report": return .rejected
            default: return .retryLater
            }
        }
    }

    func addFriend(_ name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        #if DEBUG
        if SocialFixtures.isActive {
            if !friends.contains(where: { $0.username == trimmed }) {
                friends.append(PlayerFriend(id: UUID(), username: trimmed, relation: "outgoing", online: false, lastSeenAt: nil, platform: nil, hostingCode: nil, hostingOpenSeats: nil))
            }
            notice = PlayerAccountRules.requestResult("requested", username: trimmed)
            return
        }
        #endif
        do {
            let data = try await api.rpc("mm_friend_request", ["p_username": trimmed])
            let result = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? String) ?? "requested"
            notice = PlayerAccountRules.requestResult(result, username: trimmed)
            await refresh()
        } catch {
            notice = PlayerAccountRules.message(for: SupabaseLite.code(of: error))
        }
    }

    func respond(to friend: PlayerFriend, accept: Bool) async {
        await perform("mm_respond_friend", ["p_requester": friend.id.uuidString, "p_accept": accept])
    }

    func remove(_ friend: PlayerFriend) async { await perform("mm_remove_friend", ["p_other": friend.id.uuidString]) }
    func block(_ name: String) async { await perform("mm_block", ["p_username": name]) }
    func unblock(_ name: String) async { await perform("mm_unblock", ["p_username": name]) }

    /// Reports another player's chat message or name to the developer.
    func report(_ name: String, message: String?, context: String) async {
        await perform("mm_report", ["p_username": name, "p_message": message ?? NSNull(), "p_context": context], refreshAfter: false)
        if notice == nil { notice = String(localized: "Thanks. \(name) was reported.") }
    }

    /// Deletes the account and everything tied to it; a new one is made the next time.
    func deleteAccount() async -> Bool {
        do {
            _ = try await api.rpc("mm_delete_account")
            api.forgetSession()
            username = nil; friends = []; blocked = []; hosting = nil; awards = []; trophies = []
            phase = .idle
            return true
        } catch {
            notice = PlayerAccountRules.message(for: SupabaseLite.code(of: error)); return false
        }
    }

    /// Presence while the app is open: once now, then every 45 seconds, with friends refreshed.
    func setForeground(_ active: Bool) {
        heartbeatTask?.cancel()
        guard active else { return }
        heartbeatTask = Task { [weak self] in
            if self?.phase != .ready { await self?.start() }
            while !Task.isCancelled {
                await self?.heartbeat()
                await self?.refresh()
                await self?.refreshLobby()
                await self?.afterRefresh?()
                try? await Task.sleep(for: .seconds(45))
            }
        }
    }

    /// Who is online and the public tables (mm_lobby). Best effort and silent: an older server leaves `lobby` nil.
    func refreshLobby() async {
        guard phase == .ready, username != nil, !tableBrowserMissing else { return }
        #if DEBUG
        if SocialFixtures.isActive { return }
        #endif
        do {
            if let lobby = TableLobby.parse(try await api.rpc("mm_lobby")) { self.lobby = lobby }
        } catch {
            if Self.isMissing(error) { tableBrowserMissing = true }
        }
    }

    /// Lists this player's table in the table browser now and every 30 s (a listing older than 90 s drops out); nil takes
    /// it off. Silent: a server without the table browser simply never lists it.
    func setListing(_ next: TableListing?) {
        guard next != listing else { return }
        let had = listing != nil
        listing = next
        listingTask?.cancel()
        listingTask = nil
        guard phase == .ready, username != nil, !tableBrowserMissing else { return }
        guard let next else {
            if had { Task { [api] in _ = try? await api.rpc("mm_table_unpublish") } }
            return
        }
        listingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.listing == next, !self.tableBrowserMissing else { return }
                do { _ = try await self.api.rpc("mm_table_publish", TableLobby.params(next)) }
                catch { if Self.isMissing(error) { self.tableBrowserMissing = true; return } }
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    /// The function isn't on the server (PostgREST's 404, or its "function not found").
    private static func isMissing(_ error: Error) -> Bool {
        ["feature_unavailable", "PGRST202", "not_found"].contains(SupabaseLite.code(of: error))
    }

    private func heartbeat() async {
        guard phase == .ready, username != nil else { return }
        var params: [String: Any] = ["p_platform": "ios", "p_hosting_code": NSNull(), "p_open_seats": NSNull()]
        if let hosting { params["p_hosting_code"] = hosting.code; params["p_open_seats"] = hosting.openSeats }
        _ = try? await api.rpc("mm_heartbeat", params)
    }

    private func perform(_ function: String, _ params: [String: Any], refreshAfter: Bool = true) async {
        #if DEBUG
        if SocialFixtures.isActive { fixturePerform(function, params); return }
        #endif
        do {
            _ = try await api.rpc(function, params)
            notice = nil
            if refreshAfter { await refresh() }
        } catch {
            notice = PlayerAccountRules.message(for: SupabaseLite.code(of: error))
        }
    }
}

/// A sign-in method on the account (Google, Apple), from Auth's user record.
struct LinkedIdentity: Equatable, Identifiable {
    let provider: String
    let email: String?
    var id: String { provider }
    var title: String { provider == "apple" ? "Apple" : provider == "google" ? "Google" : provider.capitalized }

    /// Auth's `identities`, without the anonymous one. An Apple email may be a private relay address.
    static func parse(_ user: [String: Any]) -> [LinkedIdentity] {
        ((user["identities"] as? [[String: Any]]) ?? []).compactMap { identity in
            guard let provider = identity["provider"] as? String, provider != "anonymous" else { return nil }
            let data = identity["identity_data"] as? [String: Any]
            return LinkedIdentity(provider: provider, email: (data?["email"] as? String) ?? (identity["email"] as? String))
        }
    }
}

/// The few Supabase Auth and PostgREST calls the profile needs, with the session in the Keychain.
/// The publishable key is public by design; every call runs as the signed-in player.
final class SupabaseLite: @unchecked Sendable {
    struct Failure: Error { let code: String }
    private struct Session: Codable { var accessToken: String; var refreshToken: String; var expiresAt: Date }

    static let baseURL = URL(string: "https://pbspondpyvrjcnvwhtim.supabase.co")!
    static let publishableKey = "sb_publishable_V_i-mPM26P8fNLlKAYu2xg_4p-lPHYu"
    private let keychainService = "com.calebfeliciano.magicmobile.account"
    private let urlSession: URLSession
    private var session: Session?
    private let lock = NSLock()

    init(urlSession: URLSession = .shared) {
        self.urlSession = urlSession
        session = loadSession()
    }

    /// A server error's code ("username_taken"), "offline", or "error".
    static func code(of error: Error) -> String {
        if let failure = error as? Failure { return failure.code }
        if (error as? URLError) != nil { return "offline" }
        return "error"
    }

    /// A request cancelled because a newer one replaced it (typing in search), not a failure.
    static func isCancellation(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    func rpc(_ function: String, _ params: [String: Any] = [:]) async throws -> Data {
        try await post("rest/v1/rpc/\(function)", params)
    }

    /// One file in Storage as the player (storage/v1/object/<bucket>/<path>): PUT uploads (replacing), GET answers the
    /// file, DELETE removes it. Card pictures (CardArtSync) are the only use.
    func storage(_ method: String, _ objectPath: String, body: Data? = nil) async throws -> Data {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("storage/v1/object/" + objectPath))
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue(Self.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
            request.setValue("true", forHTTPHeaderField: "x-upsert")
            request.httpBody = body
        }
        let (data, response) = try await urlSession.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { lock.withLock { session?.expiresAt = .distantPast } }
        guard (200..<300).contains(status) else {
            let error = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw Failure(code: status == 413 ? "Payload too large" : error ?? Self.errorCode(data) ?? (status == 404 ? "not_found" : "error"))
        }
        return data
    }

    /// A voice chat token for one seat of one game (the agora-token edge function; VoiceRoom).
    func voiceToken(channel: String, account: String) async throws -> (appId: String, token: String) {
        let data = try await post("functions/v1/agora-token", ["channel": channel, "account": account])
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let appId = json["appId"] as? String, let token = json["token"] as? String else { throw Failure(code: "error") }
        return (appId, token)
    }

    private func post(_ path: String, _ params: [String: Any]) async throws -> Data {
        let token = try await accessToken()
        var request = URLRequest(url: Self.baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: params)
        let (data, response) = try await urlSession.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { lock.withLock { session?.expiresAt = .distantPast } }
        guard (200..<300).contains(status) else {
            throw Failure(code: Self.errorCode(data) ?? (status == 401 ? "not_signed_in" : status == 404 ? "feature_unavailable" : "error"))
        }
        return data
    }

    /// Google or Apple sign-in from the native flow (an OpenID Connect ID token). With `link`, the identity joins the current
    /// (anonymous) account so its profile, friends and rank stay; without it, this phone switches to the account that
    /// already has that identity. `nonce` is the raw value whose SHA-256 the provider put in the token.
    func signIn(idToken: String, provider: String, nonce: String?, link: Bool) async throws {
        var components = URLComponents(url: Self.baseURL.appendingPathComponent("auth/v1/token"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "grant_type", value: "id_token")]
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.publishableKey, forHTTPHeaderField: "apikey")
        var body: [String: Any] = ["provider": provider, "id_token": idToken]
        if let nonce { body["nonce"] = nonce }
        if link {
            body["link_identity"] = true
            request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await urlSession.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = json["access_token"] as? String, let refresh = json["refresh_token"] as? String else {
            throw Failure(code: Self.errorCode(data) ?? (status == 0 ? "offline" : "error"))
        }
        let next = Session(accessToken: access, refreshToken: refresh,
                           expiresAt: Date().addingTimeInterval((json["expires_in"] as? Double) ?? 3600))
        lock.withLock { session = next }
        saveSession(next)
    }

    /// The sign-in methods on this account beyond its anonymous start ("google", "apple"), with their email.
    func linkedIdentities() async throws -> [LinkedIdentity] {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent("auth/v1/user"))
        request.timeoutInterval = 15
        request.setValue(Self.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        let (data, response) = try await urlSession.data(for: request)
        guard ((response as? HTTPURLResponse)?.statusCode ?? 0) == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure(code: Self.errorCode(data) ?? "error")
        }
        return LinkedIdentity.parse(json)
    }

    /// The signed-in user's id, from the access token's `sub`.
    func userID() async throws -> String? {
        Self.subject(ofToken: try await accessToken())
    }

    /// A JWT's `sub` claim (base64url payload); nil when it has none.
    static func subject(ofToken token: String) -> String? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return claims["sub"] as? String
    }

    func forgetSession() {
        lock.withLock { session = nil }
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: keychainService] as CFDictionary)
    }

    /// PostgREST's {"message": "username_taken", ...} or Auth's {"error_code": ...}.
    static func errorCode(_ data: Data) -> String? {
        guard let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        // A function the server doesn't have yet (PostgREST PGRST202, or Postgres 42883): the feature isn't there.
        if let code = body["code"] as? String, ["PGRST202", "42883"].contains(code) { return "feature_unavailable" }
        if let code = body["error_code"] as? String { return code }
        return body["message"] as? String
    }

    private var tokenTask: Task<String, Error>?

    /// One sign-in or refresh at a time: two calls at first launch must not make two players.
    private func accessToken() async throws -> String {
        if let current = lock.withLock({ session }), current.expiresAt > Date().addingTimeInterval(60) { return current.accessToken }
        let task: Task<String, Error> = lock.withLock {
            if let running = tokenTask { return running }
            let running = Task { try await self.fetchToken() }
            tokenTask = running
            return running
        }
        defer { lock.withLock { if tokenTask == task { tokenTask = nil } } }
        return try await task.value
    }

    private func fetchToken() async throws -> String {
        #if DEBUG
        // A test or a picture run has no player: without this its first call signed up a guest on the live server.
        if SocialFixtures.isActive || HowToPlayLaunch.isAutomated(arguments: ProcessInfo.processInfo.arguments, environment: ProcessInfo.processInfo.environment) { throw Failure(code: "offline") }
        #endif
        let refresh = lock.withLock { session?.refreshToken }
        let path = refresh == nil ? "auth/v1/signup" : "auth/v1/token"
        var components = URLComponents(url: Self.baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if refresh != nil { components.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")] }
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.publishableKey, forHTTPHeaderField: "apikey")
        // No email or password: Supabase makes an anonymous user.
        request.httpBody = try JSONSerialization.data(withJSONObject: refresh.map { ["refresh_token": $0] } ?? ["data": [String: String]()])
        let (data, response) = try await urlSession.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status),
              let body = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = body["access_token"] as? String, let newRefresh = body["refresh_token"] as? String else {
            let code = Self.errorCode(data) ?? "error"
            // A refresh token that no longer works (deleted account): start over as a new player.
            if refresh != nil, (400..<500).contains(status) { forgetSession() }
            throw Failure(code: code)
        }
        let expiresIn = (body["expires_in"] as? Double) ?? 3600
        let next = Session(accessToken: access, refreshToken: newRefresh, expiresAt: Date().addingTimeInterval(expiresIn))
        lock.withLock { session = next }
        saveSession(next)
        return access
    }

    private func loadSession() -> Session? {
        var item: CFTypeRef?
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: keychainService,
                                      kSecAttrAccount: "session", kSecReturnData: true]
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(Session.self, from: data)
    }

    private func saveSession(_ session: Session) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        let base: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: keychainService, kSecAttrAccount: "session"]
        let attributes: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(base as CFDictionary, attributes as CFDictionary) == errSecItemNotFound {
            SecItemAdd(base.merging(attributes) { $1 } as CFDictionary, nil)
        }
    }
}
