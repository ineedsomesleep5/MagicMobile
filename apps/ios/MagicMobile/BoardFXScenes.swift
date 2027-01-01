#if DEBUG
import Foundation

/// Short scripted plays for looking at the board's effects: `MAGICMOBILE_DESIGN_PREVIEW=board-fx` with
/// `MAGICMOBILE_BOARD_FX_SCENE=<name>` plays one from start to end (without it, the fixture is the sixteen-step
/// walkthrough, `GameBoardPreviewFixtures.boardFXStep`). Every beat is a board of its own, so the cut to the next one plays
/// no effects. `scripts/ci/board_motion_record.sh` films them on GitHub. No engine, no legality: only what a snapshot shows.
struct BoardFXScene {
    struct Step {
        /// How long the step stays before the next one, in seconds of true speed.
        let hold: Double
        let snapshot: GameSnapshot
    }

    struct Card {
        var id: String
        var name: String
        var type: String
        var cost = ""
        var power: Int? = nil
        var toughness: Int? = nil
        var rules = ""
        var icons: [String] = []
        var token = false
        var tapped = false
        var sick = false
        var attacking = false
        var blocking: [String] = []
        var damage = 0
        var counters: [String: Int] = [:]
        var attachedTo: String? = nil

        var json: [String: Any] {
            var identity: [String: Any] = ["name": name, "typeLine": type, "oracleText": rules]
            if !cost.isEmpty { identity["manaCost"] = cost }
            if token { identity["isToken"] = true; identity["tokenColors"] = ["R"] }
            var card: [String: Any] = ["instanceId": id, "card": identity, "tapped": tapped, "summoningSickness": sick]
            if let power, let toughness { card.merge(["power": power, "toughness": toughness, "isCreaturePermanent": true]) { _, new in new } }
            if !icons.isEmpty { card["cardIcons"] = icons.map { ["iconType": $0, "category": "ABILITY"] } }
            if attacking { card["isAttacking"] = true }
            if !blocking.isEmpty { card["blocking"] = blocking }
            if damage > 0 { card["damage"] = damage }
            if !counters.isEmpty { card["counters"] = counters }
            if let attachedTo { card["attachedToInstanceId"] = attachedTo }
            return card
        }
    }

    struct StackObject {
        var id: String
        var name: String
        var source: Card
        var controller = 0
        /// An ability of a permanent on the table; otherwise a spell from hand.
        var ability = false
        var trigger = false
        var targets: [String] = []
        var rules = ""
    }

    /// A board being scripted. Seat 0 is you, 1 the opponent.
    struct Board {
        static let seats = ["human", "ai-1"]
        var life = [40, 40]
        var poison = [0, 0]
        /// The first turn has no turn banner, which would lie over every beat.
        var turn = 1
        /// Attackers picked but not sent, which no snapshot says: `NativeGameView.boardCardMotion` reads them from `endReason`.
        var chosen: [String] = []
        var active = 0
        var step = "precombat-main"
        var zones: [[String: [Card]]] = [[:], [:]]
        var library = [71, 74]
        var handCount = 4
        var stack: [StackObject] = []
        /// Attackers whose group was blocked, for good.
        var blocked: Set<String> = []
        /// Floating mana by colour, for each seat.
        var mana: [[String: Int]] = [[:], [:]]
        /// What each seat's commander has dealt the other player.
        var commanderDamage = [0, 0]
        /// Seats that are out; with one winner left the game is over.
        var out: Set<Int> = []
        var winner: Int?
        /// XMage asks whether you keep your opening hand.
        var asksToKeep = false

        mutating func put(_ card: Card, _ seat: Int, _ zone: String = "battlefield") { zones[seat][zone, default: []].append(card) }

        mutating func edit(_ id: String, _ change: (inout Card) -> Void) {
            for seat in 0...1 { for (zone, cards) in zones[seat] { if let index = cards.firstIndex(where: { $0.id == id }) { change(&zones[seat][zone]![index]) } } }
        }

        @discardableResult
        mutating func take(_ id: String) -> Card? {
            for seat in 0...1 { for (zone, cards) in zones[seat] { if let index = cards.firstIndex(where: { $0.id == id }) { return zones[seat][zone]!.remove(at: index) } } }
            return nil
        }

        mutating func move(_ id: String, to seat: Int, _ zone: String) {
            guard var card = take(id) else { return }
            if zone != "battlefield" { card.attacking = false; card.blocking = []; card.damage = 0; card.counters = [:]; card.tapped = false }
            put(card, seat, zone)
        }

        mutating func attack(_ ids: [String]) {
            step = "declare-attackers"
            chosen = []
            for id in ids { edit(id) { $0.attacking = true; $0.tapped = !$0.icons.contains("ABILITY_VIGILANCE") } }
        }

        mutating func block(_ blocker: String, _ attacker: String) {
            step = "declare-blockers"
            edit(blocker) { $0.blocking = [attacker] }
            blocked.insert(attacker)
        }

        mutating func endCombat() {
            step = "postcombat-main"
            for seat in 0...1 { for index in (zones[seat]["battlefield"] ?? []).indices { zones[seat]["battlefield"]![index].attacking = false; zones[seat]["battlefield"]![index].blocking = [] } }
            blocked = []
        }

