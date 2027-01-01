import Foundation

// Board FX phase 1: turn successive public snapshots into presentation events.
// XMage stays the source of truth. These events only decorate a transition the
// client has already applied, and they never read beyond the viewer's snapshot.

/// The clock every board effect keeps. In a debug build `MAGICMOBILE_BOARD_FX_SLOW=10` runs it ten times slower, together with the
/// simulator's own Slow Animations: a slow simulator then draws every frame, and the recording is played ten times faster
/// (`scripts/ci/board_motion_record.sh`). Everything that waits for an effect waits on this clock.
enum BoardFXTime {
    #if DEBUG
    static let slowdown: Double = ProcessInfo.processInfo.environment["MAGICMOBILE_BOARD_FX_SLOW"].flatMap(Double.init).map { max(1, $0) } ?? 1
    private static let launch = Date()
    static var now: Date { slowdown == 1 ? Date() : launch.addingTimeInterval(Date().timeIntervalSince(launch) / slowdown) }
    #else
    static let slowdown: Double = 1
    static var now: Date { Date() }
    #endif

    static func sleep(_ seconds: TimeInterval) async throws { try await Task.sleep(nanoseconds: UInt64(max(0, seconds) * slowdown * 1_000_000_000)) }
}

enum BoardFXZone: String, Equatable {
    case hand, library, battlefield, graveyard, exile, command, stack
}

enum BoardFXTint: String, Equatable {
    case white, blue, black, red, green, multicolor, colorless

    init(card: CardIdentity) {
        let colors = Self.colors(of: card)
        switch colors.count {
        case 0: self = .colorless
        case 1:
            switch colors.first {
            case "W": self = .white
            case "U": self = .blue
            case "B": self = .black
            case "R": self = .red
            default: self = .green
            }
        default: self = .multicolor
        }
    }
}

extension BoardFXTint {
    /// The colours of a land's basic types, in WUBRG order.
    static func landColors(_ typeLine: String) -> [String] {
        zip(["plains", "island", "swamp", "mountain", "forest"], ["W", "U", "B", "R", "G"]).filter { typeLine.lowercased().contains($0.0) }.map(\.1)
    }

    /// A card's colours in WUBRG order: from its mana cost, else (a token) its printed colours.
    static func colors(of card: CardIdentity) -> [String] {
        let order = ["W", "U", "B", "R", "G"]
        var found = Set<String>()
        if let manaCost = card.manaCost?.uppercased() {
            for symbol in order where manaCost.contains(symbol) { found.insert(symbol) }
        }
        if found.isEmpty, let tokenColors = card.tokenColors {
            for color in tokenColors {
                switch color.lowercased() {
                case "w", "white": found.insert("W")
                case "u", "blue": found.insert("U")
                case "b", "black": found.insert("B")
                case "r", "red": found.insert("R")
                case "g", "green": found.insert("G")
                default: break
                }
            }
        }
        return order.filter(found.contains)
    }
}

/// What a card arriving on the battlefield sounds like (BoardFXSound plays it). A basic land sounds like its place
/// (water, fire and leaves are only ever the lands'). Nothing gets a wood knock (Caleb, round 13, 2026-10-19): a
/// creature plays its type's voice alone, or lands as a card placed on the table (with a soft thud at 5+ mana) when its
/// type has no voice yet; artifacts, enchantments and planeswalkers each have one sound.
enum BoardFXArrivalSound: Equatable {
    /// "plains", "island", "swamp", "mountain" or "forest".
    case basicLand(String)
    /// A land with no basic land type.
    case otherLand
    /// `voice` is the slot of the first of its creature types that has one (`creatureVoices`); with none it lands as a
    /// card placed on the table, `heavy` adding a soft thud.
    case creature(heavy: Bool, voice: String?)
    /// Every planeswalker plays the one planeswalker sound: its subtype is its name, not a race (Caleb, round 13).
    case artifact, enchantment, planeswalker
    /// Anything else (a battle): a card placed on the table.
    case other

    static let basicLandTypes = ["plains", "island", "swamp", "mountain", "forest"]
    /// Creature subtype to its voice slot (a `creature-<slot>` GameSound). Grow it here, in BoardEventTimeline.kt and in
    /// build_game_audio.py's CREATURE_VOICES. A card plays the first of its subtypes listed: a Human Wizard is a Human.
    static let creatureVoices: [String: String] = [
        "human": "human", "goblin": "goblin", "elf": "elf", "dragon": "dragon", "drake": "dragon", "sliver": "sliver",
        "squirrel": "squirrel", "orc": "orc", "ogre": "orc", "troll": "orc", "giant": "giant", "bear": "bear",
        "dinosaur": "dinosaur", "beast": "beast", "hydra": "beast", "horror": "horror", "demon": "horror", "wurm": "horror",
        "boar": "horror", "rat": "rat", "mouse": "rat", "rabbit": "critter", "fox": "critter", "otter": "critter",
        "weasel": "critter", "hamster": "critter", "faerie": "faerie", "angel": "angel", "archon": "angel",
        "vampire": "vampire", "bat": "vampire", "zombie": "zombie", "skeleton": "zombie", "wolf": "wolf", "werewolf": "wolf",
        "dog": "wolf", "jackal": "wolf", "cat": "cat", "bird": "bird", "phoenix": "bird", "ooze": "ooze", "wizard": "wizard",
        "insect": "insect", "spider": "insect", "scorpion": "insect", "eldrazi": "eldrazi",
    ]
    static func plan(card: CardIdentity, isToken: Bool, commander: Bool) -> BoardFXArrivalSound {
        let typeLine = card.typeLine.lowercased()
        let parts = typeLine.replacingOccurrences(of: " - ", with: "—").components(separatedBy: "—")
        let types = parts[0].split(whereSeparator: { !$0.isLetter }).map(String.init)
        let subtypes = parts.dropFirst().joined(separator: " ").split(whereSeparator: { !$0.isLetter }).map(String.init)
        if types.contains("land") {
            // "Land — Forest Island" sounds like a Forest.
            return subtypes.first(where: basicLandTypes.contains).map(BoardFXArrivalSound.basicLand) ?? .otherLand
        }
        if types.contains("creature") {
            let heavy = commander || (!isToken && BoardFXManaValue.of(card.manaCost) >= 5)
            return .creature(heavy: heavy, voice: subtypes.lazy.compactMap { creatureVoices[$0] }.first)
        }
        if types.contains("planeswalker") { return .planeswalker }
        if types.contains("artifact") { return .artifact }
        if types.contains("enchantment") { return .enchantment }
        return .other
    }
}

/// The sound of a spell being cast (BoardFXSound plays it): by card type, never colour. A permanent spell gets a soft
/// swipe; it lands with its own arrival sound.
enum BoardFXCastSound: Equatable {
    case instant, sorcery, permanent

    static func of(_ card: CardIdentity?) -> BoardFXCastSound {
        let types = (card?.typeLine.lowercased() ?? "").replacingOccurrences(of: " - ", with: "—")
            .components(separatedBy: "—")[0].split(whereSeparator: { !$0.isLetter })
        if types.contains("instant") { return .instant }
        if types.contains("sorcery") { return .sorcery }
        return .permanent
    }
}

/// Printed mana value from a visible cost such as "{3}{B}{B}". X counts as zero.
enum BoardFXManaValue {
    static func of(_ cost: String?) -> Int {
        guard let cost, let regex = try? NSRegularExpression(pattern: #"\{([^}]+)\}"#) else { return 0 }
        let text = cost as NSString
        return regex.matches(in: cost, range: NSRange(location: 0, length: text.length)).reduce(0) { total, match in
            let symbol = text.substring(with: match.range(at: 1)).uppercased()
            if let number = Int(symbol) { return total + number }
            if symbol == "X" || symbol == "Y" || symbol == "Z" { return total }
            // {2/W} costs two; other hybrid and Phyrexian symbols cost one.
            if symbol.hasPrefix("2/") { return total + 2 }
            return total + 1
        }
    }
}

/// Cheap change key: the board recomputes FX state only when this moves.
struct BoardFXRevisionKey: Equatable {
    let gameID: String
    let bridgeRevision: Int?
    let xmageCycle: Int?
    let turn: Int
    let lives: [Int]

    init(snapshot: GameSnapshot) {
        gameID = snapshot.id
        bridgeRevision = snapshot.bridgeRevision
        xmageCycle = snapshot.xmageCycle
        turn = snapshot.turn
        lives = snapshot.players.map(\.life)
    }
}

/// Minimal public board state used for diffing.
struct BoardFXState: Equatable {
    struct Card: Equatable {
        let id: String
        let playerID: String
        let zone: BoardFXZone
        let name: String
        let tint: BoardFXTint
        let damage: Int
        let counters: Int
        let attacking: Bool
        var blocking: [String] = []
        var isLand = false
        var isToken = false
        /// Combat keywords, read only for cards attacking or blocking.
        var keywords: Set<CombatKeyword> = []
        /// Counters by XMage name ("+1/+1", "loyalty", ...), for the counter moment.
        var counterKinds: [String: Int] = [:]
        var power: Int?
        var toughness: Int?
        var phasedOut = false
        var tapped = false
        /// What an Aura or an Equipment sits on.
        var attachedTo: String? = nil
        var isCreature = false
        var isPlaneswalker = false
        /// The mana a basic land type stands for, "W" to "G".
        var landColors: [String] = []
        /// Its place in its zone, as the board lays it out.
        var place = 0
    }

    struct StackItem: Equatable {
        let id: String
        let name: String
        let controllerID: String?
        let tint: BoardFXTint
        var isAbility = false
        var manaValue = 0
        /// The permanent an ability belongs to, and what the object names as its targets (BoardFXContext).
        var sourceID: String? = nil
        var targets: [String] = []
        /// What its rules text says it does (BoardFXMomentReader).
        var counters = false
        var leavesAWayOut = false
        var shuffles = false
        var isPermanentSpell = false
        /// Its colours, "W" to "G" (BoardFXShow).
        var colors: [String] = []
    }

