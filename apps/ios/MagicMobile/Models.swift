import Foundation

struct DeckEntry: Identifiable, Hashable {
    var id: String { "\(section)-\(cardName)-\(quantity)" + (printing.map { "-" + $0.key } ?? "") }
    let cardName: String
    let quantity: Int
    let section: String
    /// The printing whose artwork the player chose for this row; nil shows the card's default artwork.
    /// It never reaches the engine: the compiled printing still decides rules and validation.
    var printing: CardPrinting? = nil
}

/// Saved as `cardName`, `quantity`, `section` and, once art is chosen, `setCode` and `collectorNumber`
/// (both or neither). An unreadable pair is dropped, so a damaged choice shows default art, not an error.
extension DeckEntry: Codable {
    private enum CodingKeys: String, CodingKey { case cardName, quantity, section, setCode, collectorNumber }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(cardName: try values.decode(String.self, forKey: .cardName),
                  quantity: try values.decode(Int.self, forKey: .quantity),
                  section: try values.decode(String.self, forKey: .section),
                  printing: CardPrinting(set: try values.decodeIfPresent(String.self, forKey: .setCode) ?? "",
                                         number: try values.decodeIfPresent(String.self, forKey: .collectorNumber) ?? ""))
    }
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(cardName, forKey: .cardName)
        try values.encode(quantity, forKey: .quantity)
        try values.encode(section, forKey: .section)
        try values.encodeIfPresent(printing?.setCode, forKey: .setCode)
        try values.encodeIfPresent(printing?.number, forKey: .collectorNumber)
    }
}

struct DeckList: Codable, Hashable {
    let name: String
    let commander: DeckEntry?
    let entries: [DeckEntry]

    var totalCards: Int {
        (commander?.quantity ?? 0) + entries.reduce(0) { $0 + $1.quantity }
    }
}

struct EngineHealth: Decodable {
    let status: String
    let reason: String
    let checkedAt: String
    let recoveryAction: String?
}

enum GameStatus: String, Decodable, Equatable {
    case inProgress = "in_progress"
    case completed
}

struct GameSnapshot: Decodable {
    let id: String
    let source: String?
    let activePlayerId: String?
    let phase: String
    let step: String?
    let turn: Int
    let priorityPlayerId: String?
    let waitingOnPlayerId: String?
    let promptText: String?
    let players: [PlayerGameState]
    let log: [GameLogEntry]
    var legalActions: [LegalAction]?
    var choicePrompt: ChoicePrompt?
    var promptEnvelope: PromptEnvelope?
    var promptEnvelopeV2: PromptEnvelopeV2?
    let startupOpeningPrompts: [StartupOpeningPrompt]?
    let xmage: XmageMobileSnapshot?
    let engineHealth: EngineHealth?
    let bridgeRevision: Int?
    let xmageCycle: Int?
    let pendingStatus: String?
    var manaPayment: ManaPayment?
    let gameStatus: GameStatus?
    let winnerPlayerIds: [String]?
    let endReason: String?
    var viewerPlayerId: String? = nil
    /// "day" or "night" once a daybound card has made it so; nil while it's neither.
    var dayNight: String? = nil
    /// Spells cast this turn, which a storm spell copies.
    var stormCount: Int? = nil
    var selectedOpponentId: String? = nil
    /// Presentation only: who the bottom seat shows while the viewer watches after leaving the
    /// game (BoardOpponentFocus). Nil is the viewer's own seat.
    var seatPlayerId: String? = nil
    /// Presentation only: how many times the table has gone round (`TableRounds`). `turn` is the engine's count,
    /// which every player's turn raises, and stays what logic, records and the engine use.
    var round: Int? = nil

    /// The number the board's "TURN" labels show: the round when the session tracked it, else an estimate from
    /// the engine's turn count and the players still in (exact until someone is eliminated).
    var displayTurn: Int {
        if let round { return max(1, round) }
        return TableRounds.estimate(turn: turn, playersIn: players.filter { !$0.isOut }.count)
    }

    var viewerID: String { viewerPlayerId ?? "human" }

    /// The player the bottom of the board shows: the viewer, or their stand-in while they watch.
    var seatID: String { seatPlayerId ?? viewerID }

    func isViewer(_ playerID: String?) -> Bool { playerID == viewerID }

    /// Who goes first, as Arena titles the opening hand ("You Go First"): XMage names the starting player as the active
    /// player while the opening hands are kept. Nil once the first turn has begun, or before the table says.
    var startingPlayerHeading: String? {
        guard turn <= 1, let id = activePlayerId else { return nil }
        return isViewer(id) ? String(localized: "You Go First") : String(localized: "\(playerLabel(id)) Goes First")
    }

    func playerLabel(_ playerID: String?) -> String {
        guard let playerID else { return "Waiting" }
        if isViewer(playerID) { return "You" }
        return players.first { $0.playerId == playerID }?.displayName ?? playerID
    }

    /// The top bar's priority line. Nobody holds priority before the first turn (the
    /// starting-player choice and opening hands), so it never reads "Waiting on Waiting".
    var priorityStatusText: String {
        if let id = priorityPlayerId { return isViewer(id) ? "Your priority" : "Waiting on \(playerLabel(id))" }
        if let id = waitingOnPlayerId, !isViewer(id) { return "Waiting on \(playerLabel(id))" }
        return turn <= 1 ? "Starting the game" : "Waiting on the game"
    }

    var human: PlayerGameState? {
        players.first { $0.playerId == viewerID }
    }

    /// The bottom seat's player. Actions, stats and "You" labels stay on `human`.
    var seat: PlayerGameState? {
        players.first { $0.playerId == seatID }
    }

    var opponent: PlayerGameState? {
        if let selectedOpponentId, selectedOpponentId != viewerID, selectedOpponentId != seatID,
           let selected = players.first(where: { $0.playerId == selectedOpponentId }) {
            return selected
        }
        let others = players.filter { $0.playerId != viewerID && $0.playerId != seatID }
        return others.first { !$0.isOut } ?? others.first
    }

    var isCompleted: Bool {
        gameStatus == .completed
    }

    var stackTopFirst: [XmageStackObject] {
        let objects = xmage?.stack ?? []
        return source == "xmage-ondevice" ? objects : Array(objects.reversed())
    }

    /// The viewer conceded or was eliminated and the others play on: watch, never act.
    var isSpectating: Bool { human?.isOut == true && !isCompleted }

    /// An AI opponent holds priority and the game waits on its decision.
    var thinkingPlayerID: String? {
        guard !isCompleted, let id = priorityPlayerId, !isViewer(id), promptEnvelopeV2 == nil,
              let player = players.first(where: { $0.playerId == id }), player.isHuman == false, !player.isOut else { return nil }
        return id
    }

    /// Another person at the table holds the decision or priority: the game waits on them, not on the engine.
    var waitingOnPersonID: String? {
        guard !isCompleted, let id = waitingOnPlayerId ?? priorityPlayerId, !isViewer(id),
              let player = players.first(where: { $0.playerId == id }), player.isHuman == true, !player.isOut else { return nil }
        return id
    }

    /// Opponents still in the game.
    var remainingOpponents: [PlayerGameState] {
        players.filter { !isViewer($0.playerId) && !$0.isOut }
    }

    var winnerDisplayNames: [String] {
        let winners = Set(winnerPlayerIds ?? [])
        return players.compactMap { player in
            guard winners.contains(player.playerId) else { return nil }
            return playerLabel(player.playerId)
        }
    }
}

enum MobilePromptKind: String, Codable, Equatable {
    case payment
    case target
    case confirmation
    case cardChoice
    case playerChoice
    case abilityChoice
    case order
    case amount
    case multiAmount
    case pile
    case search
    case combat
    case unsupported
}

struct MobilePromptPresentation: Equatable {
    let kind: MobilePromptKind
    let title: String
    let message: String
    let requiresDetail: Bool
    let isUnsupported: Bool

