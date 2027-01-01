import Foundation

// The moments of a game besides casts, hits and deaths (docs/MOTION.md, 3 and 4): a turn passing, a row untapping, mana
// leaving its land, a spell countered, cards going from pile to pile, an aura taking hold, commander damage, poison, a
// player going out. Read from two snapshots like every other effect, drawn beside them, and never waited for. Arena board only.

enum BoardFXMoment: Equatable {
    /// It is this player's turn now.
    case turn(String)
    /// These stand up again together, one after another (BoardFXWave).
    case untapped(playerID: String, cards: [String])
    /// Lands and rocks tapped for mana: it goes to the pool, or straight to the object on the stack it pays for.
    case mana(playerID: String, sources: [Source], toStack: Bool)
    /// A spell or an ability was countered. `controllerID` is who had cast it.
    case countered(stackID: String, controllerID: String?, tint: BoardFXTint)
    /// Cards that never touched the table went from one zone to another: a discard, a mill, a spell done with. `cards` are
    /// the ones to show, `count` how many there were.
    case moved(playerID: String, cards: [String], from: BoardFXZone, to: BoardFXZone, count: Int)
    case shuffled(String)
    /// An Aura or an Equipment took hold of `host`. `flies`: it was on the table before, somewhere else.
    case attached(cardID: String, host: String, tint: BoardFXTint, flies: Bool)
    /// What one commander dealt to this player in combat, and all it has dealt them in this game.
    case commanderDamage(playerID: String, commander: String, amount: Int, total: Int)
    case poisoned(playerID: String, amount: Int, total: Int)
    /// This player is out. `last`: and with that the game is over.
    case knockedOut(String, last: Bool)
    /// A full-screen scene, or the staging around one big moment (BoardFXShow). The new looks only.
    case show(BoardFXShow)

    struct Source: Equatable {
        let card: String
        /// "W" to "G" or "C"; empty where the snapshot doesn't say.
        let color: String
    }

    /// Who or what it is about, for the faces the board keeps.
    var subjects: [String] {
        switch self {
        case let .turn(id), let .shuffled(id), let .knockedOut(id, _), let .poisoned(id, _, _): return [id]
        case let .commanderDamage(id, _, _, _): return [id]
        case let .untapped(_, cards), let .moved(_, cards, _, _, _): return cards
        case let .mana(_, sources, _): return sources.map(\.card)
        case let .countered(id, _, _): return [id]
        case let .attached(id, host, _, _): return [id, host]
        case let .show(show): return [show.source]
        }
    }

    var duration: TimeInterval {
        switch self {
        case .turn: return 0.6
        case let .untapped(_, cards): return BoardFXWave.length(cards.count)
        case .mana: return 0.45
        case .countered: return 0.6
        case let .moved(_, cards, _, _, _): return Self.flight + Double(max(0, cards.count - 1)) * Self.flightGap
        case .shuffled: return 0.5
        case .attached: return 0.45
        // Words to read; nothing waits for them.
        case .commanderDamage, .poisoned: return 1
        // The end of a player's game, and of the game.
        case let .knockedOut(_, last): return last ? 1.6 : 1
        case let .show(show): return show.length
        }
    }

    /// One card from pile to pile, and how far apart several leave.
    static let flight: TimeInterval = 0.4, flightGap: TimeInterval = 0.05
    /// How many cards of one move are shown flying.
    static let flightLimit = 5
    /// How long the last hit is seen before the result comes up over it.
    static let finale: TimeInterval = 1.3
    /// When an Equipment that moves reaches its new bearer and closes around it.
    static let clasp: TimeInterval = 0.28
    /// When card `index` of a move lands.
    static func landing(_ index: Int) -> TimeInterval { flight + Double(index) * flightGap }
}

/// A row untaps as a wave along it, over before a third of a second has passed.
enum BoardFXWave {
    static let turn: TimeInterval = 0.22
    static func delay(_ place: Int) -> TimeInterval { min(Double(max(0, place)) * 0.035, 0.3) }
    static func length(_ count: Int) -> TimeInterval { delay(count - 1) + turn }
}