    let gameID: String
    let step: String
    let lives: [String: Int]
    let cards: [String: Card]
    let stack: [StackItem]
    /// Attacker instance ID to the defending player or permanent ID (public combat groups).
    let defenders: [String: String]
    /// Non-token card names currently in any command zone (commanders).
    let commandNames: Set<String>
    /// Attackers whose combat group is blocked, even if every blocker has since left.
    let blockedAttackers: Set<String>
    /// How many cards each player holds, and how many are left in their library.
    var hands: [String: Int] = [:]
    var libraries: [String: Int] = [:]
    /// Whose turn, who is out, poison, commander damage and mana (BoardFXMoments).
    var table = Table()

    init(gameID: String, step: String, lives: [String: Int], cards: [String: Card], stack: [StackItem] = [],
         defenders: [String: String] = [:], commandNames: Set<String> = [], blockedAttackers: Set<String> = []) {
        self.gameID = gameID
        self.step = step
        self.lives = lives
        self.cards = cards
        self.stack = stack
        self.defenders = defenders
        self.commandNames = commandNames
        self.blockedAttackers = blockedAttackers
    }

    init(snapshot: GameSnapshot) {
        gameID = snapshot.id
        step = (snapshot.step ?? snapshot.phase).lowercased().replacingOccurrences(of: "_", with: "-")
        lives = Dictionary(snapshot.players.map { ($0.playerId, $0.life) }, uniquingKeysWith: { first, _ in first })
        var cards: [String: Card] = [:]
        var commandNames = Set<String>()
        for player in snapshot.players {
            let zones: [(BoardFXZone, [ZoneCard])] = [
                (.hand, player.zones.hand), (.library, player.zones.library),
                (.battlefield, player.zones.battlefield), (.graveyard, player.zones.graveyard),
                (.exile, player.zones.exile), (.command, player.zones.command), (.stack, player.zones.stack),
            ]
            for (zone, zoneCards) in zones {
                for (place, card) in zoneCards.enumerated() where cards[card.instanceId] == nil {
                    cards[card.instanceId] = Card(
                        id: card.instanceId, playerID: player.playerId, zone: zone,
                        name: card.card.name, tint: BoardFXTint(card: card.card),
                        damage: card.damage ?? 0,
                        counters: (card.counters ?? [:]).values.reduce(0, +),
                        attacking: card.isAttacking == true,
                        blocking: card.blocking ?? [],
                        isLand: card.card.isLand,
                        isToken: card.card.isToken == true,
                        keywords: zone == .battlefield && card.isInCombat ? Set(card.combatKeywords) : [],
                        counterKinds: zone == .battlefield ? (card.counters ?? [:]) : [:],
                        power: zone == .battlefield ? card.power : nil,
                        toughness: zone == .battlefield ? card.toughness : nil,
                        phasedOut: zone == .battlefield && card.isPhasedOut,
                        tapped: zone == .battlefield && card.tapped == true,
                        attachedTo: zone == .battlefield ? card.attachedToInstanceId : nil,
                        isCreature: zone == .battlefield && card.isCreature,
                        isPlaneswalker: zone == .battlefield && card.card.isPlaneswalker,
                        landColors: zone == .battlefield && card.card.isLand ? BoardFXTint.landColors(card.card.typeLine) : [],
                        place: place)
                }
            }
            for card in player.zones.command where card.card.isToken != true {
                commandNames.insert(card.card.name)
            }
        }
        self.cards = cards
        self.commandNames = commandNames
        stack = snapshot.stackTopFirst.map { object in
            let source = object.displaySourceCard
            let tint = object.sourceCard.map { BoardFXTint(card: $0.card) } ?? .colorless
            let ability = object.objectType?.localizedCaseInsensitiveContains("ability") == true
                || object.displayName.localizedCaseInsensitiveContains("ability")
            let text = (object.rulesText ?? source?.card.oracleText ?? "").lowercased(), type = source?.card.typeLine.lowercased() ?? ""
            return StackItem(id: object.id, name: object.displayName, controllerID: object.controllerId, tint: tint,
                             isAbility: ability, manaValue: BoardFXManaValue.of(source?.card.manaCost),
                             sourceID: object.sourceInstanceId, targets: object.targetIds ?? [],
                             counters: text.range(of: #"\bcounter (target|that|it\b|up to|all|each)"#, options: .regularExpression) != nil,
                             leavesAWayOut: text.contains("unless"), shuffles: text.contains("shuffle"),
                             isPermanentSpell: !ability && !type.isEmpty && !type.contains("instant") && !type.contains("sorcery"),
                             colors: source.map { BoardFXTint.colors(of: $0.card) } ?? [])
        }
        var defenders: [String: String] = [:]
        var blocked = Set<String>()
        for group in snapshot.xmage?.combat ?? [] {
            for attacker in group.attackers {
                defenders[attacker.instanceId] = group.defenderId
                if group.blocked { blocked.insert(attacker.instanceId) }
            }
        }
        self.defenders = defenders
        blockedAttackers = blocked
        hands = Dictionary(snapshot.players.map { ($0.playerId, $0.zones.visibleHandCount) }, uniquingKeysWith: { first, _ in first })
        table = Table(snapshot: snapshot)
        libraries = Dictionary(snapshot.players.map { ($0.playerId, $0.zones.visibleLibraryCount) }, uniquingKeysWith: { first, _ in first })
    }
}

/// Which counter moment plays: a green gem for +1/+1, a violet drip for -1/-1, a blue shield for loyalty, a brass coin
/// for any other counter.
enum BoardFXCounterKind: Equatable, Hashable {
    case plusOne, minusOne, loyalty, other

    init(name: String) {
        switch name.lowercased().replacingOccurrences(of: " ", with: "") {
        case "+1/+1", "p1p1": self = .plusOne
        case "-1/-1", "m1m1": self = .minusOne
        case "loyalty": self = .loyalty
        default: self = .other
        }
    }

    /// What the counters do, not how many arrived: two -1/-1 counters read "-2/-2", never "+2".
    func label(delta: Int) -> String {
        func signed(_ value: Int) -> String { value >= 0 ? "+\(value)" : "\(value)" }
        switch self {
        case .plusOne, .minusOne: return "\(signed(stats * delta))/\(signed(stats * delta))"
        case .loyalty, .other: return signed(delta)
        }
    }

    /// The power and toughness one counter of this kind adds.
    var stats: Int {
        switch self {
        case .plusOne: return 1
        case .minusOne: return -1
        default: return 0
        }
    }
}

/// How much ceremony a stack object gets.
enum BoardFXSpellWeight: Equatable {
    case ability, spell, big, commander
}

/// How a permanent arrives: straight to its slot, or shown at the center first.
enum BoardFXEntrance: Equatable {
    case plain, showcase, commander
}

enum BoardFXStrikeTarget: Equatable {
    case card(String), player(String)
    /// A player's library, for a line to what was drawn.
    case library(String)
}

enum BoardFXEvent: Equatable {
    case spellCast(stackID: String, name: String, controllerID: String?, tint: BoardFXTint, weight: BoardFXSpellWeight)
    case attackDeclared(cardID: String, tint: BoardFXTint)
    case blockDeclared(cardID: String, attackerID: String)
    /// XMage's first-strike combat damage step: a "First strike" label spans its strikes,
    /// damage and deaths, and the regular damage waits for it (see BoardFXScheduler).
    case firstStrikeBeat
    /// `firstStrike` marks a strike in the first-strike damage step.
    case combatStrike(attackerID: String, target: BoardFXStrikeTarget, tint: BoardFXTint, firstStrike: Bool = false)
    case damageMarked(cardID: String, amount: Int)
    case leftBattlefield(cardID: String, playerID: String, to: BoardFXZone?, tint: BoardFXTint)
    case enteredBattlefield(cardID: String, playerID: String, from: BoardFXZone?, tint: BoardFXTint, entrance: BoardFXEntrance)
    /// Counters of one kind added (`delta` > 0) or removed (`delta` < 0).
    case countersChanged(cardID: String, kind: BoardFXCounterKind, delta: Int)
    /// Power and toughness changed by something other than counters (a pump, an anthem, a shrink).
    case statsChanged(cardID: String, power: Int, toughness: Int)
    /// Phased out (`out`) or back in. The tile shows the phased-out state itself; this is the moment.
    case phased(cardID: String, out: Bool)
    /// The same permanent now shows another face (transform, flip, day/night).
    case transformed(cardID: String, name: String)
    /// Another player gained control of the permanent.
    case controlChanged(cardID: String, from: String, to: String)
    case lifeChanged(playerID: String, delta: Int)
    // Only on the Arena board (BoardFXContext):
    /// From the permanent (nil: the stack card) that caused a change to what changed.
    case abilityLine(from: String?, to: BoardFXStrikeTarget, tint: BoardFXTint, boon: Bool)
    /// Cards went from a library to a hand. Never which ones.
    case cardsDrawn(playerID: String, count: Int)
    /// Something else tapped it.
    case tappedDown(cardID: String)
    /// What BoardFXMomentReader reads: turns, mana, piles, attachments, players going out.
    case moment(BoardFXMoment)

    /// Presentation order inside one snapshot transition.
    var order: Int {
        switch self {
        case .spellCast: return 0
        case .attackDeclared: return 1
        case .blockDeclared: return 2
        case .firstStrikeBeat: return 3
        case let .combatStrike(_, _, _, firstStrike): return firstStrike ? 4 : 5
        case .abilityLine: return 5
        case .damageMarked, .cardsDrawn, .tappedDown: return 6
        case .leftBattlefield: return 7
        case let .phased(_, out): return out ? 7 : 8
        case .enteredBattlefield, .transformed, .controlChanged: return 8
        case .countersChanged, .statsChanged: return 9
        case .lifeChanged: return 10
        case .moment: return 11
        }
    }