        func snapshot(game: String, revision: Int) -> GameSnapshot {
            var root = GameBoardPreviewFixtures.sceneRoot()
            root["id"] = game; root["bridgeRevision"] = revision; root["xmageCycle"] = revision; root["turn"] = turn
            root["legalActions"] = []; root["promptText"] = nil
            root["phase"] = ["precombat-main", "postcombat-main"].contains(step) ? step : "combat"
            root["step"] = step
            root["activePlayerId"] = Self.seats[active]
            root["priorityPlayerId"] = Self.seats[0]
            root["waitingOnPlayerId"] = nil
            root["log"] = []
            root["endReason"] = chosen.isEmpty ? nil : "chosen:" + chosen.joined(separator: ",")
            func hidden(_ prefix: String, _ count: Int) -> [[String: Any]] {
                (0..<max(0, count)).map { ["instanceId": "\(prefix)-\($0)", "card": ["name": "Hidden card", "typeLine": "Hidden"]] }
            }
            var players = root["players"] as! [[String: Any]]
            for seat in 0...1 {
                var out: [String: Any] = [:]
                for zone in ["graveyard", "exile", "command", "stack", "battlefield"] { out[zone] = (zones[seat][zone] ?? []).map(\.json) }
                out["library"] = hidden("\(Self.seats[seat])-library", library[seat])
                out["hand"] = seat == 0 ? (zones[0]["hand"] ?? []).map(\.json) : hidden("ai-hand", handCount)
                players[seat]["zones"] = out
                players[seat]["life"] = life[seat]
                players[seat]["poison"] = poison[seat]
                players[seat]["displayName"] = seat == 0 ? "You" : "Mirelle"
                players[seat]["isHuman"] = seat == 0
                players[seat]["commanderTax"] = 0
                players[seat]["manaPool"] = ["W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0].merging(mana[seat]) { _, new in new }
                players[seat]["hasLeft"] = self.out.contains(seat)
                players[seat]["commanders"] = [["id": "\(Self.seats[seat])-commander", "name": seat == 0 ? "Atraxa, Praetors' Voice" : "Edgar Markov",
                                                "ownerPlayerId": Self.seats[seat],
                                                "damageToPlayers": [Self.seats[1 - seat]: commanderDamage[seat]]]]
            }
            root["players"] = players
            if asksToKeep {
                func answer(_ yes: Bool) -> [String: Any] { ["type": "answer_yes_no", "promptId": "scene-mulligan", "messageId": revision, "confirmed": yes] }
                root["promptEnvelopeV2"] = ["id": "scene-mulligan", "method": "GAME_ASK", "messageId": revision, "playerId": Self.seats[0], "responseKind": "confirmation",
                                            "message": "Mulligan to 6 cards?", "required": true, "minChoices": 1, "maxChoices": 1, "responseCommand": answer(true),
                                            "confirmation": ["yesLabel": "Mulligan", "noLabel": "Keep", "yesCommand": answer(true), "noCommand": answer(false)]] as [String: Any]
            }
            if let winner { root["gameStatus"] = "completed"; root["winnerPlayerIds"] = [Self.seats[winner]] }
            var combat: [[String: Any]] = []
            for seat in 0...1 {
                for attacker in zones[seat]["battlefield"] ?? [] where attacker.attacking {
                    let blockers = (zones[1 - seat]["battlefield"] ?? []).filter { $0.blocking.contains(attacker.id) }
                    combat.append(["defenderId": Self.seats[1 - seat], "defenderName": seat == 0 ? "Mirelle" : "You", "defenderKind": "player",
                                   "blocked": blocked.contains(attacker.id), "attackers": [attacker.json], "blockers": blockers.map(\.json)])
                }
            }
            let objects = stack.map { object -> [String: Any] in
                ["id": object.id, "objectId": object.id, "objectType": object.trigger ? "TRIGGERED_ABILITY" : object.ability ? "ACTIVATED_ABILITY" : "SPELL",
                 "name": object.ability || object.trigger ? "Ability" : object.name, "rulesText": object.rules, "sourceInstanceId": object.source.id,
                 "sourceName": object.source.name, "sourceCard": object.source.json, "controllerId": Self.seats[object.controller],
                 "sourceZone": object.ability || object.trigger ? "battlefield" : "hand", "targetIds": object.targets, "paid": true]
            }
            root["xmage"] = [
                "schemaVersion": 1, "gameId": game, "bridgeRevision": revision, "xmageCycle": revision, "callbackCoverage": [], "stack": objects,
                "combat": combat, "players": [], "exileZones": [], "revealed": [], "lookedAt": [], "companion": [], "playableObjects": [],
                "panels": ["stack": true, "command": true, "graveyard": true, "exile": true, "revealed": false, "lookedAt": false, "search": false],
            ] as [String: Any]
            let data = try! JSONSerialization.data(withJSONObject: root)
            return try! JSONDecoder.magicMobile.decode(GameSnapshot.self, from: data)
        }
    }

    let steps: [Step]

    /// The scene named by the environment.
    static let current: BoardFXScene? = ProcessInfo.processInfo.environment["MAGICMOBILE_BOARD_FX_SCENE"].flatMap { named($0) }