    static func make(snapshot: GameSnapshot, legalActions: [LegalAction]) -> MobilePromptPresentation? {
        if isCombatSelection(snapshot, legalActions: legalActions) {
            let isBlock = legalActions.contains { $0.type == "declare_blockers" } ||
                normalizedStep(snapshot).contains("declare-block")
            return MobilePromptPresentation(
                kind: .combat,
                title: isBlock ? "Select blockers" : "Select attackers",
                message: snapshot.promptText ?? (isBlock ? "Choose blockers" : "Choose attackers"),
                requiresDetail: false,
                isUnsupported: false
            )
        }

        guard let prompt = snapshot.promptEnvelopeV2 else { return nil }
        let kind = kind(for: prompt)
        let detailKinds: Set<MobilePromptKind> = [.cardChoice, .playerChoice, .abilityChoice, .order, .amount, .multiAmount, .pile, .search, .target, .unsupported]
        let title = title(for: kind, prompt: prompt)
        return MobilePromptPresentation(
            kind: kind,
            title: title,
            message: prompt.message,
            requiresDetail: detailKinds.contains(kind) || optionCount(prompt) > 3,
            isUnsupported: kind == .unsupported
        )
    }

    static func kind(for prompt: PromptEnvelopeV2) -> MobilePromptKind {
        let type = prompt.responseCommand?.type?.lowercased() ?? ""
        let kind = prompt.responseKind.lowercased()
        let method = prompt.method.uppercased()
        if type == "play_mana" || type == "choose_mana" || type == "pay_cost" || type == "play_x_mana" ||
            kind == "mana" || kind == "pay_cost" || kind == "cost" || kind == "x_mana" ||
            method == "GAME_PLAY_MANA" || method == "GAME_PLAY_XMANA" {
            return .payment
        }
        if type == "choose_target" || kind == "target" || method.contains("TARGET") || prompt.targets?.isEmpty == false || prompt.targetIds?.isEmpty == false {
            return .target
        }
        if type == "answer_yes_no" || kind == "confirmation" || prompt.confirmation != nil {
            return .confirmation
        }
        if type == "choose_player" || kind == "player" || prompt.players?.isEmpty == false {
            return .playerChoice
        }
        if type == "choose_ability" || kind == "ability" || prompt.abilities?.isEmpty == false {
            return .abilityChoice
        }
        if type == "order_triggers" || type == "order_items" || kind == "order" || prompt.orderedItems?.isEmpty == false {
            return .order
        }
        if type == "choose_multi_amount" || kind == "multi_amount" || prompt.multiAmounts?.isEmpty == false {
            return .multiAmount
        }
        if type == "choose_amount" || kind == "amount" || prompt.amounts?.isEmpty == false {
            return .amount
        }
        if type == "choose_pile" || kind == "pile" || prompt.piles?.isEmpty == false {
            return .pile
        }
        if type == "search_select" || kind == "search" {
            return .search
        }
        if type == "choose_card" || kind == "card" || prompt.cards?.isEmpty == false || prompt.choices?.isEmpty == false || prompt.modes?.isEmpty == false {
            return .cardChoice
        }
        return .unsupported
    }