    /// Subject of the first-strike label, which is about the step, not a card.
    static let firstStrikeSubject = "first-strike"

    /// Card, stack object or player the effect is about.
    var subjectID: String {
        switch self {
        case let .spellCast(id, _, _, _, _), let .leftBattlefield(id, _, _, _), let .damageMarked(id, _),
             let .enteredBattlefield(id, _, _, _, _), let .countersChanged(id, _, _), let .attackDeclared(id, _),
             let .blockDeclared(id, _), let .combatStrike(id, _, _, _), let .lifeChanged(id, _),
             let .statsChanged(id, _, _), let .phased(id, _), let .transformed(id, _), let .controlChanged(id, _, _),
             let .cardsDrawn(id, _), let .tappedDown(id):
            return id
        case let .abilityLine(_, target, _, _):
            switch target { case let .card(id), let .player(id), let .library(id): return id }
        case let .moment(moment): return moment.subjects.first ?? ""
        case .firstStrikeBeat:
            return Self.firstStrikeSubject
        }
    }

    /// Every card it needs the face of.
    var subjectIDs: [String] { if case let .moment(moment) = self { return moment.subjects }; return [subjectID] }

    /// Life totals and the first-strike label are always shown; they carry game information.
    var isEssential: Bool {
        switch self {
        case .lifeChanged, .firstStrikeBeat: return true
        default: return false
        }
    }

    /// Strikes and lines keep their own caps (BoardFXContext), so many attackers never use up the numbers and deaths.
    var isCappedAlready: Bool {
        switch self {
        case .combatStrike, .abilityLine: return true
        default: return false
        }
    }

    /// A strike in the regular combat damage step.
    var isRegularStrike: Bool {
        if case .combatStrike(_, _, _, false) = self { return true }
        return false
    }
}

enum BoardEventDiffer {
    /// Steps before combat damage; leaving them with attackers present means damage was dealt.
    static let preDamageSteps: Set<String> = ["combat", "begin-combat", "declare-attackers", "declare-blockers"]
    /// Spells at or above this printed mana value get the big-spell flash.
    static let bigSpellManaValue = 6

    static func events(from old: BoardFXState, to new: BoardFXState, commanders: Set<String> = []) -> [BoardFXEvent] {
        // A new game, reconnect to another match or design preview swap is a cut, not a transition.
        guard old.gameID == new.gameID else { return [] }
        var events: [BoardFXEvent] = []

        let oldStackIDs = Set(old.stack.map(\.id))
        var castNames = Set<String>()
        for item in new.stack where !oldStackIDs.contains(item.id) {
            let weight: BoardFXSpellWeight
            if item.isAbility { weight = .ability }
            else if commanders.contains(item.name) { weight = .commander }
            else if item.manaValue >= bigSpellManaValue { weight = .big }
            else { weight = .spell }
            if !item.isAbility { castNames.insert(item.name) }
            events.append(.spellCast(stackID: item.id, name: item.name, controllerID: item.controllerID, tint: item.tint, weight: weight))
        }
        // A permanent spell that was on the stack flies from there, without a second showcase.
        let resolvedNames = Set(old.stack.filter { !$0.isAbility }.map(\.name)).union(castNames)

        var claimedArrivals = Set<String>()
        for card in old.cards.values.sorted(by: { $0.id < $1.id }) where card.zone == .battlefield {
            if let next = new.cards[card.id] {
                if next.zone != .battlefield {
                    events.append(.leftBattlefield(cardID: card.id, playerID: card.playerID, to: next.zone, tint: card.tint))
                }
                continue
            }
            // XMage can assign a new object ID when a card changes zones. Match the
            // same name arriving in a public zone of the same player; otherwise unknown.
            let arrival = new.cards.values
                .filter { $0.playerID == card.playerID && $0.name == card.name && old.cards[$0.id] == nil && !claimedArrivals.contains($0.id) }
                .filter { [.graveyard, .exile, .command].contains($0.zone) }
                .min { $0.id < $1.id }
            if let arrival { claimedArrivals.insert(arrival.id) }
            events.append(.leftBattlefield(cardID: card.id, playerID: card.playerID, to: arrival?.zone, tint: card.tint))
        }

        for card in new.cards.values.sorted(by: { $0.id < $1.id }) where card.zone == .battlefield {
            let previous = old.cards[card.id]
            guard let previous, previous.zone == .battlefield else {
                var source = previous?.zone
                let entrance: BoardFXEntrance
                if !card.isToken && commanders.contains(card.name) && resolvedNames.contains(card.name) {
                    // Its cast was the commander's big moment (Caleb, 2026-10-02): coming off the
                    // stack it simply flies to its place.
                    entrance = .plain
                    source = .stack
                } else if !card.isToken && commanders.contains(card.name) {
                    // Put onto the battlefield without a visible cast: the ceremony plays here.
                    entrance = .commander
                } else if resolvedNames.contains(card.name) && source != .hand {
                    entrance = .plain
                    source = .stack
                } else if !card.isLand && !card.isToken && (source == nil || source == .hand) {
                    // Cast and resolved between two snapshots: nobody saw it on the stack.
                    entrance = .showcase
                } else {
                    entrance = .plain
                }
                events.append(.enteredBattlefield(cardID: card.id, playerID: card.playerID, from: source, tint: card.tint, entrance: entrance))
                continue
            }
            if card.attacking && !previous.attacking {
                events.append(.attackDeclared(cardID: card.id, tint: card.tint))
            }
            if let attacker = card.blocking.first, previous.blocking.isEmpty {
                events.append(.blockDeclared(cardID: card.id, attackerID: attacker))
            }
            if card.damage > previous.damage {
                events.append(.damageMarked(cardID: card.id, amount: card.damage - previous.damage))
            }
            events += permanentChanges(from: previous, to: card)
        }

        events += combatStrikes(from: old, to: new)

        for (playerID, life) in new.lives.sorted(by: { $0.key < $1.key }) {
            if let previous = old.lives[playerID], previous != life {
                events.append(.lifeChanged(playerID: playerID, delta: life - previous))
            }
        }

        return events.enumerated()
            .sorted { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }
            .map(\.element)
    }

    /// Combat damage, one beat per damage step. XMage reports its first-strike step
    /// ("first-combat-damage") when a creature in combat has first or double strike:
    /// entering it plays the "First strike" beat with the attackers that strike first;
    /// leaving it plays the regular strikes. A transition that skips the first-strike
    /// snapshot plays both beats, first strikers first, but cannot tell which damage came
    /// from which step, so damage and deaths follow the regular strikes.
    static func combatStrikes(from old: BoardFXState, to new: BoardFXState) -> [BoardFXEvent] {
        let firstStep = firstStrikeStep
        let afterDamage = !preDamageSteps.contains(new.step) && new.step != firstStep
        let attackers = old.cards.values.sorted(by: { $0.id < $1.id }).filter { $0.zone == .battlefield && $0.attacking }
        func strikes(_ cards: [BoardFXState.Card], firstStrike: Bool) -> [BoardFXEvent] {
            cards.compactMap { attacker in
                strikeTarget(attacker, old: old, new: new).map {
                    BoardFXEvent.combatStrike(attackerID: attacker.id, target: $0, tint: attacker.tint, firstStrike: firstStrike)
                }
            }
        }
        let first = attackers.filter { CombatKeyword.strikesFirst(keywords(of: $0.id, old: old, new: new)) }
        let regular = attackers.filter { CombatKeyword.strikesInRegularStep(keywords(of: $0.id, old: old, new: new)) }
        if preDamageSteps.contains(old.step) && new.step == firstStep {
            return [.firstStrikeBeat] + strikes(first, firstStrike: true)
        }
        if old.step == firstStep && afterDamage {
            return strikes(regular, firstStrike: false)
        }
        guard preDamageSteps.contains(old.step) && afterDamage else { return [] }
        let firstStrikes = strikes(first, firstStrike: true)
        if firstStrikes.isEmpty { return strikes(attackers, firstStrike: false) }
        return [.firstStrikeBeat] + firstStrikes + strikes(regular, firstStrike: false)
    }

    /// What changed on a permanent that stayed on the battlefield, besides combat and damage: who controls it, its face,
    /// phasing, counters by kind and power/toughness beyond what the counters explain.
    static func permanentChanges(from previous: BoardFXState.Card, to card: BoardFXState.Card) -> [BoardFXEvent] {
        var events: [BoardFXEvent] = []
        if card.playerID != previous.playerID {
            events.append(.controlChanged(cardID: card.id, from: previous.playerID, to: card.playerID))
        }
        if card.name != previous.name {
            events.append(.transformed(cardID: card.id, name: card.name))
        }
        if card.phasedOut != previous.phasedOut {
            events.append(.phased(cardID: card.id, out: card.phasedOut))
        }
        var byKind: [BoardFXCounterKind: Int] = [:]
        for name in Set(previous.counterKinds.keys).union(card.counterKinds.keys) {
            let delta = (card.counterKinds[name] ?? 0) - (previous.counterKinds[name] ?? 0)
            if delta != 0 { byKind[BoardFXCounterKind(name: name), default: 0] += delta }
        }
        // A snapshot without counter names still shows the total going up (older fixtures).
        if byKind.isEmpty && card.counterKinds.isEmpty && previous.counterKinds.isEmpty && card.counters != previous.counters {
            byKind[.other] = card.counters - previous.counters
        }
        let kinds: [BoardFXCounterKind] = [.plusOne, .minusOne, .loyalty, .other]
        for kind in kinds {
            if let delta = byKind[kind], delta != 0 { events.append(.countersChanged(cardID: card.id, kind: kind, delta: delta)) }
        }
        // A new face has new printed stats, so only the same face reports a change.
        if card.name == previous.name, let power = card.power, let toughness = card.toughness,
           let oldPower = previous.power, let oldToughness = previous.toughness {
            let fromCounters = byKind.reduce(0) { $0 + $1.key.stats * $1.value }
            let dPower = power - oldPower - fromCounters, dToughness = toughness - oldToughness - fromCounters
            if dPower != 0 || dToughness != 0 {
                events.append(.statsChanged(cardID: card.id, power: dPower, toughness: dToughness))
            }
        }
        return events
    }