/// Your hand and how large your library is, to tell a drawn card from one that came back from somewhere else.
struct ArenaHeldCards: Equatable {
    let ids: [String]
    let library: Int

    /// The cards that came off the library since `before`. None of a hand that hasn't been seen before, and none of a whole new board.
    func drawn(since before: ArenaHeldCards?) -> [String] {
        guard let before, library < before.library else { return [] }
        let new = ids.filter { !before.ids.contains($0) }
        return new.count <= 7 ? new : []
    }
}

/// Which cards of a row stand up again together, and in which order: one that untaps alone does so at once.
final class BoardFXUntapMemory {
    private var tapped: Set<String> = []
    private var places: [String: Int] = [:]

    func places(_ cards: [(id: String, tapped: Bool)]) -> [String: Int] {
        let now = Set(cards.filter(\.tapped).map(\.id))
        guard now != tapped else { return places }
        let risen = cards.filter { !$0.tapped && tapped.contains($0.id) }.map(\.id)
        places = risen.count > 1 ? Dictionary(uniqueKeysWithValues: zip(risen, 0...)) : [:]
        tapped = now
        return places
    }
}

/// A card that is turned over in flight: 1 shows its back, 0 its face. Edge-on in between, where the sides change.
struct BoardFXTurnOver: Equatable {
    let showsBack: Bool
    /// Degrees about the card's upright middle.
    let angle: Double
    init(_ p: Double) {
        let t = min(max(p, 0), 1)
        showsBack = t < 0.5
        angle = t < 0.5 ? 180 * t : 180 * t - 180
    }
}

extension BoardFXState {
    /// What a snapshot says beside its cards and its stack.
    struct Table: Equatable {
        var active: String?
        var turn: Int?
        var over = false
        /// Players out of the game, and when it is over everyone who didn't win.
        var out: Set<String> = []
        var poison: [String: Int] = [:]
        /// By player, by commander.
        var commanderDamage: [String: [String: Int]] = [:]
        var commanderNames: [String: String] = [:]
        /// Floating mana by player and colour.
        var mana: [String: [String: Int]] = [:]

        init() {}

        init(snapshot: GameSnapshot) {
            active = snapshot.activePlayerId
            turn = snapshot.turn
            over = snapshot.isCompleted
            for player in snapshot.players {
                if player.isOut { out.insert(player.playerId) }
                poison[player.playerId] = player.poison
                if let pool = player.manaPool {
                    mana[player.playerId] = ["W": pool.W, "U": pool.U, "B": pool.B, "R": pool.R, "G": pool.G, "C": pool.C].filter { $0.value > 0 }
                }
                for commander in player.commanders ?? [] {
                    commanderNames[commander.id] = commander.name
                    for (hurt, damage) in commander.damageToPlayers ?? [:] where damage > 0 { commanderDamage[hurt, default: [:]][commander.id] = damage }
                }
            }
            if over, let winners = snapshot.winnerPlayerIds, !winners.isEmpty {
                out.formUnion(snapshot.players.map(\.playerId).filter { !winners.contains($0) })
            }
        }
    }
}

enum BoardFXMomentReader {
    static func moments(from old: BoardFXState, to new: BoardFXState, events: [BoardFXEvent]) -> [BoardFXMoment] {
        let countered = counteredSpells(from: old, to: new)
        var moments: [BoardFXMoment] = []
        if let now = new.table.active, let was = old.table.active, now != was { moments.append(.turn(now)) }
        moments += untapped(from: old, to: new) + mana(from: old, to: new) + countered.map(\.moment)
        moments += moves(from: old, to: new, events: events, countered: Set(countered.map(\.card)))
        moments += shuffles(from: old, to: new) + attachments(from: old, to: new) + harm(from: old, to: new)
        for player in new.table.out.subtracting(old.table.out).sorted() { moments.append(.knockedOut(player, last: new.table.over)) }
        return moments
    }