    private static func title(for kind: MobilePromptKind, prompt: PromptEnvelopeV2) -> String {
        if prompt.message.localizedLowercase.contains("starting player") {
            return "Starting player"
        }
        switch kind {
        case .payment: return "Pay cost"
        case .target: return "Select target"
        case .confirmation: return "Confirm choice"
        case .cardChoice:
            if prompt.modes?.isEmpty == false { return "Choose mode" }
            return prompt.cards?.isEmpty == false ? "Choose card" : "Make a choice"
        case .playerChoice: return "Choose player"
        case .abilityChoice: return "Choose ability"
        case .order: return "Order choices"
        case .amount: return "Choose amount"
        case .multiAmount: return "Assign amounts"
        case .pile: return "Choose pile"
        case .search: return "Search"
        case .combat: return "Combat"
        case .unsupported:
            return prompt.responseKind.isEmpty ? "XMage prompt" : prompt.responseKind.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private static func optionCount(_ prompt: PromptEnvelopeV2) -> Int {
        (prompt.choices?.count ?? 0) + (prompt.cards?.count ?? 0) + (prompt.targets?.count ?? 0) +
            (prompt.players?.count ?? 0) + (prompt.abilities?.count ?? 0) + (prompt.piles?.count ?? 0) +
            (prompt.amounts?.count ?? 0) + (prompt.multiAmounts?.count ?? 0) + (prompt.orderedItems?.count ?? 0)
    }

    private static func isCombatSelection(_ snapshot: GameSnapshot, legalActions: [LegalAction]) -> Bool {
        legalActions.contains { $0.type == "declare_attackers" || $0.type == "declare_blockers" } ||
            ((snapshot.isViewer(snapshot.waitingOnPlayerId) || snapshot.isViewer(snapshot.priorityPlayerId)) &&
             (normalizedStep(snapshot).contains("declare-attack") || normalizedStep(snapshot).contains("declare-block")) &&
             snapshot.promptEnvelopeV2?.isCombatSelection != false)
    }

    private static func normalizedStep(_ snapshot: GameSnapshot) -> String {
        "\(snapshot.step ?? "") \(snapshot.promptText ?? "")".lowercased()
    }
}

enum MagicMobileActionRejectionCategory: String, Codable, Equatable {
    case staleSnapshot = "stale_snapshot"
    case noLongerLegal = "no_longer_legal"
    case invalidChoice = "invalid_choice"
    case bridgeDisconnected = "bridge_disconnected"
    case xmageWaiting = "xmage_waiting"
    case unknown
}

struct MagicMobileActionRejection: Decodable {
    let category: MagicMobileActionRejectionCategory
    let message: String
    let snapshot: GameSnapshot?

    var shortMessage: String {
        switch category {
        case .staleSnapshot:
            return "Snapshot stale. Refreshed choices."
        case .noLongerLegal:
            return "That action is no longer legal."
        case .invalidChoice:
            return "XMage rejected that choice."
        case .bridgeDisconnected:
            return "Bridge disconnected. Reconnect available."
        case .xmageWaiting:
            return "XMage is still resolving."
        case .unknown:
            return message
        }
    }

    enum CodingKeys: String, CodingKey {
        case category
        case rejectionCategory
        case message
        case error
        case snapshot
    }

    init(category: MagicMobileActionRejectionCategory, message: String, snapshot: GameSnapshot?) {
        self.category = category
        self.message = message
        self.snapshot = snapshot
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawCategory = try container.decodeIfPresent(String.self, forKey: .rejectionCategory) ??
            container.decodeIfPresent(String.self, forKey: .category) ??
            container.decodeIfPresent(String.self, forKey: .error)
        category = Self.category(from: rawCategory)
        message = try container.decodeIfPresent(String.self, forKey: .message) ??
            container.decodeIfPresent(String.self, forKey: .error) ??
            "XMage rejected the action."
        snapshot = try container.decodeIfPresent(GameSnapshot.self, forKey: .snapshot)
    }

    static func category(from raw: String?) -> MagicMobileActionRejectionCategory {
        let text = raw?.lowercased() ?? ""
        if text.contains("stale") || text.contains("revision") { return .staleSnapshot }
        if text.contains("no_longer") || text.contains("no longer") || text.contains("not legal") { return .noLongerLegal }
        if text.contains("invalid") || text.contains("duplicate") || text.contains("disabled") { return .invalidChoice }
        if text.contains("disconnect") || text.contains("unavailable") { return .bridgeDisconnected }
        if text.contains("waiting") || text.contains("pending") { return .xmageWaiting }
        return .unknown
    }
}

struct ActionRejectionNotice: Equatable {
    let category: MagicMobileActionRejectionCategory
    let message: String
    let bridgeRevision: Int?
    let xmageCycle: Int?

    init(rejection: MagicMobileActionRejection) {
        category = rejection.category
        message = rejection.shortMessage
        bridgeRevision = rejection.snapshot?.bridgeRevision
        xmageCycle = rejection.snapshot?.xmageCycle
    }

    var title: String {
        switch category {
        case .staleSnapshot: return "Game state changed"
        case .noLongerLegal: return "Action no longer legal"
        case .invalidChoice: return "Choice rejected"
        case .bridgeDisconnected: return "Connection lost"
        case .xmageWaiting: return "XMage is resolving"
        case .unknown: return "Action not completed"
        }
    }

    var recoveryTitle: String? {
        switch category {
        case .staleSnapshot, .noLongerLegal, .invalidChoice:
            return "Refresh"
        case .bridgeDisconnected:
            return "Reconnect"
        case .xmageWaiting, .unknown:
            return nil
        }
    }
}

enum XmageWaitKind: String, Equatable {
    case yourPriority
    case xmageThinking
    case waitingForBridge
    case bridgeDisconnected
    case actionStillResolving
    case snapshotStale
    case manualReconnectAvailable
}

struct XmageWaitPresentation: Equatable {
    let kind: XmageWaitKind
    let title: String
    let detail: String

    static func make(
        snapshot: GameSnapshot,
        pendingActionId: String?,
        liveUpdateStatus: String,
        elapsedSeconds: TimeInterval = 0,
        didRefresh: Bool = false,
        didReconnect: Bool = false,
        didDiagnose: Bool = false
    ) -> XmageWaitPresentation {
        let live = liveUpdateStatus.lowercased()
        if live.contains("unavailable") || live.contains("disconnect") {
            return XmageWaitPresentation(kind: .bridgeDisconnected, title: "Bridge disconnected", detail: "Reconnect live updates.")
        }
        if pendingActionId != nil {
            return XmageWaitPresentation(kind: .actionStillResolving, title: "Action still resolving", detail: "Waiting for XMage to advance.")
        }
        if snapshot.pendingStatus == "waiting_for_xmage" {
            return XmageWaitPresentation(kind: .waitingForBridge, title: "Waiting for bridge", detail: "XMage accepted the command.")
        }
        if elapsedSeconds >= AIWaitRecoveryPolicy.diagnoseThresholdSeconds, didRefresh, didReconnect, didDiagnose {
            return XmageWaitPresentation(kind: .manualReconnectAvailable, title: "Manual reconnect available", detail: "Automatic refresh, reconnect, and health check already ran.")
        }
        if snapshot.isStalled {
            return XmageWaitPresentation(kind: .snapshotStale, title: "Snapshot stale", detail: "Refresh or reconnect to recover.")
        }
        if snapshot.isViewer(snapshot.priorityPlayerId) || snapshot.isViewer(snapshot.waitingOnPlayerId) {
            return XmageWaitPresentation(kind: .yourPriority, title: "Your priority", detail: "Choose an action.")
        }
        return XmageWaitPresentation(kind: .xmageThinking, title: "XMage thinking", detail: "Waiting for AI or rules resolution.")
    }
}

/// Authoritative mana-payment state from the bridge: present and `active` only
/// while the human is mid-paying for a spell/ability on the stack. Drives the
/// pip tray, gating, and auto-resolve. Absent/inactive = not paying.
struct ManaPayment: Decodable {
    let active: Bool
    let spellName: String?
    let manaCostText: String?
    let remainingText: String?
    let remaining: ManaPips?
}

struct PromptAmountBounds {
    let minimum: Int
    let maximum: Int

    init(minimum: Int?, maximum: Int?) {
        self.minimum = max(Int(Int32.min), minimum ?? 0)
        self.maximum = max(self.minimum, min(Int(Int32.max), maximum ?? Int(Int32.max)))
    }

    func clamp(_ value: Int) -> Int { min(maximum, max(minimum, value)) }

    func stepping(_ value: Int, by delta: Int) -> Int {
        let (next, overflow) = value.addingReportingOverflow(delta)
        return overflow ? (delta < 0 ? minimum : maximum) : clamp(next)
    }
}

struct ManaPips: Decodable {
    let generic: Int
    let W: Int
    let U: Int
    let B: Int
    let R: Int
    let G: Int
    let C: Int
    let total: Int

    /// Ordered (symbol, count) pairs for rendering, generic first then WUBRG/C.
    var orderedColors: [(symbol: String, count: Int)] {
        [("W", W), ("U", U), ("B", B), ("R", R), ("G", G), ("C", C)].filter { $0.count > 0 }
    }
}

struct StartupOpeningPrompt: Decodable, Equatable {
    let promptId: String?
    let method: String?
    let responseKind: String?
    let message: String?
    let playerId: String?
    let bridgeRevision: Int?
    let xmageCycle: Int?
}

extension GameSnapshot {
    var isStalled: Bool {
        pendingStatus == "stalled" || engineHealth?.status == "stalled"
    }

    var isWaitingOnAIOrStalled: Bool {
        isStalled || priorityPlayerId == "ai-1" || waitingOnPlayerId == "ai-1"
    }

    var aiWaitSignature: String {
        "\(id)|\(turn)|\(phase)|\(step ?? "")|\(priorityPlayerId ?? "")|\(waitingOnPlayerId ?? "")|\(pendingStatus ?? "")|\(engineHealth?.status ?? "")|\(bridgeRevision ?? -1)|\(xmageCycle ?? -1)"
    }
}

enum AIWaitRecoveryAction: Equatable {
    case none
    case refresh
    case reconnect
    case diagnose
}

enum AIWaitRecoveryPolicy {
    static let refreshThresholdSeconds: TimeInterval = 10
    static let reconnectThresholdSeconds: TimeInterval = 20
    static let diagnoseThresholdSeconds: TimeInterval = 30

    static func action(
        for snapshot: GameSnapshot,
        elapsedSeconds: TimeInterval,
        didRefresh: Bool,
        didReconnect: Bool,
        didDiagnose: Bool = false
    ) -> AIWaitRecoveryAction {
        guard snapshot.isWaitingOnAIOrStalled else {
            return .none
        }
        if elapsedSeconds >= diagnoseThresholdSeconds, didRefresh, didReconnect, !didDiagnose {
            return .diagnose
        }
        if elapsedSeconds >= reconnectThresholdSeconds, didRefresh, !didReconnect {
            return .reconnect
        }
        if elapsedSeconds >= refreshThresholdSeconds, !didRefresh {
            return .refresh
        }
        return .none
    }
}

struct GameLogEntry: Decodable, Identifiable {
    let id: String
    let message: String
    let createdAt: String?
}

struct PlayerGameState: Decodable, Identifiable {
    let playerId: String
    let displayName: String?
    let life: Int
    let poison: Int
    let commanderTax: Int
    let manaPool: ManaPool?
    let zones: PlayerZones
    let commanderDamage: [String: Int]?
    var commanderTaxKnown: Bool? = nil
    var commanders: [CommanderPublicState]? = nil
    var counters: [String: Int]? = nil
    var monarch: Bool? = nil
    var initiative: Bool? = nil
    /// XMage removed this player from the game: they conceded or lost while others play on.
    var hasLeft: Bool? = nil
    /// False for the engine's AI seats.
    var isHuman: Bool? = nil
    /// Designations such as the City's Blessing.
    var designations: [String]? = nil

    var hasKnownCommanderTax: Bool { commanderTaxKnown ?? true }
    var isOut: Bool { hasLeft == true }

    var id: String { playerId }
}

struct CommanderPublicState: Decodable, Hashable, Identifiable {
    let id: String
    let name: String?
    let ownerPlayerId: String
    let castsFromCommandZone: Int?
    let commanderTax: Int?
    let damageToPlayers: [String: Int]?
}

struct ManaPool: Decodable, Hashable {
    let W: Int
    let U: Int
    let B: Int
    let R: Int
    let G: Int
    let C: Int
}

struct PlayerZones: Decodable {
    let library: [ZoneCard]
    let hand: [ZoneCard]
    let battlefield: [ZoneCard]
    let graveyard: [ZoneCard]
    let exile: [ZoneCard]
    let command: [ZoneCard]
    let stack: [ZoneCard]
    var handCount: Int? = nil
    var libraryCount: Int? = nil

    var visibleHandCount: Int { handCount ?? hand.count }
    var visibleLibraryCount: Int { libraryCount ?? library.count }
}

struct ZoneCard: Decodable, Identifiable, Hashable {
    let instanceId: String
    let card: CardIdentity
    let tapped: Bool?
    let summoningSickness: Bool?
    let cardIcons: [XmageCardIcon]?
    let counters: [String: Int]?
    let power: Int?
    let toughness: Int?
    let isCreaturePermanent: Bool?
    let damage: Int?
    let isAttacking: Bool?
    let blocking: [String]?
    let attachedToInstanceId: String?
    let selectable: Bool?
    let disabledReason: String?
    var reportedPower: String? = nil
    var reportedToughness: String? = nil
    var phasedIn: Bool? = nil

    var isPhasedOut: Bool { phasedIn == false }

    /// Public attachment chains can end at a player (a Curse) or another permanent.
    /// Missing/cyclic links are never assigned to an unrelated player.
    static func enchanting(playerID: String, cards: [ZoneCard]) -> [ZoneCard] {
        let byID = Dictionary(cards.map { ($0.instanceId, $0) }, uniquingKeysWith: { first, _ in first })
        return cards.filter { card in
            var parent = card.attachedToInstanceId
            var visited = Set([card.instanceId])
            while let id = parent {
                if id == playerID { return true }
                guard visited.insert(id).inserted else { return false }
                parent = byID[id]?.attachedToInstanceId
            }
            return false
        }
    }

    var displayPower: String? { reportedPower ?? power.map(String.init) }
    var displayToughness: String? { reportedToughness ?? toughness.map(String.init) }

    var id: String { instanceId }

    init(
        instanceId: String,
        card: CardIdentity,
        tapped: Bool?,
        summoningSickness: Bool?,
        cardIcons: [XmageCardIcon]?,
        counters: [String: Int]?,
        power: Int?,
        toughness: Int?,
        isCreaturePermanent: Bool?,
        damage: Int?,
        isAttacking: Bool?,
        blocking: [String]?,
        attachedToInstanceId: String?,
        selectable: Bool? = nil,
        disabledReason: String? = nil
    ) {
        self.instanceId = instanceId
        self.card = card
        self.tapped = tapped
        self.summoningSickness = summoningSickness
        self.cardIcons = cardIcons
        self.counters = counters
        self.power = power
        self.toughness = toughness
        self.isCreaturePermanent = isCreaturePermanent
        self.damage = damage
        self.isAttacking = isAttacking
        self.blocking = blocking
        self.attachedToInstanceId = attachedToInstanceId
        self.selectable = selectable
        self.disabledReason = disabledReason
    }
}

struct CardIdentity: Decodable, Hashable {
    let name: String
    let typeLine: String
    let oracleText: String?
    /// CardView's visible face cost, not the cost to pay after modifiers or taxes.
    var manaCost: String? = nil
    /// Visible engine token flag; nil for older or redacted identities.
    var isToken: Bool? = nil
    /// Complete visible color set for token-art matching; nil when unavailable or hidden.
    var tokenColors: [String]? = nil
    /// Explicit, face-up copy-token artwork identity; never a hidden source card ID.
    var copySourceArtworkName: String? = nil
    /// Public token template for image lookup; never replaces live CardView state.
    var tokenArtwork: TokenArtworkIdentity? = nil
    /// Your own face-down card: the real card shown, dimmed and marked face down. Nil for anyone else's.
    var faceDown: Bool? = nil
}

struct TokenArtworkIdentity: Decodable, Hashable {
    let name: String
    let typeLine: String
    let oracleText: String
    let power: String?
    let toughness: String?
    let colors: [String]
}

struct FlexibleInt: Decodable, Equatable {
    let value: Int

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int.self) {
            value = number
            return
        }
        if let text = try? container.decode(String.self), let number = Int(text) {
            value = number
            return
        }
        throw DecodingError.typeMismatch(
            Int.self,
            DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected an integer or numeric string.")
        )
    }
}