    /// XMage's first-strike combat damage step, normalized like `BoardFXState.step`.
    static let firstStrikeStep = "first-combat-damage"

    static func keywords(of id: String, old: BoardFXState, new: BoardFXState) -> Set<CombatKeyword> {
        (old.cards[id]?.keywords ?? []).union(new.cards[id]?.keywords ?? [])
    }

    /// Blocker first, then the public combat defender, then the first opponent. A blocked
    /// attacker whose blockers have all left deals no combat damage unless it has trample.
    static func strikeTarget(_ attacker: BoardFXState.Card, old: BoardFXState, new: BoardFXState) -> BoardFXStrikeTarget? {
        let blockers = (old.cards.values.filter { $0.zone == .battlefield && $0.blocking.contains(attacker.id) }
            + new.cards.values.filter { $0.zone == .battlefield && $0.blocking.contains(attacker.id) }).map(\.id).sorted()
        if let blocker = blockers.first { return .card(blocker) }
        if old.blockedAttackers.contains(attacker.id) || new.blockedAttackers.contains(attacker.id),
           !keywords(of: attacker.id, old: old, new: new).contains(.trample) {
            return nil
        }
        if let defender = old.defenders[attacker.id] ?? new.defenders[attacker.id] {
            if old.lives[defender] != nil { return .player(defender) }
            if old.cards[defender] != nil { return .card(defender) }
        }
        let opponent = old.lives.keys.sorted().first { $0 != attacker.playerID }
        return .player(opponent ?? attacker.playerID)
    }
}

enum BoardFXLevel: String, CaseIterable, Identifiable {
    case full, reduced, off

    static let key = "magicmobile.boardEffectsLevel"
    static let defaultValue = BoardFXLevel.full.rawValue

    var id: String { rawValue }

    var title: String {
        switch self {
        case .full: return "Full"
        case .reduced: return "Reduced"
        case .off: return "Off"
        }
    }

    /// Effects are skipped while a combo loop repeats (ComboLoop); the board shows where it ends.
    nonisolated(unsafe) static var suppressedForLoop = false
    /// A combo loop repeats, short or long: one counter runs up instead of scenes (ComboCounter).
    nonisolated(unsafe) static var loopRuns = false

    /// System Reduce Motion always caps the level at `.reduced`.
    static func resolved(stored: String, reduceMotion: Bool) -> BoardFXLevel {
        if suppressedForLoop { return .off }
        let level = BoardFXLevel(rawValue: stored) ?? .full
        return reduceMotion && level == .full ? .reduced : level
    }
}

/// Whose clock the board's effects keep. The Hearth board reads every spell at the centre; the Arena board keeps the
/// reference game's pace (measured from its gameplay video, `GAP_ANALYSIS.md` §2): a spell of yours lands on the stack card
/// in about 0.3 s, an opponent's is revealed for about 1.6 s, a trigger reaches the stack in 0.5 s, an arrival takes
/// 0.6 s and strikes land one after another, 0.45 s each.
enum BoardFXPace: Equatable, Sendable { case hearth, arena }

/// How long the board shows what the others do (Settings, Gameplay; the web's Game speed). Standard is the reference's pace:
/// an opponent's spell is read for about 1.6 s. Fast halves that, Relaxed lets it stay longer. Your own plays never wait.
enum GameSpeed: String, CaseIterable, Sendable {
    case relaxed, standard, fast

    static let key = "magicmobile.gameSpeed"
    static func resolved(_ stored: String?) -> GameSpeed { stored.flatMap(GameSpeed.init(rawValue:)) ?? .standard }

    var title: String {
        switch self {
        case .relaxed: return String(localized: "Relaxed")
        case .standard: return String(localized: "Standard")
        case .fast: return String(localized: "Fast")
        }
    }

    var scale: Double {
        switch self {
        case .relaxed: return 1.5
        case .standard: return 1
        case .fast: return 0.5
        }
    }

    /// What this speed stretches or shortens: everything the game waits on, except a spell of your own.
    func scale(for event: BoardFXEvent, viewerID: String?) -> Double {
        switch event {
        case let .spellCast(_, _, controllerID, _, weight):
            return weight == .ability || controllerID == nil || controllerID == viewerID ? 1 : scale
        case .enteredBattlefield, .leftBattlefield, .combatStrike, .firstStrikeBeat: return scale
        default: return 1
        }
    }
}

struct ScheduledBoardFX: Equatable, Identifiable {
    let id: Int
    let event: BoardFXEvent
    let delay: TimeInterval
    let duration: TimeInterval
    /// Particles, shake and large motion are omitted when false.
    let usesMotion: Bool
    var pace: BoardFXPace = .hearth
    /// How a combat strike hits (Arena board).
    var strike: BoardFXStrike? = nil
    /// The permanent whose ability this is: it answers first.
    var answers: String? = nil

    var end: TimeInterval { delay + duration }

    /// Light, sparks and dust that settle after an effect is over. Only drawn: nothing waits for it.
    var aftermath: TimeInterval {
        guard pace == .arena, usesMotion else { return 0 }
        switch event {
        case .combatStrike: return 0.5
        case .abilityLine: return 0.3
        // The last hit's light and dust.
        case .moment(.knockedOut), .moment(.countered): return 0.4
        case .damageMarked: return 0.25
        default: return 0
        }
    }

    /// When a card arriving with this effect lands in its slot (the tile appears): an arrival's flight,
    /// or a stolen card dragged home on the taker's chain.
    var landing: TimeInterval {
        guard usesMotion else { return delay }
        switch event {
        case let .enteredBattlefield(_, _, _, _, entrance):
            // The Arena board flies every arrival plainly from the stack card.
            return delay + duration * BoardFXScheduler.landingFraction(pace == .arena ? .plain : entrance)
        case .controlChanged: return delay + duration * BoardFXScheduler.stealLandingFraction
        default: return delay
        }
    }

    /// When the next group of effects may begin. Spell showcases finish first,
    /// strikes hand over at impact, and showcased arrivals once they land.
    var handoff: TimeInterval {
        switch event {
        case let .spellCast(_, _, _, _, weight):
            guard usesMotion else { return delay + 0.4 }
            if pace == .arena { return weight == .ability ? delay + 0.3 : end - min(0.3, duration * 0.3) }
            return weight == .ability ? delay + 0.55 : end - 0.3
        case .combatStrike where usesMotion:
            return delay + duration * BoardFXScheduler.strikeImpactFraction
        case .abilityLine:
            // What it did shows as it arrives.
            return delay + (usesMotion ? BoardFXScheduler.lineTravel : 0.06)
        case .firstStrikeBeat:
            // The label opens the beat; its strikes follow at once.
            return delay + (usesMotion ? 0.15 : 0.06)
        case let .enteredBattlefield(_, _, _, _, entrance) where usesMotion && entrance != .plain && pace == .hearth:
            return landing
        default:
            return delay + (usesMotion ? 0.16 : 0.06)
        }
    }

    /// When the effects after this one may begin (the next group in its batch, or a later snapshot's). A spell is read
    /// to the end and a card leaving play finishes before anything else moves (Caleb, 2026-10-15: an opponent's Path to
    /// Exile flashed by while the next plays already ran behind it); everything else hands off as before.
    var release: TimeInterval {
        switch event {
        case let .spellCast(_, _, _, _, weight) where weight != .ability: return end
        case .leftBattlefield: return end
        default: return handoff
        }
    }

    /// Until when a later snapshot's effects wait: a spell read and a departure until they end (`release`), a showcase
    /// until it hands off, and the first-strike beat until it ends, so the regular damage never overlaps it.
    var holdsLaterBatchesUntil: TimeInterval? {
        if case .firstStrikeBeat = event { return end }
        if release != handoff { return release }
        return isSequential ? handoff : nil
    }

    /// Showcases share the center of the board, so they play one after another.
    var isSequential: Bool {
        guard usesMotion else { return false }
        // The reference's strikes land one after another, each with its own number.
        if pace == .arena, case .combatStrike = event { return true }
        switch event {
        case let .spellCast(_, _, _, _, weight): return weight != .ability
        case let .enteredBattlefield(_, _, _, _, entrance): return entrance != .plain
        default: return false
        }
    }

    /// Smart auto-pass waits for this effect before the game moves on (Caleb, 2026-10-14): a spell read at
    /// the centre, a showcase arrival, a card leaving play, a combat hit. Abilities and triggers, life, damage
    /// and counters never wait, so a stack of repeated triggers still resolves at full speed.
    var holdsSmartPass: Bool {
        switch event {
        case let .spellCast(_, _, _, _, weight): return weight != .ability
        case let .enteredBattlefield(_, _, _, _, entrance): return entrance != .plain
        case .leftBattlefield, .combatStrike, .firstStrikeBeat: return true
        default: return false
        }
    }
}

enum BoardFXScheduler {
    /// Decorative effects per transition; board wipes collapse to the first few.
    static let decorativeLimit = 10
    static let stagger: TimeInterval = 0.07
    /// A board wipe on the Arena board (three or more permanents leaving in one update): they leave one after another,
    /// this far apart, so you can see what went (Caleb, 2026-10-21). The whole cascade stays within `sweepSpread`, and
    /// smart pass still waits no longer than BoardPresentationHold.maximumWait; the engine is never slowed.
    static let sweepStep: TimeInterval = 0.16
    static let sweepSpread: TimeInterval = 1.2
    static let sweepMinimum = 3
    /// Effects never wait more than this for a showcase from an earlier snapshot (a spell read, then what it removed).
    static let maximumHold: TimeInterval = 4