    static func named(_ name: String) -> BoardFXScene? {
        switch name {
        case "attacks": attacks
        case "abilities": abilities
        case "moments": moments
        case "turns": turns
        case "full": full
        case "opening": opening
        case "colours": colours
        case "staging": staging
        case "masses": masses
        default: nil
        }
    }

    /// One beat: a board and what happens to it, each change with how long it stays.
    typealias Beat = (board: Board, rest: Double, changes: [(hold: Double, change: (inout Board) -> Void)])

    private init(_ name: String, _ beats: [Beat]) {
        var steps: [Step] = [], revision = 1
        for (index, beat) in beats.enumerated() {
            let game = "design-preview-scene-\(name)-\(index)"
            var board = beat.board
            steps.append(Step(hold: beat.rest, snapshot: board.snapshot(game: game, revision: revision))); revision += 1
            for (hold, change) in beat.changes {
                change(&board)
                steps.append(Step(hold: hold, snapshot: board.snapshot(game: game, revision: revision))); revision += 1
            }
        }
        self.steps = steps
    }

    // MARK: The cards the scenes play with

    private static func land(_ name: String, _ id: String, tapped: Bool = false) -> Card { Card(id: id, name: name, type: "Basic Land — \(name)", tapped: tapped) }
    private static let elves = Card(id: "elves", name: "Llanowar Elves", type: "Creature — Elf Druid", cost: "{G}", power: 1, toughness: 1)
    private static let lions = Card(id: "lions", name: "Savannah Lions", type: "Creature — Cat", cost: "{W}", power: 2, toughness: 1)
    private static let bears = Card(id: "bears", name: "Grizzly Bears", type: "Creature — Bear", cost: "{1}{G}", power: 2, toughness: 2)
    private static let baloth = Card(id: "baloth", name: "Leatherback Baloth", type: "Creature — Beast", cost: "{G}{G}{G}", power: 4, toughness: 5)
    private static let giant = Card(id: "giant", name: "Hill Giant", type: "Creature — Giant", cost: "{3}{R}", power: 3, toughness: 3)
    private static let ogre = Card(id: "ogre", name: "Gray Ogre", type: "Creature — Ogre", cost: "{2}{R}", power: 2, toughness: 2)
    private static let dreadmaw = Card(id: "dreadmaw", name: "Colossal Dreadmaw", type: "Creature — Dinosaur", cost: "{4}{G}{G}", power: 6, toughness: 6,
                                       rules: "Trample", icons: ["ABILITY_TRAMPLE"])
    private static let nighthawk = Card(id: "nighthawk", name: "Vampire Nighthawk", type: "Creature — Vampire Shaman", cost: "{1}{B}{B}", power: 2, toughness: 3,
                                        rules: "Flying\nDeathtouch\nLifelink", icons: ["ABILITY_FLYING", "ABILITY_DEATHTOUCH", "ABILITY_LIFELINK"])
    private static let wurm = Card(id: "wurm", name: "Worldspine Wurm", type: "Creature — Wurm", cost: "{8}{G}{G}{G}", power: 15, toughness: 15,
                                   rules: "Trample", icons: ["ABILITY_TRAMPLE"])
    private static let swiftblade = Card(id: "swiftblade", name: "Boros Swiftblade", type: "Creature — Human Soldier", cost: "{R}{W}", power: 1, toughness: 2,
                                         rules: "Double strike", icons: ["ABILITY_DOUBLE_STRIKE"])
    private static let pyromancer = Card(id: "pyromancer", name: "Prodigal Pyromancer", type: "Creature — Human Wizard", cost: "{2}{R}", power: 1, toughness: 1,
                                         rules: "{T}: Prodigal Pyromancer deals 1 damage to any target.")
    private static func goblins(_ count: Int) -> [Card] {
        (0..<count).map { Card(id: "goblin-\($0)", name: "Goblin", type: "Token Creature — Goblin", power: 1, toughness: 1, token: true) }
    }

    private static func table(_ mine: [Card], _ theirs: [Card], life: [Int] = [40, 40], active: Int = 0) -> Board {
        var board = Board()
        board.life = life; board.active = active
        for (index, name) in ["Plains", "Plains", "Forest", "Forest", "Mountain"].enumerated() { board.put(land(name, "my-land-\(index)", tapped: index < 2), 0) }
        for (index, name) in ["Swamp", "Swamp", "Mountain", "Plains"].enumerated() { board.put(land(name, "their-land-\(index)"), 1) }
        for card in mine { board.put(card, 0) }
        for card in theirs { board.put(card, 1) }
        board.put(Card(id: "my-hand-1", name: "Cultivate", type: "Sorcery", cost: "{2}{G}"), 0, "hand")
        board.put(Card(id: "my-hand-2", name: "Swords to Plowshares", type: "Instant", cost: "{W}"), 0, "hand")
        board.put(Card(id: "my-hand-3", name: "Forest", type: "Basic Land — Forest"), 0, "hand")
        return board
    }

    // MARK: Attacks