    private static func table(_ state: BoardFXState) -> [BoardFXState.Card] {
        state.cards.values.filter { $0.zone == .battlefield }.sorted { ($0.place, $0.id) < ($1.place, $1.id) }
    }

    // MARK: Tapping

    private static func untapped(from old: BoardFXState, to new: BoardFXState) -> [BoardFXMoment] {
        let cards = table(new).filter { card in !card.tapped && old.cards[card.id].map { $0.zone == .battlefield && $0.tapped } == true }
        return Dictionary(grouping: cards, by: \.playerID).sorted { $0.key < $1.key }.map { .untapped(playerID: $0.key, cards: $0.value.map(\.id)) }
    }

    /// A land that tapped while its player's pool grew filled the pool; one that tapped with their own object on top of the
    /// stack paid for it. Anything else that taps shows only on itself.
    private static func mana(from old: BoardFXState, to new: BoardFXState) -> [BoardFXMoment] {
        let tapped = table(new).filter { card in card.tapped && !card.attacking && old.cards[card.id].map { $0.zone == .battlefield && !$0.tapped } == true }
        return Dictionary(grouping: tapped, by: \.playerID).sorted { $0.key < $1.key }.compactMap { player, cards in
            let pool = new.table.mana[player] ?? [:], had = old.table.mana[player] ?? [:]
            var gained = pool.flatMap { color, count in Array(repeating: color, count: max(0, count - (had[color] ?? 0))) }.sorted()
            let pays = gained.isEmpty && new.stack.first?.controllerID == player
            guard !gained.isEmpty || pays else { return nil }
            let sources = cards.filter { $0.isLand || (!gained.isEmpty && !$0.isCreature) || (!gained.isEmpty && cards.count == 1) }
            guard !sources.isEmpty else { return nil }
            return .mana(playerID: player, sources: sources.prefix(8).map { card in
                // The colour it is known for, if that is what came; else whatever came.
                if let own = card.landColors.first(where: { gained.contains($0) }), let index = gained.firstIndex(of: own) { gained.remove(at: index); return .init(card: card.id, color: own) }
                if !gained.isEmpty { return .init(card: card.id, color: gained.removeFirst()) }
                return .init(card: card.id, color: card.landColors.count == 1 ? card.landColors[0] : "")
            }, toStack: pays)
        }
    }

    // MARK: The stack

    /// The stack objects that were countered.
    static func countered(from old: BoardFXState, to new: BoardFXState) -> [String] {
        counteredSpells(from: old, to: new).compactMap { if case let .countered(id, _, _) = $0.moment { return id }; return nil }
    }

    /// Countered: an object that says it counters something resolved, and what it had named is gone with it. One that leaves a
    /// way out ("unless its controller pays") counts only where a permanent spell never reached the table.
    private static func counteredSpells(from old: BoardFXState, to new: BoardFXState) -> [(moment: BoardFXMoment, card: String)] {
        let waiting = Set(new.stack.map(\.id)), gone = old.stack.filter { !waiting.contains($0.id) }
        return gone.compactMap { object in
            guard let counter = gone.first(where: { other in
                other.id != object.id && other.counters && (other.targets.contains(object.id) || object.sourceID.map(other.targets.contains) == true)
            }) else { return nil }
            let landed = new.cards.values.contains { $0.zone == .battlefield && $0.name == object.name && old.cards[$0.id]?.zone != .battlefield }
            guard !landed, !counter.leavesAWayOut || object.isPermanentSpell else { return nil }
            return (.countered(stackID: object.id, controllerID: object.controllerID, tint: object.tint), object.sourceID ?? object.name)
        }
    }

    // MARK: From pile to pile

    private struct Way: Hashable { let player: String, from: BoardFXZone, to: BoardFXZone }