    /// The gap between the reference's strikes: 11–13 frames at 30 fps.
    static let arenaStrikeSpacing: TimeInterval = 0.38

    /// However many attack, their strikes are over within this (first strike and regular damage each).
    static let volley: TimeInterval = 1.6
    /// Three flashes a second at most.
    static let flashGap: TimeInterval = 0.335
    static func strikeSpacing(_ count: Int) -> TimeInterval {
        guard count > 2 else { return arenaStrikeSpacing }
        return min(arenaStrikeSpacing, (volley - arenaDuration(of: .combatStrike(attackerID: "", target: .player(""), tint: .colorless), motion: true, viewerID: nil))
                   / Double(count - 1))
    }
    /// A line from what caused a change reaches it this soon. What it did then takes that much less, so nothing is longer.
    static let lineTravel: TimeInterval = 0.17

    static func schedule(_ events: [BoardFXEvent], level: BoardFXLevel, firstID: Int = 0,
                         hold: TimeInterval = 0, pace: BoardFXPace = .hearth, viewerID: String? = nil,
                         speed: GameSpeed = .standard, context: BoardFXContext = .none) -> [ScheduledBoardFX] {
        guard level != .off else { return [] }
        let motion = level == .full
        var decorativeCount = 0
        var kept: [BoardFXEvent] = []
        for event in events {
            if event.isEssential || (!context.isEmpty && event.isCappedAlready) {
                kept.append(event)
            } else if decorativeCount < decorativeLimit {
                decorativeCount += 1
                kept.append(event)
            }
        }
        var result: [ScheduledBoardFX] = []
        let departures = kept.filter { if case .leftBattlefield = $0 { return true } else { return false } }.count
        let sweepGap = pace == .arena && motion && departures >= sweepMinimum
            ? min(sweepStep, sweepSpread / Double(departures - 1)) * speed.scale : nil
        let lines = kept.contains { if case .abilityLine = $0 { return true } else { return false } }
        func spacing(_ firstStrike: Bool) -> TimeInterval {
            guard !context.isEmpty else { return arenaStrikeSpacing }
            return strikeSpacing(kept.filter { if case .combatStrike(_, _, _, firstStrike) = $0 { return true } else { return false } }.count)
        }
        var lastFlash = -TimeInterval.infinity
        var departureIndex = 0
        var groupStart = min(max(hold, 0), maximumHold)
        var sequentialCursor = groupStart
        var previousOrder: Int?
        var indexInGroup = 0
        for event in kept {
            if let previousOrder, previousOrder != event.order {
                groupStart = result.map(\.release).max() ?? groupStart
                // Regular damage waits a short beat after the first strikers' hits.
                if event.isRegularStrike, let beat = firstStrikeBeatEnd(result, motion: motion) {
                    groupStart = max(groupStart, beat)
                }
                sequentialCursor = groupStart
                indexInGroup = 0
            }
            previousOrder = event.order
            var duration = duration(of: event, motion: motion, pace: pace, viewerID: viewerID) * speed.scale(for: event, viewerID: viewerID)
            if lines, motion, event.order > 5 { duration = max(min(duration, 0.4), duration - lineTravel) }
            let id = firstID + result.count
            let probe = ScheduledBoardFX(id: id, event: event, delay: 0, duration: duration, usesMotion: motion, pace: pace)
            let fx: ScheduledBoardFX
            if probe.isSequential {
                fx = ScheduledBoardFX(id: id, event: event, delay: sequentialCursor, duration: duration, usesMotion: motion, pace: pace)
                if pace == .arena, case .combatStrike = event {
                    sequentialCursor = fx.delay + spacing(!event.isRegularStrike) * speed.scale
                } else {
                    sequentialCursor = fx.handoff + 0.1
                }
            } else if let sweepGap, case .leftBattlefield = event {
                fx = ScheduledBoardFX(id: id, event: event, delay: groupStart + Double(departureIndex) * sweepGap,
                                      duration: duration, usesMotion: motion, pace: pace)
                departureIndex += 1
            } else {
                // Lines leave together, and what they reach changes together.
                let gap = event.order == 5 && lines ? 0 : lines ? 0.015 : motion ? stagger : 0.02
                let delay = groupStart + Double(indexInGroup) * gap
                fx = ScheduledBoardFX(id: id, event: event, delay: delay, duration: duration, usesMotion: motion, pace: pace)
                indexInGroup += 1
            }
            result.append(fx)
            switch event {
            case let .combatStrike(id, _, _, _):
                guard var strike = context.strikes[id] else { break }
                strike.flashes = fx.handoff - lastFlash >= flashGap
                if strike.flashes { lastFlash = fx.handoff }
                result[result.count - 1].strike = strike
            case let .spellCast(id, _, _, _, .ability): result[result.count - 1].answers = context.abilitySources[id]
            default: break
            }
        }
        // The label spans its beat, so a later snapshot's regular damage waits for it too.
        if let index = result.firstIndex(where: { $0.event == .firstStrikeBeat }) {
            let label = result[index]
            let end = firstStrikeBeatEnd(result, motion: motion) ?? label.end
            result[index] = ScheduledBoardFX(id: label.id, event: label.event, delay: label.delay,
                                             duration: max(label.duration, end - label.delay), usesMotion: motion, pace: pace)
        }
        return result
    }

    /// What leaves at once leaves as one wave over the table: the times stay, and the cards take them in the order they lie in.
    static func sweep(_ scheduled: [ScheduledBoardFX], upward: Bool, height: (String) -> Double?) -> [ScheduledBoardFX] {
        let leaving = scheduled.indices.filter { if case .leftBattlefield = scheduled[$0].event { return true }; return false }
        guard leaving.count >= sweepMinimum, !scheduled.contains(where: { $0.strike != nil }) else { return scheduled }
        let places = leaving.compactMap { index in height(scheduled[index].event.subjectID).map { (index: index, y: upward ? -$0 : $0) } }
        guard places.count == leaving.count else { return scheduled }
        var out = scheduled
        for (place, from) in zip(places.sorted { ($0.y, $0.index) < ($1.y, $1.index) }, leaving.sorted { scheduled[$0].delay < scheduled[$1].delay }) {
            let fx = scheduled[place.index]
            out[place.index] = ScheduledBoardFX(id: fx.id, event: fx.event, delay: scheduled[from].delay, duration: fx.duration, usesMotion: fx.usesMotion, pace: fx.pace, strike: fx.strike, answers: fx.answers)
        }
        return out
    }

    /// The pause between the first-strike beat and the regular damage.
    static func firstStrikeBeatPause(motion: Bool) -> TimeInterval { motion ? 0.3 : 0.15 }

    /// When the first-strike beat is over: a short pause after its strikes, and, when the
    /// batch holds only that step, after its damage and deaths too.
    static func firstStrikeBeatEnd(_ scheduled: [ScheduledBoardFX], motion: Bool) -> TimeInterval? {
        let combined = scheduled.contains { $0.event.isRegularStrike }
        let beat = scheduled.filter { fx in
            switch fx.event {
            case .combatStrike(_, _, _, true): return true
            case .damageMarked, .leftBattlefield: return !combined
            default: return false
            }
        }
        guard scheduled.contains(where: { $0.event == .firstStrikeBeat }), let end = beat.map(\.end).max() else { return nil }
        return end + firstStrikeBeatPause(motion: motion)
    }

    /// Share of a plain arrival spent flying before the card lands (Full level only).
    static let arrivalFlightFraction = 0.42
    /// Share of a strike spent winding up and charging before impact.
    static let strikeImpactFraction = 0.42
    /// A steal: the taker's chain reaches the card and hooks it by this share, and has dragged it home by the next.
    static let stealHookFraction = 0.28
    static let stealLandingFraction = 0.72

    static func landingFraction(_ entrance: BoardFXEntrance) -> Double {
        switch entrance {
        case .plain: return arrivalFlightFraction
        case .showcase: return 0.82
        case .commander: return 0.8
        }
    }

    static func duration(of event: BoardFXEvent, motion: Bool, pace: BoardFXPace = .hearth, viewerID: String? = nil) -> TimeInterval {
        if pace == .arena { return arenaDuration(of: event, motion: motion, viewerID: viewerID) }
        switch event {
        case let .spellCast(_, _, _, _, weight):
            // Long enough to read the card at the center before it moves on.
            switch weight {
            case .ability: return motion ? 1.3 : 1.1
            case .spell: return motion ? 2.4 : 1.5
            case .big: return motion ? 2.7 : 1.5
            case .commander: return motion ? 3.1 : 1.6
            }
        case let .enteredBattlefield(_, _, _, _, entrance):
            guard motion else { return 0.9 }
            switch entrance {
            case .plain: return 1.0
            case .showcase: return 2.5
            case .commander: return 3.1
            }
        case .leftBattlefield: return motion ? 0.95 : 0.9
        case .damageMarked: return 0.8
        case .countersChanged: return motion ? 1.0 : 0.7
        case .statsChanged: return motion ? 1.0 : 0.8
        case .phased: return motion ? 1.1 : 0.7
        case .transformed: return motion ? 0.9 : 0.6
        case .controlChanged: return motion ? 1.5 : 0.7
        case .attackDeclared: return motion ? 0.7 : 0.6
        case .blockDeclared: return motion ? 0.8 : 0.6
        case .combatStrike: return motion ? 0.95 : 0.6
        case .firstStrikeBeat: return motion ? 1.2 : 1.0
        case .lifeChanged: return motion ? 1.3 : 0.9
        case .abilityLine, .cardsDrawn, .tappedDown, .moment: return arenaDuration(of: event, motion: motion, viewerID: viewerID)
        }
    }