    static var attacks: BoardFXScene {
        let mob = goblins(14)
        return BoardFXScene("attacks", [
            // A tap, a hit and a heavy hit.
            (table([lions, baloth, dreadmaw], [ogre, elves]), 0.8, [
                (0.3, { $0.chosen = ["lions"] }), (0.3, { $0.chosen = ["lions", "baloth"] }), (0.6, { $0.chosen = ["lions", "baloth", "dreadmaw"] }),
                (1.1, { $0.attack(["lions", "baloth", "dreadmaw"]) }),
                (2.1, { $0.step = "combat-damage"; $0.life[1] -= 12 }),
                (0.5, { $0.endCombat() }),
            ]),
            // Blocked: both are hurt, the blocker dies.
            (table([baloth, lions], [giant, elves]), 0.6, [
                (0.9, { $0.attack(["baloth"]) }),
                (0.9, { $0.block("giant", "baloth") }),
                (2.0, { $0.step = "combat-damage"; $0.edit("baloth") { $0.damage = 3 }; $0.move("giant", to: 1, "graveyard") }),
                (0.4, { $0.endCombat() }),
            ]),
            // Flying with lifelink over the blockers, and trample through one.
            (table([nighthawk, dreadmaw], [bears, elves], life: [31, 34]), 0.6, [
                (1.0, { $0.attack(["nighthawk", "dreadmaw"]) }),
                (0.8, { $0.block("bears", "dreadmaw") }),
                (2.2, { $0.step = "combat-damage"; $0.life = [33, 28]; $0.move("bears", to: 1, "graveyard"); $0.edit("dreadmaw") { $0.damage = 2 } }),
                (0.4, { $0.endCombat() }),
            ]),
            // Double strike: XMage's first-strike step, then the regular one.
            (table([swiftblade, lions], [giant], life: [31, 34]), 0.5, [
                (0.8, { $0.attack(["swiftblade"]) }),
                (1.3, { $0.step = "first-combat-damage"; $0.life[1] -= 1 }),
                (1.4, { $0.step = "combat-damage"; $0.life[1] -= 1 }),
                (0.3, { $0.endCombat() }),
            ]),
            // Fifteen to you.
            (table([lions, elves], [wurm], life: [38, 25], active: 1), 0.6, [
                (1.0, { $0.attack(["wurm"]) }),
                (2.2, { $0.step = "combat-damage"; $0.life[0] -= 15 }),
                (0.4, { $0.endCombat() }),
            ]),
            // Fourteen tokens in one pile.
            (table(mob + [bears], [giant, elves], life: [38, 25]), 0.6, [
                (1.0, { $0.attack(mob.map(\.id)) }),
                (2.4, { $0.step = "combat-damage"; $0.life[1] -= 14 }),
                (0.6, { $0.endCombat() }),
            ]),
        ])
    }

    // MARK: Abilities