struct LegalAction: Decodable, Identifiable {
    let id: String
    let type: String
    let playerId: String
    let label: String
    let promptId: String?
    let cardInstanceId: String?
    let cardName: String?
    let manaCost: String?
    let sourceZone: String?
    let sourceInstanceId: String?
    let abilityId: String?
    let targetIds: [String]?
    let validTargetIds: [String]?
    let playerIds: [String]?
    let validPlayerIds: [String]?
    let choiceIds: [String]?
    let cardInstanceIds: [String]?
    let validCardInstanceIds: [String]?
    let modeIds: [String]?
    let orderedIds: [String]?
    let amount: Int?
    let amounts: [Int]?
    let multiAmounts: [XmagePromptMultiAmount]?
    let manaType: String?
    let manaTypes: [String]?
    let pile: FlexibleInt?
    let confirmed: Bool?
    let pay: Bool?
    let useCommandZone: Bool?
    let isPrimary: Bool?
    let requiresTarget: Bool?
    let requiresPayment: Bool?
    let producedMana: [String]?
    let responseKind: String?
    let messageId: Int?
    let minChoices: Int?
    let maxChoices: Int?
    let zoneContext: String?
    let shortLabel: String?
    let commandTemplate: [String: JSONValue]?
    let attackers: [AttackDeclaration]?
    let blockers: [BlockDeclaration]?
    let defenderId: String?
    let defenderKind: String?
    let defenderName: String?
}

extension LegalAction {
    var compactPromptTitle: String {
        switch type {
        case "pass_priority": return "Pass Priority"
        case "resolve_stack", "pass_until_stack_resolved": return "Resolve Stack"
        case "end_turn": return "End Turn"
        case "pass_until_end_of_turn": return "Yield Until End Step"
        case "yield_until_next_turn", "pass_until_next_turn": return "Yield Until Next Turn"
        default: break
        }

        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedShortLabel = shortLabel?.trimmingCharacters(in: .whitespacesAndNewlines)
        let genericAbilityLabels = Set(["ability", "activated ability", "triggered ability"])
        if ["choose_ability", "activate_ability"].contains(type),
           let trimmedShortLabel,
           genericAbilityLabels.contains(trimmedShortLabel.lowercased()),
           !trimmedLabel.isEmpty,
           !genericAbilityLabels.contains(trimmedLabel.lowercased()) {
            return trimmedLabel
        }
        if let trimmedShortLabel, !trimmedShortLabel.isEmpty {
            return trimmedShortLabel
        }
        return trimmedLabel.isEmpty ? type : trimmedLabel
    }

    var effectiveCardInstanceId: String? {
        commandTemplate?["cardInstanceId"]?.stringValue ?? cardInstanceId ?? effectiveSourceInstanceId
    }

    var effectiveSourceInstanceId: String? {
        commandTemplate?["sourceInstanceId"]?.stringValue ?? sourceInstanceId ?? cardInstanceId
    }
}

struct ChoicePrompt: Decodable, Identifiable {
    let id: String
    let playerId: String
    let message: String
    let minChoices: Int
    let maxChoices: Int
    let choices: [ChoicePromptOption]
}

struct ChoicePromptOption: Decodable, Identifiable {
    let id: String
    let label: String
    let cardInstanceId: String?
}