    /// The reference game's beats (GAP_ANALYSIS.md §2, at 30 fps): your spell drops onto the stack card in 8–10 frames and
    /// stays readable there; an opponent's grows for ~12 frames, holds ~24–30 and settles in ~9 (about 1.6 s, the reveal
    /// smart pass waits for); a trigger grows and flares in 15; a card lands in under 8 plus its settle; a strike is
    /// 12–14 frames; the attack and block marks drop in at once.
    static func arenaDuration(of event: BoardFXEvent, motion: Bool, viewerID: String?) -> TimeInterval {
        switch event {
        case let .spellCast(_, _, controllerID, _, weight):
            let yours = controllerID == nil || controllerID == viewerID
            switch weight {
            case .ability: return motion ? 0.5 : 0.4
            case .spell, .big: return yours ? (motion ? 0.35 : 0.3) : (motion ? 1.6 : 1.2)
            case .commander: return yours ? (motion ? 1.0 : 0.6) : (motion ? 1.6 : 1.2)
            }
        case .enteredBattlefield: return motion ? 0.6 : 0.5
        case .leftBattlefield: return motion ? 0.8 : 0.7
        case .damageMarked: return 0.6
        case .countersChanged: return motion ? 0.8 : 0.6
        case .statsChanged: return motion ? 0.8 : 0.6
        case .phased: return motion ? 0.9 : 0.6
        case .transformed: return motion ? 0.8 : 0.6
        case .controlChanged: return motion ? 1.2 : 0.7
        case .attackDeclared: return 0.25
        case .blockDeclared: return 0.3
        case .combatStrike: return motion ? 0.45 : 0.4
        case .firstStrikeBeat: return motion ? 1.0 : 0.8
        case .lifeChanged: return motion ? 1.0 : 0.8
        case .abilityLine: return 0.4
        case .cardsDrawn: return motion ? 0.5 : 0.4
        case .tappedDown: return 0.4
        case let .moment(moment): return moment.duration
        }
    }
}

struct ActiveBoardFX: Equatable, Identifiable {
    let scheduled: ScheduledBoardFX
    let start: Date

    var id: Int { scheduled.id }
    var endDate: Date { start.addingTimeInterval(scheduled.end) }
    /// When its last sparks are gone.
    var drawnUntil: Date { endDate.addingTimeInterval(scheduled.aftermath) }
}

/// Owns the previous FX state and the effects currently playing. The board view
/// stores one of these and feeds it every accepted snapshot transition.
struct BoardFXDirector: Equatable {
    private(set) var previous: BoardFXState?
    /// The last snapshot's revision; only a rewound game's goes down.
    private var revision: Int?
    private(set) var active: [ActiveBoardFX] = []
    /// Card faces for flights, keyed by event subject. Departed cards come from the
    /// previous snapshot, so a flight can show a card that is no longer on the board.
    private(set) var subjects: [String: ZoneCard] = [:]
    /// For a card in a pile, the pile's cards: only its top one has a place on the board (Arena board).
    private(set) var piles: [String: [String]] = [:]
    /// Every commander name seen in a command zone this game.
    private(set) var commanderNames = Set<String>()
    private(set) var level = BoardFXLevel.full
    private var previousBattlefield: [String: ZoneCard] = [:]
    /// Every other face everybody here may see, and the stack's, for cards that go from pile to pile (Arena board).
    private var previousFaces: [String: ZoneCard] = [:]
    /// The scenes this game has had (the new looks).
    private var shows = BoardFXShowMemory()
    private var nextID = 0
    /// The last turn that was one more for the player who had just had theirs (the new looks).
    private(set) var extraTurn: Int?

    /// Returns only the newly scheduled effects, for haptics and accessibility.
    @discardableResult
    /// `holdUntil`: the centre of the board is taken (the turn banner) until then, so showcases wait. `staged`: this table has
    /// full-screen scenes (BoardFXShow); `height`: how far down it a card lies, so what goes at once goes as one wave.
    mutating func ingest(_ snapshot: GameSnapshot, level: BoardFXLevel, now: Date, holdUntil: Date? = nil,
                         pace: BoardFXPace = .hearth, speed: GameSpeed = .standard, staged: Bool = false, height: (String) -> Double? = { _ in nil }) -> [ScheduledBoardFX] {
        let state = BoardFXState(snapshot: snapshot)
        let battlefield = Dictionary(snapshot.players.flatMap(\.zones.battlefield).map { ($0.instanceId, $0) },
                                     uniquingKeysWith: { first, _ in first })
        let departedFaces = previousBattlefield
        let faces = pace == .arena ? Self.faces(snapshot) : [:], oldFaces = previousFaces
        self.level = level
        defer { previous = state; previousBattlefield = battlefield; previousFaces = faces }
        // Lenient: the overlay may start a batch late (first-frame clock) and prunes
        // precisely itself; this only drops effects that are surely finished.
        prune(now: now.addingTimeInterval(-BoardFXDirector.renderGrace))
        // A play taken back (GameUndo) starts the match's revisions over: the board simply shows how it was.
        let rewound = revision.flatMap { was in snapshot.bridgeRevision.map { $0 < was } } ?? false
        revision = snapshot.bridgeRevision
        guard let previous, previous.gameID == state.gameID, !rewound else {
            active = []
            subjects = [:]
            commanderNames = state.commandNames
            shows = BoardFXShowMemory()
            extraTurn = nil
            return []
        }
        commanderNames.formUnion(state.commandNames)
        var events = BoardEventDiffer.events(from: previous, to: state, commanders: commanderNames)
        // Who did what to whom, and how hard: the Arena board only.
        let context = pace == .arena && level != .off ? BoardFXContext(from: previous, to: state, events: events) : .none
        events = context.adding(to: events)
        // Let a showcase or first-strike beat from an earlier snapshot finish before this batch plays.
        let showcaseEnd = active.compactMap { effect in
            effect.scheduled.holdsLaterBatchesUntil.map { effect.start.addingTimeInterval($0) }
        }.max()
        let hold = max(showcaseEnd.map { $0.timeIntervalSince(now) } ?? 0, holdUntil?.timeIntervalSince(now) ?? 0)
        var scheduled = BoardFXScheduler.schedule(events, level: level, firstID: nextID, hold: hold, pace: pace, viewerID: snapshot.viewerID, speed: speed,
                                                  context: context)
        if pace == .arena, level != .off {
            scheduled += BoardFXScheduler.place(BoardFXMomentReader.moments(from: previous, to: state, events: events), beside: scheduled, level: level,
                                                firstID: nextID + scheduled.count, hold: hold)
        }
        if pace == .arena, staged, level == .full {
            let waiting = Set(state.stack.map(\.id)), by = previous.stack.first { !waiting.contains($0.id) }?.controllerID
            scheduled = BoardFXScheduler.sweep(scheduled, upward: by == snapshot.viewerID, height: height)
        }
        if pace == .arena, staged, level != .off,
           let found = BoardFXShowReader.show(from: previous, to: state, scheduled: scheduled, commanders: commanderNames) {
            let name = previous.stack.first { $0.id == found.show.source }?.name ?? state.stack.first { $0.id == found.show.source }?.name
                ?? (state.cards[found.show.source] ?? previous.cards[found.show.source])?.name ?? found.show.source
            if found.show.kind == .extraTurn { extraTurn = state.table.turn }
            if let admitted = BoardFXShowReader.admit(found, name: name, now: now, speed: speed, memory: &shows) {
                scheduled = BoardFXScheduler.add(admitted.show, at: admitted.at, to: scheduled, level: level, id: nextID + scheduled.count)
            }
        }
        nextID += scheduled.count
        active += scheduled.map { ActiveBoardFX(scheduled: $0, start: now) }
        for fx in scheduled {
            switch fx.event {
            case let .enteredBattlefield(id, _, _, _, _): subjects[id] = battlefield[id]
            case let .leftBattlefield(id, _, _, _): subjects[id] = departedFaces[id]
            // The flip shows the old face turning over to the new one.
            case let .transformed(id, _): subjects[id] = departedFaces[id]
            case let .combatStrike(id, _, _, _): subjects[id] = departedFaces[id] ?? battlefield[id]
            case let .controlChanged(id, _, _): subjects[id] = battlefield[id]
            case let .spellCast(id, _, _, _, _):
                subjects[id] = snapshot.stackTopFirst.first { $0.id == id }?.displaySourceCard
                if let source = fx.answers { subjects[source] = battlefield[source] }
            // The Arena board's light follows each card's own edge.
            case let .attackDeclared(id, _), let .blockDeclared(id, _), let .countersChanged(id, _, _), let .statsChanged(id, _, _):
                if pace == .arena { subjects[id] = battlefield[id] }
            case let .abilityLine(source?, _, _, _): subjects[source] = battlefield[source] ?? departedFaces[source]
            case let .moment(moment):
                for id in moment.subjects { if let face = battlefield[id] ?? faces[id] ?? oldFaces[id] { subjects[id] = face } }
            default: break
            }
        }
        if pace == .arena { notePiles(scheduled, old: previous, new: state) }
        return scheduled
    }

    private static func faces(_ snapshot: GameSnapshot) -> [String: ZoneCard] {
        var faces: [String: ZoneCard] = [:]
        for player in snapshot.players {
            let hand = snapshot.isViewer(player.playerId) ? player.zones.hand : []
            for card in player.zones.graveyard + player.zones.exile + player.zones.command + hand { faces[card.instanceId] = card }
        }
        for object in snapshot.stackTopFirst { faces[object.id] = object.displaySourceCard }
        return faces
    }