    static var abilities: BoardFXScene {
        let chainwhirler = Card(id: "chainwhirler", name: "Goblin Chainwhirler", type: "Creature — Goblin Warrior", cost: "{R}{R}{R}", power: 3, toughness: 3)
        let crusade = Card(id: "crusade", name: "Cathars' Crusade", type: "Enchantment", cost: "{3}{W}{W}")
        let merchant = Card(id: "merchant", name: "Gray Merchant of Asphodel", type: "Creature — Zombie", cost: "{3}{B}{B}", power: 2, toughness: 4)
        let icy = Card(id: "icy", name: "Icy Manipulator", type: "Artifact", cost: "{4}")
        let arena = Card(id: "arena", name: "Phyrexian Arena", type: "Enchantment", cost: "{1}{B}{B}")
        let overrun = Card(id: "overrun", name: "Overrun", type: "Sorcery", cost: "{2}{G}{G}{G}")
        let murder = Card(id: "murder", name: "Murder", type: "Instant", cost: "{1}{B}{B}")
        let control = Card(id: "control", name: "Control Magic", type: "Enchantment — Aura", cost: "{2}{U}{U}")
        let team = ["lions", "baloth", "bears", "elves"]
        return BoardFXScene("abilities", [
            // One damage to one creature, which dies.
            (table([pyromancer, baloth], [elves, giant]), 0.7, [
                (1.1, { $0.edit("pyromancer") { $0.tapped = true }
                    $0.stack = [StackObject(id: "s-ping", name: "Ability", source: pyromancer, ability: true, targets: ["elves"], rules: "Prodigal Pyromancer deals 1 damage to any target.")] }),
                (1.8, { $0.stack = []; $0.move("elves", to: 1, "graveyard") }),
            ]),
            // One damage to each of theirs, and to them.
            (table([chainwhirler, lions], [ogre, giant, baloth]), 0.5, [
                (1.0, { $0.stack = [StackObject(id: "s-whirl", name: "Ability", source: chainwhirler, trigger: true, rules: "It deals 1 damage to each opponent and each creature they control.")] }),
                (1.7, { $0.stack = []; for id in ["ogre", "giant", "baloth"] { $0.edit(id) { $0.damage = 1 } }; $0.life[1] -= 1 }),
            ]),
            // A spell that pumps the team.
            ({ var b = table([lions, baloth, bears, elves], [giant, ogre]); b.put(overrun, 0, "hand"); return b }(), 0.5, [
                (1.1, { $0.move("overrun", to: 0, "stack"); $0.stack = [StackObject(id: "s-overrun", name: "Overrun", source: overrun, rules: "Creatures you control get +3/+3 and gain trample.")] }),
                (1.7, { $0.stack = []; $0.move("overrun", to: 0, "graveyard"); for id in team { $0.edit(id) { $0.power! += 3; $0.toughness! += 3 } } }),
            ]),
            // A trigger that puts a counter on each.
            (table([lions, baloth, bears, elves, crusade], [giant, ogre]), 0.5, [
                (0.9, { $0.stack = [StackObject(id: "s-crusade", name: "Ability", source: crusade, trigger: true, rules: "Put a +1/+1 counter on each creature you control.")] }),
                (1.7, { $0.stack = []; for id in team { $0.edit(id) { $0.counters = ["+1/+1": 1]; $0.power! += 1; $0.toughness! += 1 } } }),
            ]),
            // Life drained from them to you.
            (table([merchant, nighthawk], [giant, ogre], life: [24, 30]), 0.5, [
                (0.9, { $0.stack = [StackObject(id: "s-merchant", name: "Ability", source: merchant, trigger: true, rules: "Each opponent loses X life. You gain life equal to the life lost this way.")] }),
                (1.7, { $0.stack = []; $0.life = [29, 25] }),
            ]),
            // Their spell destroys your best creature.
            (table([baloth, lions], [giant, ogre], active: 1), 0.5, [
                (2.0, { $0.handCount -= 1; $0.stack = [StackObject(id: "s-murder", name: "Murder", source: murder, controller: 1, targets: ["baloth"], rules: "Destroy target creature.")] }),
                (1.7, { $0.stack = []; $0.put(murder, 1, "graveyard"); $0.move("baloth", to: 0, "graveyard") }),
            ]),
            // A card drawn for a life.
            (table([arena, lions], [giant], life: [29, 25]), 0.5, [
                (0.9, { $0.stack = [StackObject(id: "s-arena", name: "Ability", source: arena, trigger: true, rules: "You draw a card and you lose 1 life.")] }),
                (1.6, { $0.stack = []; $0.library[0] -= 1; $0.life[0] -= 1; $0.put(Card(id: "drawn", name: "Overrun", type: "Sorcery", cost: "{2}{G}{G}{G}"), 0, "hand") }),
            ]),
            // A creature tapped down.
            (table([icy, lions], [giant, ogre]), 0.5, [
                (0.9, { $0.edit("icy") { $0.tapped = true }
                    $0.stack = [StackObject(id: "s-icy", name: "Ability", source: icy, ability: true, targets: ["giant"], rules: "Tap target artifact, creature, or land.")] }),
                (1.4, { $0.stack = []; $0.edit("giant") { $0.tapped = true } }),
            ]),
            // A creature stolen.
            ({ var b = table([lions, elves], [giant, ogre]); b.put(control, 0, "hand"); return b }(), 0.5, [
                (1.1, { $0.move("control", to: 0, "stack"); $0.stack = [StackObject(id: "s-control", name: "Control Magic", source: control, targets: ["giant"], rules: "You control enchanted creature.")] }),
                (2.0, { $0.stack = []; $0.take("control"); $0.put({ var c = control; c.attachedTo = "giant"; return c }(), 0); $0.move("giant", to: 0, "battlefield") }),
            ]),
        ])
    }

    // MARK: Moments