    private static func moves(from old: BoardFXState, to new: BoardFXState, events: [BoardFXEvent], countered: Set<String>) -> [BoardFXMoment] {
        var ways: [Way: [BoardFXState.Card]] = [:], order: [Way] = []
        func add(_ card: BoardFXState.Card, _ player: String, _ from: BoardFXZone, _ to: BoardFXZone) {
            let way = Way(player: player, from: from, to: to)
            if ways[way] == nil { order.append(way) }
            ways[way, default: []].append(card)
        }
        let waiting = Set(new.stack.map(\.id))
        var resolved = old.stack.filter { !waiting.contains($0.id) && !$0.isAbility }
        // A permanent can come back with a new id: its leaving is already shown.
        var fallen = old.cards.values.filter { $0.zone == .battlefield && new.cards[$0.id] == nil }.map { $0.playerID + "|" + $0.name }
        let piles = new.cards.values.filter { [.graveyard, .exile, .command].contains($0.zone) }.sorted { ($0.zone.rawValue, $0.place, $0.id) < ($1.zone.rawValue, $1.place, $1.id) }
        var unknown: [String: [BoardFXState.Card]] = [:]
        for card in piles {
            let was = old.cards[card.id]
            if was?.zone == card.zone || was?.zone == .battlefield { continue }
            let cast = resolved.firstIndex { $0.sourceID == card.id || $0.id == card.id || ($0.name == card.name && (was == nil || was?.zone == .stack)) }
            if let cast {
                let object = resolved.remove(at: cast)
                if !countered.contains(object.sourceID ?? object.name) { add(card, card.playerID, .stack, card.zone) }
            } else if let was {
                if was.zone != .stack { add(card, card.playerID, was.zone, card.zone) }
            } else if let index = fallen.firstIndex(of: card.playerID + "|" + card.name) {
                fallen.remove(at: index)
            } else { unknown[card.playerID, default: []].append(card) }
        }
        for (player, cards) in unknown.sorted(by: { $0.key < $1.key }) {
            // Where a card nobody had seen came from is told by what got smaller. Both or neither: no way is drawn.
            let hand = (old.hands[player] ?? 0) - (new.hands[player] ?? 0), library = (old.libraries[player] ?? 0) - (new.libraries[player] ?? 0)
            guard (hand > 0) != (library > 0) else { continue }
            for card in cards { add(card, player, hand > 0 ? .hand : .library, card.zone) }
        }
        // Back from a pile everybody could see.
        for card in old.cards.values.filter({ [.graveyard, .exile, .command].contains($0.zone) }).sorted(by: { ($0.place, $0.id) < ($1.place, $1.id) }) {
            let now = new.cards[card.id]
            if now?.zone == .hand { add(card, now?.playerID ?? card.playerID, card.zone, .hand); continue }
            guard now == nil, !new.cards.values.contains(where: { $0.name == card.name && old.cards[$0.id] == nil }),
                  !new.stack.contains(where: { $0.name == card.name }) else { continue }
            let player = card.playerID
            let hand = (new.hands[player] ?? 0) - (old.hands[player] ?? 0), library = (new.libraries[player] ?? 0) - (old.libraries[player] ?? 0)
            if hand > 0, library >= 0 { add(card, player, card.zone, .hand) } else if library > 0 { add(card, player, card.zone, .library) }
        }
        return order.map { way in
            let cards = ways[way] ?? []
            return .moved(playerID: way.player, cards: cards.suffix(BoardFXMoment.flightLimit).map(\.id), from: way.from, to: way.to, count: cards.count)
        }
    }

    /// Someone's library is shuffled where the object that just resolved says so: whoever's library it changed, else its own player's.
    private static func shuffles(from old: BoardFXState, to new: BoardFXState) -> [BoardFXMoment] {
        let waiting = Set(new.stack.map(\.id))
        guard let object = old.stack.first(where: { !waiting.contains($0.id) && $0.shuffles }) else { return [] }
        let changed = new.libraries.filter { player, count in old.libraries[player].map { $0 != count } ?? false }.keys.sorted()
        return (changed.isEmpty ? [object.controllerID].compactMap { $0 } : changed).map { .shuffled($0) }
    }

    // MARK: On the table