    private mutating func notePiles(_ scheduled: [ScheduledBoardFX], old: BoardFXState, new: BoardFXState) {
        if active.count == scheduled.count { piles = [:] }
        for fx in scheduled {
            let id = fx.event.subjectID
            guard piles[id] == nil, let card = new.cards[id] ?? old.cards[id], card.isToken || card.isLand else { continue }
            let mates = (Array(new.cards.values) + Array(old.cards.values)).filter {
                $0.id != id && $0.zone == .battlefield && $0.name == card.name && $0.playerID == card.playerID
            }
            if !mates.isEmpty { piles[id] = Set(mates.map(\.id)).sorted() }
        }
    }

    static let renderGrace: TimeInterval = 2

    /// Until when a showcase holds the centre of the board, or a spell, departure or hit is still playing, so the turn
    /// banner waits its turn and never covers what just happened to the board.
    var centreBusyUntil: Date? {
        active.filter { $0.scheduled.isSequential || $0.scheduled.holdsSmartPass }.map(\.endDate).max()
    }

    /// Until when the end of the game is still being shown.
    var finaleUntil: Date? {
        if let show, show.show.kind == .finale, show.effect.scheduled.usesMotion { return show.effect.start.addingTimeInterval(show.effect.scheduled.end) }
        return active.first { if case .moment(.knockedOut(_, last: true)) = $0.scheduled.event { return true }; return false }
            .map { $0.start.addingTimeInterval($0.scheduled.delay + BoardFXMoment.finale) }
    }

    /// The full-screen scene that plays or is about to.
    var show: (effect: ActiveBoardFX, show: BoardFXShow)? {
        for effect in active.reversed() { if case let .moment(.show(show)) = effect.scheduled.event { return (effect, show) } }
        return nil
    }

    /// A tap ends the scene. `t`: how long the batch it belongs to has been drawn. What the tap was for happens as always.
    mutating func cutShow(at t: TimeInterval) {
        guard let (effect, show) = show, let index = active.firstIndex(where: { $0.id == effect.id }) else { return }
        let fx = effect.scheduled, cut = show.cut(at: t - fx.delay)
        guard cut != show else { return }
        active[index] = ActiveBoardFX(scheduled: ScheduledBoardFX(id: fx.id, event: .moment(.show(cut)), delay: fx.delay, duration: cut.length, usesMotion: fx.usesMotion, pace: fx.pace), start: effect.start)
    }

    /// Until when smart auto-pass waits, so the board finishes what it is showing first.
    var smartPassHoldUntil: Date? {
        active.filter { $0.scheduled.holdsSmartPass }.map(\.endDate).max()
    }

    mutating func prune(now: Date) {
        active.removeAll { $0.drawnUntil <= now }
        let live = Set(active.flatMap(\.scheduled.event.subjectIDs))
        subjects = subjects.filter { live.contains($0.key) }
    }

    /// Per-card motion for the real board tiles: hide cards while a flight stands in
    /// for them, lunge new attackers, and hold attackers and blockers forward.
    func cardMotion(viewerID: String) -> BoardFXCardMotion {
        var motion = BoardFXCardMotion()
        guard level != .off else { return motion }
        for effect in active where effect.scheduled.usesMotion {
            let fx = effect.scheduled
            switch fx.event {
            case let .enteredBattlefield(id, _, _, _, _) where subjects[id] != nil:
                motion.hidden[id, default: []].append(BoardFXCardMotion.Hidden(batch: effect.start, from: 0, until: fx.landing))
            case let .combatStrike(id, _, _, _) where subjects[id] != nil:
                // A double striker flies twice; each strike hides its tile only while it flies.
                // On the Arena board its way home may outlast the strike; nothing waits for it.
                let back = fx.strike.map { fx.delay + BoardFXStrikePath.length(of: $0, duration: fx.duration) } ?? fx.end
                motion.hidden[id, default: []].append(BoardFXCardMotion.Hidden(batch: effect.start, from: fx.delay, until: back))
            case let .attackDeclared(id, _):
                let owner = previous?.cards[id]?.playerID
                motion.lunges[id] = BoardFXCardMotion.Lunge(token: effect.id, direction: owner == viewerID ? -1 : 1)
            case let .transformed(id, _):
                motion.flips[id] = effect.id
            case let .controlChanged(id, _, _) where subjects[id] != nil:
                // The dragged card stands in for the tile until it lands on the taker's side.
                motion.hidden[id, default: []].append(BoardFXCardMotion.Hidden(batch: effect.start, from: 0, until: fx.landing))
            case let .moment(.countered(id, _, _)):
                // Its pile has it once it has come apart.
                if let card = subjects[id] { motion.landings[card.instanceId] = BoardFXCardMotion.Hidden(batch: effect.start, from: 0, until: fx.delay + fx.duration) }
            case let .moment(.attached(id, _, _, true)) where subjects[id] != nil:
                motion.hidden[id, default: []].append(BoardFXCardMotion.Hidden(batch: effect.start, from: 0, until: fx.delay + BoardFXMoment.clasp))
            default: break
            }
            if fx.pace == .arena { motion.add(effect, viewerID: viewerID, board: previous) }
        }
        motion.countLives(active, board: previous)
        motion.calls = active.flatMap { $0.scheduled.event.calls(on: previous) }
        for card in previous?.cards.values.sorted(by: { $0.id < $1.id }) ?? [] where card.zone == .battlefield {
            let direction: Double = card.playerID == viewerID ? -1 : 1
            if card.attacking {
                motion.stances[card.id] = .init(kind: .attacking, direction: direction, moves: level == .full)
            } else if !card.blocking.isEmpty {
                motion.stances[card.id] = .init(kind: .blocking, direction: direction, moves: level == .full)
            }
        }
        return motion
    }

    var latestEnd: Date? { active.map(\.endDate).max() }
}

/// What the board is still showing, for smart auto-pass to wait on (OnDeviceSession). The board view
/// records each snapshot it takes in; the session only reads. Presentation only: XMage never waits on it
/// except through the pass the session holds back.
@MainActor
final class BoardPresentationHold {
    static let shared = BoardPresentationHold()
    /// Smart pass never waits longer than this for one prompt, so the board can't stall the game.
    static let maximumWait: TimeInterval = 5
    /// How long smart pass gives the board to take in a newly published snapshot. A busy frame (a spell showcase drawing)
    /// can take longer than a tenth of a second, and passing before the board has seen the snapshot skips its hold.
    static let ingestWait: TimeInterval = 1

    /// How long smart pass waits while you read a card (Caleb, 2026-10-21: an opponent's spell went by before he could
    /// read it). Long, but still a bound, so a forgotten inspector can't hold the game forever.
    static let readingWait: TimeInterval = 60

    private(set) var ingested: BoardFXRevisionKey?
    private(set) var until: Date?
    /// The player is reading a card (the inspector is open): smart pass waits until it closes.
    var reading = false

    func record(_ key: BoardFXRevisionKey?, until: Date?) {
        ingested = key
        self.until = until
    }
}

/// How long the table stands still for you to read it before a smart pass moves the game on (Caleb, 2027-01-01: "enough time to know
/// what's going on"). It follows the words of what is on top of the stack, so it holds with every look and with effects off. What you have
/// read this turn is not read to you again: a stack of the same triggers still runs at full speed.
struct BoardReading {
    private(set) var until: Date?
    private var game: String?
    private var turn: Int?
    /// Stack objects that have had their time, and the words read this turn.
    private var read: Set<String> = []
    private var words: Set<String> = []
    private var attackers: Set<String> = []
    private var blockers: Set<String> = []

    static func spell(words: Int) -> TimeInterval { min(2.8, max(1.6, 0.9 + 0.07 * Double(words))) }
    static func ability(words: Int, yours: Bool) -> TimeInterval {
        yours ? min(1.1, max(0.6, 0.35 + 0.03 * Double(words))) : min(2.2, max(1.1, 0.6 + 0.055 * Double(words)))
    }
    /// An opponent's spell is shown large first; where it points shows only once it lies on the stack.
    static let aim: TimeInterval = 0.5
    /// The same ability again in one turn.
    static let again: TimeInterval = 0.35
    static func attack(_ count: Int, atYou: Bool) -> TimeInterval { atYou ? min(1.6, 0.9 + 0.1 * Double(count)) : 0.7 }
    static let blocks: TimeInterval = 0.9

    mutating func note(_ snapshot: GameSnapshot, now: Date, speed: GameSpeed) -> Date? {
        let top = snapshot.stackTopFirst.first, groups = snapshot.xmage?.combat ?? []
        let attacking = Set(groups.flatMap(\.attackers).map(\.instanceId)), blocking = Set(groups.flatMap(\.blockers).map(\.instanceId))
        defer { attackers = attacking; blockers = blocking }
        guard game == snapshot.id else {
            // A game joined or opened in the middle: nothing in it is news.
            self = BoardReading()
            game = snapshot.id; turn = snapshot.turn
            read = Set(snapshot.stackTopFirst.map(\.id))
            return nil
        }
        if turn != snapshot.turn { turn = snapshot.turn; words = [] }
        var time: TimeInterval = 0
        if let top, read.insert(top.id).inserted {
            let yours = snapshot.isViewer(top.controllerId), text = top.rulesText ?? top.displaySourceCard?.card.oracleText ?? ""
            let count = text.split(whereSeparator: \.isWhitespace).count
            if top.objectType.map({ $0.uppercased() == "SPELL" }) ?? true {
                // Your own you have read.
                if !yours { time = (Self.spell(words: count) + (top.targetIds?.isEmpty == false ? Self.aim : 0)) * speed.scale }
            } else {
                let new = words.insert("\(top.controllerId ?? "")|\(top.displaySourceName)|\(text)").inserted
                time = (new ? Self.ability(words: count, yours: yours) : yours ? 0 : Self.again) * speed.scale
            }
        }
        if !snapshot.isViewer(snapshot.activePlayerId), attackers.isEmpty, !attacking.isEmpty {
            let you = groups.filter { snapshot.isViewer($0.defenderId) }.reduce(0) { $0 + $1.attackers.count }
            time = max(time, Self.attack(you > 0 ? you : attacking.count, atYou: you > 0) * speed.scale)
        }
        if !blocking.subtracting(blockers).isEmpty { time = max(time, Self.blocks * speed.scale) }
        if time > 0 { until = max(until ?? now, now.addingTimeInterval(time)) }
        return until.flatMap { $0 > now ? $0 : nil }
    }
}

struct BoardFXCardMotion: Equatable {
    struct Lunge: Equatable {
        let token: Int
        /// -1 moves up the screen (the viewer's creatures), +1 moves down.
        let direction: Double
    }