    static var moments: BoardFXScene {
        let bolt = Card(id: "bolt", name: "Lightning Bolt", type: "Instant", cost: "{R}")
        let counterspell = Card(id: "counterspell", name: "Counterspell", type: "Instant", cost: "{U}{U}")
        let titan = Card(id: "titan", name: "Sun Titan", type: "Creature — Giant", cost: "{4}{W}{W}", power: 6, toughness: 6)
        let rancor = Card(id: "rancor", name: "Rancor", type: "Enchantment — Aura", cost: "{G}")
        let sword = Card(id: "sword", name: "Loxodon Warhammer", type: "Artifact — Equipment", cost: "{3}")
        let edgar = Card(id: "edgar", name: "Edgar Markov", type: "Legendary Creature — Vampire Knight", cost: "{3}{R}{W}{B}", power: 4, toughness: 4)
        let milled = ["Cultivate", "Forest", "Overrun", "Grizzly Bears", "Swords to Plowshares", "Plains", "Hill Giant"].enumerated().map { Card(id: "mill-\($0.offset)", name: $0.element, type: "Sorcery") }
        return BoardFXScene("moments", [
            // Three lands fill the pool, then one pays for a spell.
            (table([lions], [ogre]), 0.6, [
                (0.9, { for id in ["my-land-2", "my-land-3", "my-land-4"] { $0.edit(id) { $0.tapped = true } }; $0.mana[0] = ["G": 2, "R": 1] }),
            ]),
            // Their counterspell.
            ({ var b = table([lions], [ogre]); b.put(titan, 0, "hand"); return b }(), 0.5, [
                (0.9, { $0.move("titan", to: 0, "stack"); for id in ["my-land-2", "my-land-3", "my-land-4"] { $0.edit(id) { $0.tapped = true } }
                    $0.stack = [StackObject(id: "s-titan", name: "Sun Titan", source: titan)] }),
                (1.5, { $0.handCount -= 1; $0.stack.append(StackObject(id: "s-counter", name: "Counterspell", source: counterspell, controller: 1, targets: ["s-titan"], rules: "Counter target spell.")) }),
                (1.4, { $0.stack = []; $0.move("titan", to: 0, "graveyard"); $0.put(counterspell, 1, "graveyard") }),
            ]),
            // An Aura lands on a creature; an Equipment goes from one to another.
            ({ var b = table([lions, baloth, { var c = sword; c.attachedTo = "lions"; return c }()], [ogre]); b.put(rancor, 0, "hand"); return b }(), 0.5, [
                (1.1, { $0.take("rancor"); $0.put({ var c = rancor; c.attachedTo = "lions"; return c }(), 0) }),
                (1.1, { $0.edit("sword") { $0.attachedTo = "baloth" } }),
            ]),
            // Two cards thrown away, then seven off the library.
            (table([lions], [ogre]), 0.5, [
                (1.0, { $0.move("my-hand-1", to: 0, "graveyard"); $0.move("my-hand-2", to: 0, "graveyard") }),
                (1.1, { board in board.library[0] -= 7; milled.forEach { board.put($0, 0, "graveyard") } }),
                (1.0, { $0.handCount -= 1; $0.put(bolt, 1, "graveyard") }),
                (1.0, { $0.move("my-hand-1", to: 0, "exile") }),
                (1.0, { $0.move("my-hand-2", to: 0, "hand") }),
            ]),
            // A search ends in a shuffle, and seven new cards.
            (table([lions], [ogre]), 0.5, [
                (0.5, { $0.stack = [StackObject(id: "s-wheel", name: "Ability", source: lions, ability: true, rules: "Shuffle your hand into your library, then draw seven cards.")] }),
                (1.8, { board in
                    board.stack = []; board.zones[0]["hand"] = []; board.library[0] -= 4
                    milled.forEach { var c = $0; c.id = "new-" + $0.id; board.put(c, 0, "hand") }
                }),
            ]),
            // Their commander hits, and comes to grief.
            (table([baloth, lions], [edgar], life: [31, 40], active: 1), 0.5, [
                (0.9, { $0.attack(["edgar"]) }),
                (1.7, { $0.step = "combat-damage"; $0.life[0] -= 4; $0.commanderDamage[1] = 4 }),
                (1.5, { $0.endCombat(); $0.move("edgar", to: 1, "command") }),
            ]),
            // Poison.
            (table([lions], [nighthawk]), 0.4, [(1.3, { $0.poison[0] = 3 })]),
            // The last hit.
            (table([dreadmaw, lions], [ogre], life: [22, 6]), 0.5, [
                (0.9, { $0.attack(["dreadmaw"]) }),
                (3.2, { $0.step = "combat-damage"; $0.life[1] = 0; $0.out = [1]; $0.winner = 0 }),
            ]),
        ])
    }

    /// Seven cards, seven others, and they are kept.
    static var opening: BoardFXScene {
        func hand(_ names: [String], _ mark: String) -> [Card] { names.enumerated().map { Card(id: "\(mark)-\($0.offset)", name: $0.element, type: "Sorcery") } }
        var board = Board()
        board.library = [92, 92]; board.handCount = 7
        return BoardFXScene("opening", [
            (board, 0.5, [
                (1.5, { $0.asksToKeep = true; $0.zones[0]["hand"] = hand(["Cultivate", "Forest", "Overrun", "Grizzly Bears", "Swords to Plowshares", "Plains", "Hill Giant"], "first") }),
                (1.5, { $0.zones[0]["hand"] = hand(["Plains", "Forest", "Savannah Lions", "Lightning Bolt", "Sun Titan", "Mountain", "Rancor"], "second") }),
                (0.8, { $0.asksToKeep = false }),
            ]),
        ])
    }

    static var turns: BoardFXScene {
        func spent(_ seat: Int, active: Int) -> Board {
            var b = table([lions, baloth, bears, elves], [giant, ogre, nighthawk], active: active)
            b.turn = 6
            for (zone, cards) in b.zones[seat] where zone == "battlefield" { for card in cards { b.edit(card.id) { $0.tapped = true } } }
            return b
        }
        return BoardFXScene("turns", [
            (spent(0, active: 1), 0.6, [(1.8, { b in b.turn = 7; b.active = 0; b.step = "upkeep"; for c in b.zones[0]["battlefield"] ?? [] { b.edit(c.id) { $0.tapped = false } } }),
                                        (1.0, { $0.step = "draw"; $0.library[0] -= 1; $0.put(Card(id: "drawn", name: "Overrun", type: "Sorcery", cost: "{2}{G}{G}{G}"), 0, "hand") })]),
            (spent(1, active: 0), 0.6, [(1.8, { b in b.turn = 8; b.active = 1; b.step = "upkeep"; for c in b.zones[1]["battlefield"] ?? [] { b.edit(c.id) { $0.tapped = false } } }),
                                        (0.9, { $0.step = "draw"; $0.library[1] -= 1; $0.handCount += 1 })]),
        ])
    }