struct PromptEnvelope: Decodable, Identifiable {
    let id: String
    let method: String
    let messageId: Int
    let playerId: String
    let responseKind: String
    let message: String
    let required: Bool?
    let minChoices: Int?
    let maxChoices: Int?
    let totalMin: Int?
    let totalMax: Int?
    let targetIds: [String]?
    let choices: [ChoicePromptOption]?
}

struct PromptEnvelopeV2: Decodable, Identifiable {
    let id: String
    let method: String
    let messageId: Int
    let playerId: String
    let responseKind: String
    let message: String
    let required: Bool?
    let minChoices: Int?
    let maxChoices: Int?
    let totalMin: Int?
    let totalMax: Int?
    let targetIds: [String]?
    let choices: [ChoicePromptOption]?
    let responseCommand: XmageResponseCommand?
    let cards: [ZoneCard]?
    let targets: [ChoicePromptOption]?
    let players: [XmagePromptPlayer]?
    let piles: [XmagePromptPile]?
    let abilities: [XmagePromptAbility]?
    let modes: [ChoicePromptOption]?
    let amounts: [Int]?
    let multiAmounts: [XmagePromptMultiAmount]?
    let manaChoices: [XmagePromptManaChoice]?
    let orderedItems: [ChoicePromptOption]?
    let confirmation: XmagePromptConfirmation?
    let options: [String: JSONValue]?
}

extension PromptEnvelopeV2 {
    /// A yes/no question asked by a card's ability ("you may put a quest counter on …"): XMage can answer it the same
    /// way for the rest of the game. Questions with no source (keep this hand?, mana left in pool) never qualify.
    var canRememberAnswer: Bool {
        method == "GAME_ASK" && options?["originalId"]?.stringValue.flatMap(UUID.init(uuidString:)) != nil
            && options?["autoAnswerMessage"]?.stringValue?.isEmpty == false
    }
    /// XMage's "which triggered ability goes on the stack first" question.
    var isTriggerOrder: Bool { method == "GAME_PICK_ABILITY" }
    /// XMage's attacker or blocker selection (a SELECT the on-device adapter answers with a target). Other target
    /// questions asked during combat, such as Gogo copying an attack trigger or a targeted trick, are ordinary targets.
    var isCombatSelection: Bool {
        method == "GAME_SELECT" && (responseKind.lowercased() == "target" || responseCommand?.type?.lowercased() == "choose_target")
    }
}

struct XmageResponseCommand: Decodable {
    let type: String?
    let promptId: String?
    let messageId: Int?
    let confirmed: Bool?
    let pay: Bool?
}

struct XmagePromptPile: Decodable, Identifiable {
    let id: String
    let label: String
    let cards: [ZoneCard]
}

extension XmagePromptPile {
    var explicitPileNumber: Int? {
        if id == "1" || id == "2" {
            return Int(id)
        }

        let normalizedId = id.lowercased()
        if normalizedId == "pile-1" || normalizedId == "pile_1" || normalizedId == "pile 1" {
            return 1
        }
        if normalizedId == "pile-2" || normalizedId == "pile_2" || normalizedId == "pile 2" {
            return 2
        }

        let normalizedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalizedLabel == "pile 1" || normalizedLabel == "pile-1" || normalizedLabel == "pile_1" {
            return 1
        }
        if normalizedLabel == "pile 2" || normalizedLabel == "pile-2" || normalizedLabel == "pile_2" {
            return 2
        }

        return nil
    }
}

struct XmagePromptAbility: Decodable, Identifiable {
    let id: String
    let label: String
    let rulesText: String?
    let sourceInstanceId: String?
    let sourceCard: ZoneCard?
    let sourceName: String?
    let sourceUnavailableReason: String?
}

struct XmagePromptMultiAmount: Decodable, Identifiable {
    let id: String
    let label: String
    let min: Int
    let max: Int
    let defaultValue: Int?
}

struct XmagePromptPlayer: Decodable, Identifiable {
    let id: String
    let label: String
    let playerId: String
    let life: Int?
    let selectable: Bool?
}

struct XmagePromptManaChoice: Decodable, Identifiable {
    let id: String
    let label: String
    let manaType: String?
    let amount: Int?
}

struct XmagePromptConfirmation: Decodable {
    let yesLabel: String?
    let noLabel: String?
    let defaultValue: Bool?
    let yesCommand: XmageResponseCommand?
    let noCommand: XmageResponseCommand?
}

struct AttackDeclaration: Codable, Equatable {
    let attackerId: String
    let defenderId: String?
}

struct BlockDeclaration: Codable, Equatable {
    let blockerId: String
    let attackerId: String?
}

struct XmageMobileSnapshot: Decodable {
    let schemaVersion: Int
    let gameId: String
    let bridgeRevision: Int
    let xmageCycle: Int?
    let callbackCoverage: [String]
    let stack: [XmageStackObject]
    let combat: [XmageCombatGroup]
    let players: [XmageMobilePlayer]
    let exileZones: [XmageNamedZone]
    let revealed: [XmageNamedZone]
    let lookedAt: [XmageNamedZone]
    let companion: [XmageNamedZone]
    let playableObjects: [XmagePlayableObject]
    let panels: XmagePanels
}

struct XmageProtocolDebug: Decodable {
    let gameId: String?
    let source: String?
    let bridgeRevision: Int?
    let xmageCycle: Int?
    let pendingStatus: String?
    let priorityPlayerId: String?
    let waitingOnPlayerId: String?
    let legalActionCount: Int?
    let legalActionTypes: [String]?
    let promptSummary: XmageProtocolPromptSummary?
}

struct XmageProtocolPromptSummary: Decodable {
    let id: String?
    let method: String?
    let messageId: Int?
    let responseKind: String?
    let responseCommandType: String?
}

struct XmageMobilePlayer: Decodable, Identifiable {
    let playerId: String
    let xmagePlayerId: String?
    let name: String
    let active: Bool
    let hasPriority: Bool
    let timerActive: Bool
    let skipState: XmageSkipState
    let manaPool: ManaPool
    let command: [ZoneCard]
    let zones: XmagePlayerZones

    var id: String { playerId }
}

struct XmageSkipState: Decodable {
    let passedTurn: Bool
    let passedUntilEndOfTurn: Bool
    let passedUntilNextMain: Bool
    let passedUntilStackResolved: Bool
    let passedAllTurns: Bool
    let passedUntilEndStepBeforeMyTurn: Bool
}

struct XmagePlayerZones: Decodable {
    let battlefield: [ZoneCard]
    let graveyard: [ZoneCard]
    let exile: [ZoneCard]
    let sideboard: [ZoneCard]
}

struct XmageStackObject: Decodable, Identifiable {
    let id: String
    let objectId: String?
    let objectType: String?
    let name: String
    let rulesText: String?
    let sourceInstanceId: String?
    let sourceName: String?
    let sourceZone: String?
    let sourceCard: ZoneCard?
    let sourceCardUnavailableReason: String?
    let controllerId: String?
    let controllerXmageId: String?
    let targetIds: [String]?
    let paid: Bool?

    var displayName: String {
        name.isEmpty ? "Stack object" : name
    }

    var displaySourceName: String {
        displaySourceCard?.card.name ?? sourceName ?? "Source unavailable"
    }

    var syntheticTileTitle: String {
        if displayName.localizedCaseInsensitiveContains("ability") {
            return displayName
        }
        if objectType?.localizedCaseInsensitiveContains("ability") == true {
            return "Activated ability"
        }
        return displayName
    }

    var syntheticTileSubtitle: String {
        let source = sourceName?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let source, !source.isEmpty {
            return source
        }
        return "Stack"
    }