    /// A window, timed from the batch's first drawn frame (see BoardFXClock), in
    /// which a flight draws the card instead of its tile. `from` 0 hides at once.
    struct Hidden: Equatable, Hashable {
        let batch: Date
        let from: TimeInterval
        let until: TimeInterval
    }

    /// Combat posture held for as long as the snapshot says so.
    struct Stance: Equatable {
        enum Kind: Equatable {
            case attacking, blocking
            /// Picked as an attacker, not sent yet (Arena board).
            case chosen
        }
        let kind: Kind
        let direction: Double
        /// Reduced level keeps the glow but not the offset.
        let moves: Bool
    }

    /// Windows per card, in the order their effects were scheduled.
    var hidden: [String: [Hidden]] = [:]
    var lunges: [String: Lunge] = [:]
    var stances: [String: Stance] = [:]
    /// Cards turning over to a new face, keyed to the effect that turns them (one flip per token).
    var flips: [String: Int] = [:]
    /// Movements of tiles and of portraits (by player) while effects play, on the Arena board.
    var moves: [String: [BoardFXTileMove]] = [:]
    var seats: [String: [BoardFXTileMove]] = [:]
    /// The life each portrait shows while the hits of this update land.
    var lives: [String: [BoardFXLifeCount]] = [:]
    /// Cards on their way to a pile, by card: the pile shows them when they land.
    var landings: [String: Hidden] = [:]
    /// The cards on the table something is happening to, in order: a row brings the first of them into view.
    var calls: [String] = []

    /// What one effect does to the tiles and portraits it touches.
    mutating func add(_ effect: ActiveBoardFX, viewerID: String, board: BoardFXState?) {
        let fx = effect.scheduled
        func move(_ kind: BoardFXTileMove.Kind, at time: TimeInterval) -> BoardFXTileMove { BoardFXTileMove(batch: effect.start, from: time, kind: kind) }
        /// Toward the opponent: up for yours.
        func forward(_ id: String) -> Double { board?.cards[id]?.playerID == viewerID ? -1 : 1 }
        func seat(_ player: String, _ force: BoardFXForce, at time: TimeInterval) {
            seats[player, default: []].append(move(.knock(force: force, direction: player == viewerID ? 1 : -1), at: time))
        }
        switch fx.event {
        case let .attackDeclared(id, _): moves[id, default: []].append(move(.lift(direction: forward(id)), at: fx.delay))
        case let .blockDeclared(id, _): moves[id, default: []].append(move(.brace(direction: forward(id)), at: fx.delay))
        case let .combatStrike(_, target, _, _):
            let strike = fx.strike ?? BoardFXStrike(damage: 1)
            switch target {
            // A card is pushed away from who hits it; it may already be gone from the board (it stands until it burns).
            case let .card(id): moves[id, default: []].append(move(.knock(force: strike.force, direction: fx.pushes(viewerID: viewerID, board: board)), at: fx.handoff))
            case let .player(id): seat(id, strike.force, at: fx.handoff)
            case .library: break
            }
            if let player = strike.carriesInto { seat(player, strike.force, at: fx.delay + BoardFXStrikeBeat.carry(fx.duration)) }
        case let .spellCast(_, _, _, _, weight) where weight == .ability:
            if let source = fx.answers { moves[source, default: []].append(move(.answer, at: fx.delay)) }
        case let .abilityLine(source, target, _, boon):
            if let source, moves[source]?.contains(where: { $0.kind == .answer && $0.batch == effect.start }) != true {
                moves[source, default: []].append(move(.answer, at: fx.delay))
            }
            if case let .player(id) = target, boon { seats[id, default: []].append(move(.swell, at: fx.handoff)) }
        case let .damageMarked(id, amount):
            // A strike already knocked it.
            guard moves[id]?.contains(where: { if case .knock = $0.kind { return $0.batch == effect.start }; return false }) != true else { return }
            moves[id, default: []].append(move(.knock(force: BoardFXForce(damage: amount), direction: -forward(id)), at: fx.delay))
        case let .countersChanged(id, kind, delta):
            let good = kind == .minusOne ? delta < 0 : delta > 0
            moves[id, default: []].append(move(good ? .swell : .shrink, at: fx.delay))
        case let .statsChanged(id, power, toughness): moves[id, default: []].append(move(power + toughness >= 0 ? .swell : .shrink, at: fx.delay))
        case let .tappedDown(id): moves[id, default: []].append(move(.shudder, at: fx.delay))
        case let .lifeChanged(id, delta) where delta < 0:
            if seats[id]?.contains(where: { $0.batch == effect.start }) != true { seat(id, BoardFXForce(damage: -delta), at: fx.delay) }
        case let .leftBattlefield(id, _, destination?, _):
            landings[id] = Hidden(batch: effect.start, from: 0, until: fx.delay + fx.duration * (destination == .hand ? 1 : 0.7))
        case let .moment(moment):
            switch moment {
            case let .turn(player): seats[player, default: []].append(move(.swell, at: fx.delay + 0.18))
            case let .attached(_, host, _, flies): moves[host, default: []].append(move(.answer, at: fx.delay + (flies ? BoardFXMoment.clasp : 0)))
            case let .moved(player, cards, _, to, _):
                for (index, id) in cards.enumerated() { landings[id] = Hidden(batch: effect.start, from: 0, until: fx.delay + BoardFXMoment.landing(index)) }
                if to == .command { seats[player, default: []].append(move(.swell, at: fx.delay + BoardFXMoment.flight)) }
            case let .poisoned(player, _, _): seats[player, default: []].append(move(.shudder, at: fx.delay))
            case let .knockedOut(player, _): seat(player, .crushing, at: fx.delay)
            case .untapped, .mana, .countered, .shuffled, .commanderDamage, .show: break
            }
        default: break
        }
    }

    /// The life each portrait counts through: from before this update's first hit to the total it has now, oldest first.
    mutating func countLives(_ active: [ActiveBoardFX], board: BoardFXState?) {
        for effect in active.reversed() where effect.scheduled.pace == .arena {
            guard case let .lifeChanged(player, delta) = effect.scheduled.event,
                  let after = lives[player]?.first?.before ?? board?.lives[player] else { continue }
            let hits = active.filter { $0.start == effect.start }.flatMap { hit -> [(at: TimeInterval, damage: Int)] in
                guard case let .combatStrike(_, target, _, _) = hit.scheduled.event, let strike = hit.scheduled.strike else { return [] }
                if target == .player(player) { return [(hit.scheduled.handoff, strike.total)] }
                return strike.carriesInto == player ? [(hit.scheduled.delay + BoardFXStrikeBeat.carry(hit.scheduled.duration), strike.damage)] : []
            }
            lives[player, default: []].insert(BoardFXLifeCount(batch: effect.start, before: after - delta, after: after, strikes: hits,
                                                               settles: effect.scheduled.delay), at: 0)
        }
    }
}

extension ScheduledBoardFX {
    /// Which way a strike's attacker goes: -1 up the screen (yours), 1 down.
    func pushes(viewerID: String, board: BoardFXState?) -> Double {
        guard case let .combatStrike(id, target, _, _) = event else { return 1 }
        if let owner = board?.cards[id]?.playerID { return owner == viewerID ? -1 : 1 }
        // Its attacker died in the same update: read it from who it hit.
        switch target {
        case let .card(id): return board?.cards[id]?.playerID == viewerID ? 1 : -1
        case let .player(id), let .library(id): return id == viewerID ? 1 : -1
        }
    }
}

extension BoardFXEvent {
    /// The cards on the table it happens to, what was reached before what reached it.
    func calls(on board: BoardFXState?) -> [String] {
        switch self {
        // What a spell is aimed at comes into view while it is cast, not when it is gone.
        case let .spellCast(id, _, _, _, _): return board?.stack.first { $0.id == id }?.targets ?? []
        case let .abilityLine(source, .card(id), _, _): return [id] + [source].compactMap { $0 }
        case let .abilityLine(source, _, _, _): return [source].compactMap { $0 }
        case let .combatStrike(id, .card(target), _, _): return [target, id]
        case let .moment(.attached(id, host, _, _)): return [host, id]
        case let .attackDeclared(id, _), let .blockDeclared(id, _), let .combatStrike(id, _, _, _), let .damageMarked(id, _), let .countersChanged(id, _, _),
             let .statsChanged(id, _, _), let .phased(id, _), let .transformed(id, _), let .controlChanged(id, _, _), let .enteredBattlefield(id, _, _, _, _),
             let .tappedDown(id): return [id]
        case .firstStrikeBeat, .leftBattlefield, .lifeChanged, .cardsDrawn, .moment: return []
        }
    }
}