    private static func attachments(from old: BoardFXState, to new: BoardFXState) -> [BoardFXMoment] {
        table(new).compactMap { card in
            guard let host = card.attachedTo, new.cards[host]?.zone == .battlefield else { return nil }
            let was = old.cards[card.id].flatMap { $0.zone == .battlefield ? $0 : nil }
            guard was?.attachedTo != host else { return nil }
            return .attached(cardID: card.id, host: host, tint: card.tint, flies: was != nil)
        }
    }

    private static func harm(from old: BoardFXState, to new: BoardFXState) -> [BoardFXMoment] {
        var moments: [BoardFXMoment] = []
        for (player, dealt) in new.table.commanderDamage.sorted(by: { $0.key < $1.key }) {
            for (commander, total) in dealt.sorted(by: { $0.key < $1.key }) {
                let amount = total - (old.table.commanderDamage[player]?[commander] ?? 0)
                if amount > 0 { moments.append(.commanderDamage(playerID: player, commander: new.table.commanderNames[commander] ?? "", amount: amount, total: total)) }
            }
        }
        for (player, total) in new.table.poison.sorted(by: { $0.key < $1.key }) {
            if let was = old.table.poison[player], total > was { moments.append(.poisoned(playerID: player, amount: total - was, total: total)) }
        }
        return moments
    }
}

extension BoardFXScheduler {
    /// Moments play beside the effects of their update: none of those starts a frame later for them.
    static func place(_ moments: [BoardFXMoment], beside scheduled: [ScheduledBoardFX], level: BoardFXLevel, firstID: Int, hold: TimeInterval) -> [ScheduledBoardFX] {
        guard level != .off else { return [] }
        let base = min(max(hold, 0), maximumHold)
        let lines = scheduled.first { if case .abilityLine = $0.event { return true }; return false }?.handoff
        let hits = scheduled.filter { $0.strike != nil }.map(\.handoff)
        func life(_ player: String) -> TimeInterval? {
            scheduled.first { if case .lifeChanged(player, _) = $0.event { return true }; return false }?.delay
        }
        let counters = moments.contains { if case .countered = $0 { return true }; return false }
        return moments.enumerated().map { index, moment in
            let at: TimeInterval
            switch moment {
            // The tiles and the phase have already changed.
            case .turn, .untapped, .mana: at = 0
            case .countered: at = base
            // A spell goes to its pile as what it did begins; what it did to a hand or a library follows its line.
            case let .moved(_, _, from, _, _): at = from == .stack ? base + (counters ? 0.3 : 0) : lines ?? base
            case .shuffled: at = (lines ?? base) + 0.15
            case let .attached(id, _, _, flies):
                at = flies ? base : scheduled.first { if case .enteredBattlefield(id, _, _, _, _) = $0.event { return true }; return false }?.landing ?? base
            case let .commanderDamage(player, _, _, _), let .poisoned(player, _, _): at = hits.max() ?? life(player) ?? base
            case let .knockedOut(player, _): at = hits.max() ?? life(player) ?? base
            case .show: at = base
            }
            return ScheduledBoardFX(id: firstID + index, event: .moment(moment), delay: at, duration: moment.duration, usesMotion: level == .full, pace: .arena)
        }
    }

    /// A show lies beside everything else. Only the last hit changes something: a player's going out waits until the picture
    /// has been held, and nothing comes after it that could wait for it.
    static func add(_ show: BoardFXShow, at delay: TimeInterval, to scheduled: [ScheduledBoardFX], level: BoardFXLevel, id: Int) -> [ScheduledBoardFX] {
        var scheduled = scheduled
        if show.kind == .finale, level == .full, let index = scheduled.firstIndex(where: { if case .moment(.knockedOut(_, last: true)) = $0.event { return true }; return false }) {
            let out = scheduled[index]
            scheduled[index] = ScheduledBoardFX(id: out.id, event: out.event, delay: out.delay + BoardFXShow.held, duration: out.duration, usesMotion: out.usesMotion, pace: out.pace)
        }
        scheduled.append(ScheduledBoardFX(id: id, event: .moment(.show(show)), delay: delay, duration: show.length, usesMotion: level == .full, pace: .arena))
        return scheduled
    }
}