    var syntheticTileDetail: String {
        if let rulesText, !rulesText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return rulesText
        }
        if let detail = compactFallbackDetail {
            return detail
        }
        return sourceCardUnavailableReason ?? "Source card image unavailable"
    }

    var displaySourceCard: ZoneCard? {
        guard let sourceCard, !sourceCard.isSyntheticStackAbilityPlaceholder else {
            return nil
        }
        return sourceCard
    }

    var compactFallbackDetail: String? {
        if let sourceCardUnavailableReason, !sourceCardUnavailableReason.isEmpty {
            return sourceCardUnavailableReason
        }
        if displaySourceCard == nil, displaySourceName != "Source unavailable" {
            return "Source: \(displaySourceName)"
        }
        return nil
    }

    var displayMetadata: String? {
        var parts: [String] = []
        if let controllerId, !controllerId.isEmpty {
            parts.append("Controller: \(controllerId)")
        }
        if let sourceZone, !sourceZone.isEmpty {
            parts.append("From: \(sourceZone)")
        }
        if let targetIds, !targetIds.isEmpty {
            parts.append("Targets: \(targetIds.count)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " | ")
    }
}

struct XmageCombatGroup: Decodable, Identifiable {
    let defenderId: String
    let defenderName: String
    let defenderKind: String?
    let blocked: Bool
    let attackers: [ZoneCard]
    let blockers: [ZoneCard]

    var id: String { defenderId }
}

struct XmageNamedZone: Decodable, Identifiable {
    let id: String
    let name: String
    let cards: [ZoneCard]
}

struct XmagePlayableObject: Decodable, Identifiable {
    let sourceInstanceId: String
    let sourceZone: String?
    let cardName: String
    let categories: [String]
    let abilities: [XmagePlayableAbility]

    var id: String { sourceInstanceId }
}

struct XmagePlayableAbility: Decodable, Identifiable {
    let id: String
    let label: String
    let category: String
}

struct XmagePanels: Decodable {
    let stack: Bool
    let command: Bool
    let graveyard: Bool
    let exile: Bool
    let revealed: Bool
    let lookedAt: Bool
    let search: Bool
}

indirect enum JSONValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            self = .string(try container.decode(String.self))
        }
    }

    var stringValue: String? {
        switch self {
        case .string(let value):
            return value
        case .number(let value):
            let intValue = Int(value)
            return value == Double(intValue) ? String(intValue) : String(value)
        case .bool(let value):
            return value ? "true" : "false"
        case .array, .object, .null:
            return nil
        }
    }

    var stringArrayValue: [String]? {
        switch self {
        case .array(let values):
            let strings = values.compactMap(\.stringValue)
            return strings.count == values.count ? strings : nil
        case .string(let value):
            return [value]
        case .number, .bool, .object, .null:
            return nil
        }
    }

    var boolValue: Bool? {
        switch self {
        case .bool(let value):
            return value
        case .string(let value):
            if ["true", "yes"].contains(value.lowercased()) { return true }
            if ["false", "no"].contains(value.lowercased()) { return false }
            return nil
        case .number(let value):
            return value != 0
        case .array, .object, .null:
            return nil
        }
    }
}

struct GameCommand: Encodable {
    let type: String
    let gameId: String
    let playerId: String
    let cardInstanceId: String?
    let sourceInstanceId: String?
    let abilityId: String?
    let promptId: String?
    let messageId: Int?
    let choiceIds: [String]?
    let targetIds: [String]?
    let cardInstanceIds: [String]?
    let modeIds: [String]?
    let sourceInstanceIds: [String]?
    let paymentId: String?
    let abilityIdChoice: String?
    let pile: Int?
    let amount: Int?
    let amounts: [Int]?
    let orderedIds: [String]?
    let useCommandZone: Bool?
    let manaType: String?
    let manaTypes: [String]?
    let playerIds: [String]?
    let confirmed: Bool?
    let pay: Bool?
    let sourceZone: String?
    let fromZone: String?
    let cardName: String?
    let attackers: [AttackDeclaration]?
    let blockers: [BlockDeclaration]?
    let combatComplete: Bool?
    let expectedBridgeRevision: Int?
    /// Standing instructions sent with this answer on engines that list them (docs/PROTOCOL.md "Answer actions"):
    /// "rememberAnswer" (don't ask this card's question again), "rememberTriggerFirst", "passUntilStackResolved".
    var answerActions: [String]? = nil

    init(
        type: String,
        gameId: String,
        playerId: String,
        cardInstanceId: String? = nil,
        sourceInstanceId: String? = nil,
        abilityId: String? = nil,
        promptId: String? = nil,
        messageId: Int? = nil,
        choiceIds: [String]? = nil,
        targetIds: [String]? = nil,
        cardInstanceIds: [String]? = nil,
        modeIds: [String]? = nil,
        sourceInstanceIds: [String]? = nil,
        paymentId: String? = nil,
        abilityIdChoice: String? = nil,
        pile: Int? = nil,
        amount: Int? = nil,
        amounts: [Int]? = nil,
        orderedIds: [String]? = nil,
        useCommandZone: Bool? = nil,
        manaType: String? = nil,
        manaTypes: [String]? = nil,
        playerIds: [String]? = nil,
        confirmed: Bool? = nil,
        pay: Bool? = nil,
        sourceZone: String? = nil,
        fromZone: String? = nil,
        cardName: String? = nil,
        attackers: [AttackDeclaration]? = nil,
        blockers: [BlockDeclaration]? = nil,
        combatComplete: Bool? = nil,
        expectedBridgeRevision: Int? = nil
    ) {
        self.type = type
        self.gameId = gameId
        self.playerId = playerId
        self.cardInstanceId = cardInstanceId
        self.sourceInstanceId = sourceInstanceId
        self.abilityId = abilityId
        self.promptId = promptId
        self.messageId = messageId
        self.choiceIds = choiceIds
        self.targetIds = targetIds
        self.cardInstanceIds = cardInstanceIds
        self.modeIds = modeIds
        self.sourceInstanceIds = sourceInstanceIds
        self.paymentId = paymentId
        self.abilityIdChoice = abilityIdChoice
        self.pile = pile
        self.amount = amount
        self.amounts = amounts
        self.orderedIds = orderedIds
        self.useCommandZone = useCommandZone
        self.manaType = manaType
        self.manaTypes = manaTypes
        self.playerIds = playerIds
        self.confirmed = confirmed
        self.pay = pay
        self.sourceZone = sourceZone
        self.fromZone = fromZone
        self.cardName = cardName
        self.attackers = attackers
        self.blockers = blockers
        self.combatComplete = combatComplete
        self.expectedBridgeRevision = expectedBridgeRevision
    }
}

extension CardIdentity {
    public var isLand: Bool {
        typeLine.localizedCaseInsensitiveContains("land")
    }

    public var isCreature: Bool {
        typeLine.localizedCaseInsensitiveContains("creature")
    }

    public var isPlaneswalker: Bool {
        typeLine.localizedCaseInsensitiveContains("planeswalker")
    }

    public var isArtifact: Bool {
        typeLine.localizedCaseInsensitiveContains("artifact")
    }

    public var isEnchantment: Bool {
        typeLine.localizedCaseInsensitiveContains("enchantment")
    }
}

extension ZoneCard {
    public var isCreature: Bool {
        isCreaturePermanent ?? card.isCreature
    }

    public var showsPowerToughness: Bool {
        displayPower != nil && displayToughness != nil && isCreature
    }

    public var isPromptSelectable: Bool {
        selectable ?? true
    }

    var isSyntheticStackAbilityPlaceholder: Bool {
        let name = card.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let type = card.typeLine.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return name == "ability" || name == "activated ability" || name == "triggered ability" || type == "card"
    }