    private static func copies(_ seat: String, _ count: Int = 12) -> [Card] {
        ["Serra Angel", "Shivan Dragon", "Air Elemental", "Craw Wurm", "Sengir Vampire", "Giant Spider", "Mahamoti Djinn", "Trained Armodon", "Gray Ogre", "Hill Giant", "Runeclaw Bear", "Canyon Minotaur",
         "Grizzly Bears", "Leatherback Baloth", "Savannah Lions", "Vampire Nighthawk", "Colossal Dreadmaw", "Boros Swiftblade", "Prodigal Pyromancer", "Sun Titan",
         "Goblin Chainwhirler", "Gray Merchant of Asphodel", "Llanowar Elves", "Edgar Markov"]
            .prefix(count).enumerated().map { Card(id: "\(seat)-\($0.offset)", name: $0.element, type: "Creature — Beast", cost: "{3}", power: 2 + $0.offset % 4, toughness: 3 + $0.offset % 3) }
    }

    /// Full boards: more creatures than fit beside each other on both sides.
    static var full: BoardFXScene {
        let quake = Card(id: "quake", name: "Pyroclasm", type: "Sorcery", cost: "{1}{R}"), murder = Card(id: "murder", name: "Murder", type: "Instant", cost: "{1}{B}{B}")
        let board = table(copies("m"), copies("t"), life: [38, 40]), crowd = table(copies("m", 24), copies("t", 24), life: [38, 40])
        return BoardFXScene("full", [
            // The last creature of a long row, out of view, grows; then theirs is hit.
            (crowd, 0.7, [
                (1.4, { $0.edit("m-23") { $0.counters = ["+1/+1": 2]; $0.power! += 2; $0.toughness! += 2 } }),
                (1.0, { $0.stack = [StackObject(id: "s-murder", name: "Murder", source: murder, targets: ["t-22"], rules: "Destroy target creature.")] }),
                (1.7, { $0.stack = []; $0.move("t-22", to: 1, "graveyard") }),
            ]),
            // Everything is hit at once.
            (board, 0.5, [
                (1.0, { $0.stack = [StackObject(id: "s-quake", name: "Pyroclasm", source: quake, rules: "Pyroclasm deals 2 damage to each creature.")] }),
                (1.8, { b in b.stack = []; for seat in ["m", "t"] { for i in 0..<12 { b.edit("\(seat)-\(i)") { $0.damage = 2 } } } }),
            ]),
            // Nine attack.
            (board, 0.5, [
                (1.1, { b in b.attack((0..<9).map { "m-\($0)" }) }),
                (2.4, { $0.step = "combat-damage"; $0.life[1] -= 30 }),
                (0.5, { $0.endCombat() }),
            ]),
        ])
    }

    // MARK: Full-screen scenes (BoardFXShow)

    /// A spell on the stack, and then what it did.
    private static func cast(_ name: String, _ type: String, _ cost: String, targets: [String] = [], rules: String = "", by seat: Int = 0, hold: Double = 1.0, rest: Double = 2.2,
                             _ deed: @escaping (inout Board) -> Void) -> [(hold: Double, change: (inout Board) -> Void)] {
        let card = Card(id: "spell-\(name)", name: name, type: type, cost: cost, rules: rules)
        return [(hold, { $0.stack = [StackObject(id: "s-\(name)-\($0.life[1])-\($0.library[0])", name: name, source: card, controller: seat, targets: targets, rules: rules)] }),
                (rest, { b in b.stack = []; b.library[0] -= 1; deed(&b); b.put(card, seat, "graveyard") })]
    }

    /// The five colours on a board as full as it gets in play. The last beat plays one card twice: full, then short.
    static var colours: BoardFXScene {
        let board = table(copies("m", 9), copies("t", 9), life: [38, 34])
        return BoardFXScene("colours", [
            (board, 0.6, cast("Iona's Judgment", "Sorcery", "{4}{W}", targets: ["t-3"], rules: "Exile target creature or enchantment.") { $0.move("t-3", to: 1, "exile") }),
            (board, 0.6, cast("Griptide", "Instant", "{3}{U}", targets: ["t-4"], rules: "Put target creature on top of its owner's library.") { $0.take("t-4"); $0.library[1] += 1 }),
            (board, 0.6, cast("Damnation", "Sorcery", "{2}{B}{B}", rules: "Destroy all creatures. They can't be regenerated.", rest: 3) { b in
                for seat in ["m", "t"] { for i in 0..<9 { b.move("\(seat)-\(i)", to: seat == "m" ? 0 : 1, "graveyard") } }
            }),
            (board, 0.6, cast("Skyshroud Claim", "Sorcery", "{3}{G}", rules: "Search your library for up to two Forest cards, put them onto the battlefield, then shuffle.") { b in
                for i in 0..<2 { b.put(land("Forest", "claimed-\(i)"), 0) }
            }),
            (board, 0.6, cast("Might of Oaks", "Instant", "{3}{G}", targets: ["m-4"], rules: "Target creature gets +7/+7 until end of turn.") { $0.edit("m-4") { $0.power! += 7; $0.toughness! += 7 } }),
            (board, 0.6, cast("Lava Axe", "Sorcery", "{4}{R}", rules: "Lava Axe deals 5 damage to target player or planeswalker.") { $0.life[1] -= 5 }),
            (board, 0.6, cast("Chandra's Outrage", "Instant", "{2}{R}{R}", targets: ["t-2"], rules: "Chandra's Outrage deals 4 damage to target creature and 2 damage to that creature's controller.", rest: 4.2) {
                $0.move("t-2", to: 1, "graveyard"); $0.life[1] -= 2
            } + cast("Chandra's Outrage", "Instant", "{2}{R}{R}", targets: ["t-5"], rules: "Chandra's Outrage deals 4 damage to target creature and 2 damage to that creature's controller.") {
                $0.move("t-5", to: 1, "graveyard"); $0.life[1] -= 2
            }),
        ])
    }