    func accessibilityLabel(zoneName: String? = nil, selected: Bool = false, legal: Bool = false, pending: Bool = false) -> String {
        var parts = ["\(zoneName?.isEmpty == false ? zoneName! : "Game") card", card.name]
        if !card.typeLine.isEmpty {
            parts.append(card.typeLine)
        }
        if tapped == true {
            parts.append("tapped")
        }
        if summoningSickness == true {
            parts.append("summoning sick")
        }
        let iconHints = visibleXmageIcons.compactMap(\.displayText)
        if !iconHints.isEmpty {
            parts.append(contentsOf: iconHints)
        }
        if isAttacking == true {
            parts.append("attacking")
        }
        if showsPowerToughness, let power = displayPower, let toughness = displayToughness {
            parts.append("\(power)/\(toughness)")
        }
        let counterHints = counterBadges.map { "\($0.label) counter \($0.count)" }
        if !counterHints.isEmpty {
            parts.append(contentsOf: counterHints)
        }
        if legal {
            parts.append("playable")
        }
        if pending {
            parts.append("pending")
        }
        if selected {
            parts.append("selected")
        }
        return parts.joined(separator: ", ")
    }

    func accessibilityIdentifier(zoneName: String? = nil) -> String {
        let zone = Self.accessibilitySlug(zoneName?.isEmpty == false ? zoneName! : "game")
        let name = Self.accessibilitySlug(card.name)
        let shortId = Self.accessibilitySlug(String(instanceId.prefix(8)))
        return "card-\(zone)-\(name)-\(shortId)"
    }

    private static func accessibilitySlug(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics
        let scalars = value.lowercased().unicodeScalars.map { scalar in
            allowed.contains(scalar) ? Character(scalar) : "-"
        }
        return String(scalars)
            .split(separator: "-")
            .joined(separator: "-")
    }
}

struct XmageCardIcon: Decodable, Hashable {
    let iconType: String
    let resourceName: String?
    let category: String?
    let text: String?
    let hint: String?

    /// Native Gson serializes CardIconType as an enum name, without its category.
    static func nativeCategory(for iconType: String) -> String? {
        switch iconType.uppercased() {
        case "PLAYABLE_COUNT": return "PLAYABLE_COUNT"
        case "COMMANDER", "RINGBEARER", "OTHER_HAS_TARGETS": return "COMMANDER"
        case "SYSTEM_COMBINED", "SYSTEM_DEBUG": return "SYSTEM"
        case "ABILITY_MENACE": return "ABILITY"
        default: return assetName(for: iconType) == nil ? nil : "ABILITY"
        }
    }

    /// No bundled XMage menace asset exists. Render this engine signal as text.
    var textBadge: String? { iconType == "ABILITY_MENACE" ? "Menace" : nil }

    private static let keywordTypes: [String: String] = [
        "flying": "ABILITY_FLYING", "defender": "ABILITY_DEFENDER", "deathtouch": "ABILITY_DEATHTOUCH",
        "lifelink": "ABILITY_LIFELINK", "double strike": "ABILITY_DOUBLE_STRIKE", "first strike": "ABILITY_FIRST_STRIKE",
        "trample": "ABILITY_TRAMPLE", "hexproof": "ABILITY_HEXPROOF", "infect": "ABILITY_INFECT",
        "indestructible": "ABILITY_INDESTRUCTIBLE", "vigilance": "ABILITY_VIGILANCE", "reach": "ABILITY_REACH",
        "haste": "ABILITY_HASTE", "ward": "ABILITY_WARD", "shroud": "ABILITY_SHROUD", "protection": "ABILITY_PROTECTION",
        "prowess": "ABILITY_PROWESS", "wither": "ABILITY_WITHER", "toxic": "ABILITY_TOXIC", "undying": "ABILITY_UNDYING", "persist": "ABILITY_UNDYING",
        "fear": "ABILITY_EVASION", "intimidate": "ABILITY_EVASION", "shadow": "ABILITY_EVASION", "skulk": "ABILITY_EVASION", "horsemanship": "ABILITY_EVASION",
    ]

    /// Keywords with no picture of their own; they don't hide the others on their line.
    private static let plainKeywords: Set<String> = ["menace", "flash", "changeling", "plainswalk", "islandwalk", "swampwalk", "mountainwalk", "forestwalk"]

    /// What a small card shows last: it matters for a turn, or only when you cast something.
    private static let lastTypes: Set<String> = ["ABILITY_HASTE", "ABILITY_PROWESS"]

    /// One keyword as the rules write it ("toxic 1", "ward {2}", "ward—pay 3 life", "protection from red"), or nil.
    private static func keyword(_ part: String) -> (type: String, text: String?)? {
        if let type = keywordTypes[part] { return (type, ["ABILITY_EVASION", "ABILITY_UNDYING"].contains(type) ? part.prefix(1).uppercased() + part.dropFirst() : nil) }
        let head = String(part.prefix { $0.isLetter })
        guard ["toxic", "ward", "protection", "hexproof"].contains(head), let type = keywordTypes[head] else { return nil }
        let rest = part.dropFirst(head.count)
        switch head {
        case "toxic": guard Int(rest.trimmingCharacters(in: .whitespaces)) != nil else { return nil }
        case "ward": guard rest.hasPrefix(" {") || rest.hasPrefix("—") || rest.hasPrefix("&mdash;") || rest.hasPrefix(" —") || rest.hasPrefix("-") else { return nil }
        default: guard rest.hasPrefix(" from ") else { return nil }
        }
        return (type, head.prefix(1).uppercased() + head.dropFirst() + rest)
    }

    /// XMage draws Toxic with Infect's icon, and Ward and Shroud with Hexproof's. Here each has its own.
    var named: XmageCardIcon {
        guard ["ABILITY_INFECT", "ABILITY_HEXPROOF"].contains(iconType.uppercased()), let word = displayText?.lowercased() else { return self }
        guard let own = ["toxic", "ward", "shroud", "protection"].first(where: word.hasPrefix), let type = Self.keywordTypes[own] else { return self }
        return XmageCardIcon(iconType: type, resourceName: nil, category: category, text: displayText, hint: nil)
    }

    /// The number in "Toxic 2".
    var number: Int? { iconType == "ABILITY_TOXIC" ? displayText.flatMap { Int($0.filter(\.isNumber)) } : nil }

    /// What to draw: a picture in the asset catalogue, with the number to cut out of it after a dot ("xmage-icon-toxic.2").
    var pictureName: String? { Self.assetName(for: iconType).map { name in number.map { "\(name).\($0)" } ?? name } }

    /// Readable name for a keyword icon ("ABILITY_DOUBLE_STRIKE" → "Double strike").
    static func keywordName(for iconType: String) -> String? {
        guard iconType.hasPrefix("ABILITY_"), assetName(for: iconType) != nil else { return nil }
        let words = iconType.dropFirst("ABILITY_".count).replacingOccurrences(of: "_", with: " ").lowercased()
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// Keyword icons from rules lines made only of keywords, such as "Flying" or
    /// "Vigilance, trample (reminder text)". Sentences that merely mention a keyword
    /// ("Creatures you control have flying") never count. Menace is excluded: the
    /// engine projects it from the permanent's live abilities (see ViewProjector).
    static func keywordIcons(rules: String?, name: String? = nil) -> [XmageCardIcon] {
        guard let rules else { return [] }
        var found: [(type: String, text: String?)] = [], toxic = 0
        let selves = (["{this}", "this creature"] + [name, name?.components(separatedBy: ",").first].compactMap { $0?.lowercased() }).map { $0 + " can't be blocked" }
        for rawLine in rules.split(whereSeparator: \.isNewline) {
            // Reminders come as "<i>(…)</i>".
            let line = rawLine.replacingOccurrences(of: #"<[^>]*>"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "."))).replacingOccurrences(of: "’", with: "'").lowercased()
            guard !line.isEmpty else { continue }
            if selves.contains(line) { found.append(("ABILITY_EVASION", "Can't be blocked")); continue }
            let parts = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            let words = parts.compactMap(keyword)
            guard words.count + parts.filter(plainKeywords.contains).count == parts.count else { continue }
            for word in words {
                // Each Toxic counts: a creature with toxic 1 twice gives two.
                if word.type == "ABILITY_TOXIC" { toxic += word.text.flatMap { Int($0.filter(\.isNumber)) } ?? 0 }
                if !found.contains(where: { $0.type == word.type }) { found.append(word) }
            }
        }
        return (found.filter { !lastTypes.contains($0.type) } + found.filter { lastTypes.contains($0.type) }).map {
            XmageCardIcon(iconType: $0.type, resourceName: nil, category: "ABILITY", text: $0.type == "ABILITY_TOXIC" ? "Toxic \(toxic)" : $0.text, hint: nil)
        }
    }

    static func assetName(for iconType: String) -> String? {
        switch iconType.uppercased() {
        case "PLAYABLE_COUNT": return "xmage-icon-playable-count"
        case "ABILITY_FLYING": return "xmage-icon-flying"
        case "ABILITY_DEFENDER": return "xmage-icon-defender"
        case "ABILITY_DEATHTOUCH": return "xmage-icon-deathtouch"
        case "ABILITY_LIFELINK": return "xmage-icon-lifelink"
        case "ABILITY_DOUBLE_STRIKE": return "xmage-icon-double-strike"
        case "ABILITY_FIRST_STRIKE": return "xmage-icon-first-strike"
        case "ABILITY_CREW": return "xmage-icon-crew"
        case "ABILITY_TRAMPLE": return "xmage-icon-trample"
        case "ABILITY_HEXPROOF": return "xmage-icon-hexproof"
        case "ABILITY_INFECT": return "xmage-icon-infect"
        case "ABILITY_INDESTRUCTIBLE": return "xmage-icon-indestructible"
        case "ABILITY_VIGILANCE": return "xmage-icon-vigilance"
        case "ABILITY_CLASS_LEVEL": return "xmage-icon-class-level"
        case "ABILITY_REACH": return "xmage-icon-reach"
        case "ABILITY_TOXIC": return "xmage-icon-toxic"
        case "ABILITY_WITHER": return "xmage-icon-wither"
        case "ABILITY_HASTE": return "xmage-icon-haste"
        case "ABILITY_WARD": return "xmage-icon-ward"
        case "ABILITY_PROTECTION": return "xmage-icon-protection"
        case "ABILITY_SHROUD": return "xmage-icon-shroud"
        case "ABILITY_PROWESS": return "xmage-icon-prowess"
        case "ABILITY_EVASION": return "xmage-icon-evasion"
        case "ABILITY_UNDYING": return "xmage-icon-undying"
        case "OTHER_FACEDOWN": return "xmage-icon-facedown"
        case "OTHER_COST_X": return "xmage-icon-cost-x"
        case "OTHER_HAS_RESTRICTIONS": return "xmage-icon-restrictions"
        case "OTHER_HAS_TARGETS": return "xmage-icon-targets"
        case "RINGBEARER": return "xmage-icon-ringbearer"
        case "COMMANDER": return "xmage-icon-commander"
        case "SYSTEM_COMBINED": return "xmage-icon-combined"
        default: return nil
        }
    }

    var displayText: String? {
        for value in [text, hint] {
            if let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return value
            }
        }
        return nil
    }
}

extension ZoneCard {
    var visibleXmageIcons: [XmageCardIcon] {
        let engine = (cardIcons ?? []).filter { icon in
            guard icon.category?.caseInsensitiveCompare("ABILITY") == .orderedSame || icon.category?.caseInsensitiveCompare("COMMANDER") == .orderedSame else {
                return false
            }
            return XmageCardIcon.assetName(for: icon.iconType) != nil || icon.textBadge != nil
        }.map(\.named)
        // XMage does not always attach keyword icons. The engine's rules text for a
        // visible permanent lists its current abilities, so a bare keyword line there
        // ("Flying", "Vigilance, trample") fills in any missing keyword icon.
        let present = Set(engine.map { $0.iconType.uppercased() })
        let derived = XmageCardIcon.keywordIcons(rules: card.oracleText, name: card.name)
        // The rules count every Toxic, so their number wins over the engine's icon.
        let toxic = derived.first { $0.iconType == "ABILITY_TOXIC" }
        var seen = Set<String>()
        return (engine.map { $0.iconType == "ABILITY_TOXIC" ? toxic ?? $0 : $0 }.filter { $0.iconType != "ABILITY_TOXIC" || seen.insert($0.iconType).inserted })
            + derived.filter { !present.contains($0.iconType) }
    }

    var counterBadges: [CardCounterBadge] {
        (counters ?? [:])
            .filter { $0.value > 0 }
            .map { CardCounterBadge(name: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                if lhs.priority != rhs.priority {
                    return lhs.priority < rhs.priority
                }
                return lhs.label < rhs.label
            }
    }
}

struct CardCounterBadge: Hashable {
    let name: String
    let count: Int

    var label: String {
        let lower = name.lowercased()
        if lower.contains("+1") || lower.contains("p1p1") {
            return "+1/+1"
        }
        if lower.contains("-1") || lower.contains("m1m1") {
            return "-1/-1"
        }
        if lower.contains("loyalty") {
            return "LOY"
        }
        if lower.contains("shield") {
            return "SHD"
        }
        return name
            .replacingOccurrences(of: " counter", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "counter", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
    }

    var priority: Int {
        let lower = name.lowercased()
        if lower.contains("+1") || lower.contains("p1p1") { return 0 }
        if lower.contains("-1") || lower.contains("m1m1") { return 1 }
        if lower.contains("loyalty") { return 2 }
        if lower.contains("shield") { return 3 }
        return 4
    }
}

extension JSONDecoder {
    static var magicMobile: JSONDecoder {
        JSONDecoder()
    }
}

/// The round the table is in, for the board's "TURN" labels. XMage's turn number counts every player's turn (turn 9
/// of a two-player game is the fifth time round), so this counts the turns of the player who went first instead.
/// Display only: the engine, game records and saved games keep the engine's turn number.
///
/// Fed every snapshot of one game, in order. A turn taken straight after the same player's turn is an extra turn
/// and starts no round. If the first player is out, the next turn's player leads. Joining a game part-way (a resumed
/// save), or an unseen gap of turns, falls back to turns / players still in, which is exact until someone is out.
struct TableRounds {
    private var gameID: String?
    private var leader: String?
    private var lastTurn = 0
    private var lastActive: String?
    private var round = 1

    static func estimate(turn: Int, playersIn: Int) -> Int {
        let n = max(1, playersIn)
        return max(1, (max(1, turn) + n - 1) / n)
    }

    /// The round for this snapshot, or nil before the first turn has begun.
    mutating func observe(_ snapshot: GameSnapshot) -> Int? {
        let turn = snapshot.turn
        guard turn > 0, let active = snapshot.activePlayerId else { return lastTurn > 0 ? round : nil }
        let living = snapshot.players.filter { !$0.isOut }.map(\.playerId)
        let n = max(1, living.count)
        if snapshot.id != gameID || turn < lastTurn {
            self = TableRounds()
            gameID = snapshot.id
        }
        if lastTurn == 0 {
            // First sight of the game: turn 1 (or a turn that starts a round by the count) names the leader.
            round = Self.estimate(turn: turn, playersIn: n)
            leader = (turn - 1) % n == 0 ? active : nil
        } else if turn > lastTurn {
            if turn - lastTurn > 1 { round += (turn - lastTurn - 1) / n }
            if let leader, living.contains(leader) {
                if active == leader, lastActive != leader { round += 1 }
            } else {
                // The leader is unknown or out: count by turns, and let a round's first turn name the leader again.
                if leader != nil { leader = active } else {
                    round = Self.estimate(turn: turn, playersIn: n)
                    if (turn - 1) % n == 0 { leader = active }
                }
            }
        }
        lastTurn = turn
        lastActive = active
        return round
    }
}