    /// What the table does for a big moment: a commander's name and landing, a hit of fifteen on a blocker and on a player, the last hit.
    static var staging: BoardFXScene {
        func boss(_ seat: Int) -> Card {
            seat == 0 ? Card(id: "boss", name: "Atraxa, Praetors' Voice", type: "Legendary Creature — Phyrexian Angel Horror", cost: "{G}{W}{U}{B}", power: 4, toughness: 4,
                             rules: "Flying, vigilance, deathtouch, lifelink")
                : Card(id: "boss", name: "Edgar Markov", type: "Legendary Creature — Vampire Knight", cost: "{3}{R}{W}{B}", power: 4, toughness: 4, rules: "First strike, haste")
        }
        func arrives(_ seat: Int) -> Beat {
            var board = table(copies("m", 7), copies("t", 7), active: seat)
            board.put(boss(seat), seat, "command")
            return (board, 0.6, [
                (2.3, { $0.take("boss"); $0.stack = [StackObject(id: "s-boss", name: boss(seat).name, source: boss(seat), controller: seat)] }),
                (1.6, { $0.stack = []; var card = boss(seat); card.id = "boss-2"; $0.put(card, seat) }),
            ])
        }
        func charges(blocked: Bool, last: Bool = false) -> Beat {
            (table([wurm] + copies("m", 5), copies("t", 6), life: [40, last ? 15 : 40]), 0.5,
             [(0.8, { $0.attack(["wurm"]) })] + (blocked ? [(0.8, { $0.block("t-5", "wurm") })] : [])
                + [(last ? 4 : 2, { b in
                    b.step = "combat-damage"
                    if blocked { b.move("t-5", to: 1, "graveyard"); b.life[1] -= 11 } else { b.life[1] -= 15 }
                    if last { b.out = [1]; b.winner = 0 }
                })])
        }
        return BoardFXScene("staging", [arrives(0), arrives(1), charges(blocked: false), charges(blocked: true), charges(blocked: false, last: true)])
    }

    /// What comes and goes at once, on a board as full as it gets in play.
    static var masses: BoardFXScene {
        let board = table(copies("m", 9), copies("t", 9), life: [38, 34])
        func came(_ name: String, _ type: String, _ cost: String, rest: Double = 2.2, _ deed: @escaping (inout Board) -> Void) -> [(hold: Double, change: (inout Board) -> Void)] {
            cast(name, type, cost, rest: rest, deed)
        }
        var again = board
        again.turn = 7
        return BoardFXScene("masses", [
            (board, 0.6, came("Ghalta, Primal Hunger", "Legendary Creature — Elder Dinosaur", "{10}{G}{G}") {
                $0.put(Card(id: "ghalta", name: "Ghalta, Primal Hunger", type: "Legendary Creature — Elder Dinosaur", cost: "{10}{G}{G}", power: 12, toughness: 12), 0)
            }),
            (board, 0.6, cast("Wrath of God", "Sorcery", "{2}{W}{W}", rules: "Destroy all creatures. They can't be regenerated.", rest: 3) { b in
                for seat in ["m", "t"] { for i in 0..<9 { b.move("\(seat)-\(i)", to: seat == "m" ? 0 : 1, "graveyard") } }
            }),
            (board, 0.6, cast("Secure the Wastes", "Instant", "{X}{W}", rules: "Create X 1/1 white Warrior creature tokens.") { b in
                for i in 0..<6 { var c = Card(id: "warrior-\(i)", name: "Warrior", type: "Token Creature — Warrior", power: 1, toughness: 1); c.token = true; b.put(c, 0) }
            }),
            (board, 0.6, cast("Boundless Realms", "Sorcery", "{6}{C}", rules: "Search your library for basic lands.") { b in
                for (i, name) in ["Forest", "Island", "Plains", "Swamp"].enumerated() { b.put(land(name, "realm-\(i)"), 0) }
            }),
            (board, 0.6, came("Elspeth, Sun's Champion", "Legendary Planeswalker — Elspeth", "{4}{W}{W}") {
                $0.put(Card(id: "elspeth", name: "Elspeth, Sun's Champion", type: "Legendary Planeswalker — Elspeth", cost: "{4}{W}{W}"), 0)
            }),
            (again, 0.8, [(2.2, { $0.turn = 8; $0.step = "upkeep" })]),
        ])
    }
}
#endif
