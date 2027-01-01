import CoreGraphics
import Foundation

// The part of the board's effects that says how things move: how hard a hit is, who caused what, and where a card or a
// portrait stands at each moment of an effect. Pure numbers, no views, so every look shares it and the portable tests
// cover it (docs/MOTION.md). Only the Arena pace uses it; the Hearth board keeps the effects it had.

/// How hard a hit reads: 1-2 a tap, 3-5 a hit, 6-9 heavy, 10 and more shakes the table.
enum BoardFXForce: Int, Comparable, CaseIterable {
    case tap, hit, heavy, crushing

    init(damage: Int) {
        switch damage {
        case ..<3: self = .tap
        case ..<6: self = .hit
        case ..<10: self = .heavy
        default: self = .crushing
        }
    }

    static func < (a: BoardFXForce, b: BoardFXForce) -> Bool { a.rawValue < b.rawValue }

    /// How far what is hit gives way, as a share of its height.
    var give: Double { [0.05, 0.1, 0.17, 0.26][rawValue] }
    /// How long everything stops at the hit: one to five frames at 60 a second.
    var stop: TimeInterval { [0.02, 0.035, 0.06, 0.085][rawValue] }
    /// The light and sparks of the hit, from its centre, in points on a card 100 points tall.
    var reach: Double { [62, 86, 118, 160][rawValue] }
}

/// What a strike needs to look like itself.
struct BoardFXStrike: Equatable {
    var damage: Int
    var keywords: Set<CombatKeyword> = []
    /// Trample: the player it carries on into, through the blocker.
    var carriesInto: String? = nil
    /// Lifelink: whose life it sends home.
    var heals: String? = nil
    /// How many more attackers of the same pile this strike stands for.
    var others = 0
    /// Whether its hit flashes. In a fast volley only some do: never more than three flashes a second.
    var flashes = true

    var force: BoardFXForce { BoardFXForce(damage: damage) }
    var total: Int { damage * (others + 1) }
}

/// Seconds inside one strike. All of it fits the 0.45 s a strike always took: a short wind-up, a fast charge, the hit at
/// the same moment as before, a stop, and the way home.
enum BoardFXStrikeBeat {
    static func windup(_ duration: TimeInterval) -> TimeInterval { duration * 0.19 }
    static func impact(_ duration: TimeInterval) -> TimeInterval { duration * BoardFXScheduler.strikeImpactFraction }
    /// Trample: when it reaches the player behind the blocker.
    static func carry(_ duration: TimeInterval) -> TimeInterval { impact(duration) + duration * 0.22 }
}

/// What the snapshots say about why things changed. Empty on the Hearth board.
struct BoardFXContext: Equatable {
    static let none = BoardFXContext()

    /// By attacker.
    var strikes: [String: BoardFXStrike] = [:]
    /// By stack object: the permanent whose ability it is.
    var abilitySources: [String: String] = [:]
    /// Lines from what caused a change to what changed, and changes only the Arena board shows.
    var extras: [BoardFXEvent] = []
    /// Attackers another attacker of their pile stands for.
    var folded: Set<String> = []
    var isEmpty: Bool { self == .none }

    /// Drawn strikes of one pile, and lines in one update.
    static let pileStrikes = 5, strikeLimit = 8, lineLimit = 8

    init() {}

    init(from old: BoardFXState, to new: BoardFXState, events: [BoardFXEvent]) {
        for item in new.stack { if item.isAbility, let source = item.sourceID, new.cards[source]?.zone == .battlefield { abilitySources[item.id] = source } }
        readStrikes(events, old: old, new: new)
        let draws = Self.draws(from: old, to: new)
        let tapped = Self.tapped(from: old, to: new)
        extras = draws + Self.lines(for: events + draws + tapped, tapped: Set(tapped.map(\.subjectID)), from: old, to: new)
        // A permanent that only tapped shows nothing unless something tapped it down.
        let caused = Set(extras.compactMap { event -> String? in if case let .abilityLine(_, .card(id), _, _) = event { return id }; return nil })
        extras += tapped.filter { caused.contains($0.subjectID) }
    }

    /// The events with the lines and extra changes in their places, and the folded strikes gone.
    func adding(to events: [BoardFXEvent]) -> [BoardFXEvent] {
        var drawn = 0
        let kept = events.filter { event in
            guard case let .combatStrike(id, _, _, _) = event else { return true }
            guard !folded.contains(id) else { return false }
            drawn += 1
            return drawn <= Self.strikeLimit
        }
        return (Self.crescendo(kept, strikes: strikes) + extras).enumerated().sorted { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }.map(\.element)
    }

    /// The strikes of a step go from the lightest to the heaviest, so a volley builds up.
    private static func crescendo(_ events: [BoardFXEvent], strikes: [String: BoardFXStrike]) -> [BoardFXEvent] {
        var events = events
        for step in [4, 5] {
            let places = events.indices.filter { events[$0].order == step && events[$0] != .firstStrikeBeat }
            let sorted = places.map { events[$0] }.enumerated().sorted {
                (strikes[$0.element.subjectID]?.total ?? 0, $0.offset) < (strikes[$1.element.subjectID]?.total ?? 0, $1.offset)
            }
            for (place, event) in zip(places, sorted) { events[place] = event.element }
        }
        return events
    }

    // MARK: Strikes

    private mutating func readStrikes(_ events: [BoardFXEvent], old: BoardFXState, new: BoardFXState) {
        var piles: [String: [String]] = [:]
        for event in events {
            guard case let .combatStrike(id, target, _, _) = event, let card = old.cards[id] else { continue }
            var strike = BoardFXStrike(damage: max(0, card.power ?? 1), keywords: BoardEventDiffer.keywords(of: id, old: old, new: new))
            func gained(_ player: String) -> Int { (new.lives[player] ?? 0) - (old.lives[player] ?? 0) }
            if strike.keywords.contains(.lifelink), strike.damage > 0 { strike.heals = card.playerID }
            if case .card = target, strike.keywords.contains(.trample), let defender = old.defenders[id] ?? new.defenders[id],
               old.lives[defender] != nil, gained(defender) < 0 { strike.carriesInto = defender }
            strikes[id] = strike
            if case let .player(player) = target {
                let key = [card.name, card.playerID, player, "\(card.power ?? 0)/\(card.toughness ?? 0)", "\(card.damage)", "\(card.counters)",
                           strike.keywords.map(\.rawValue).sorted().joined(separator: ",")].joined(separator: "|")
                if piles[key]?.contains(id) != true { piles[key, default: []].append(id) }
            }
        }
        for pile in piles.values where pile.count > Self.pileStrikes {
            for id in pile.dropFirst(Self.pileStrikes) { folded.insert(id) }
            // Shared out, so the numbers add up.
            for index in 0..<(pile.count - Self.pileStrikes) { strikes[pile[index % Self.pileStrikes]]?.others += 1 }
        }
    }

    // MARK: Who did it

    private static func draws(from old: BoardFXState, to new: BoardFXState) -> [BoardFXEvent] {
        new.hands.sorted { $0.key < $1.key }.compactMap { player, count in
            guard let had = old.hands[player], let library = new.libraries[player], let was = old.libraries[player] else { return nil }
            let drawn = min(count - had, was - library)
            return drawn > 0 ? .cardsDrawn(playerID: player, count: drawn) : nil
        }
    }

    private static func tapped(from old: BoardFXState, to new: BoardFXState) -> [BoardFXEvent] {
        new.cards.values.sorted { $0.id < $1.id }.compactMap { card in
            guard card.zone == .battlefield, card.tapped, !card.attacking, let was = old.cards[card.id], was.zone == .battlefield, !was.tapped else { return nil }
            return .tappedDown(cardID: card.id)
        }
    }

    /// One line per change that a single object leaving the stack explains. When the snapshots can't say who did it (a combat
    /// hit, two objects resolving in one update, something new going on the stack at the same moment, another step), only
    /// what an object named as its target is still credited to it.
    private static func lines(for events: [BoardFXEvent], tapped: Set<String>, from old: BoardFXState, to new: BoardFXState) -> [BoardFXEvent] {
        guard !events.contains(where: { if case .combatStrike = $0 { return true }; return $0 == .firstStrikeBeat }) else { return [] }
        let waiting = Set(new.stack.map(\.id)), before = Set(old.stack.map(\.id))
        let resolved = old.stack.filter { !waiting.contains($0.id) }
        guard !resolved.isEmpty else { return [] }
        let alone = resolved.count == 1 && old.step == new.step && new.stack.allSatisfy { before.contains($0.id) }
        var lines: [BoardFXEvent] = [], reached = Set<String>()
        for event in events {
            guard lines.count < lineLimit, let (target, boon) = effect(event) else { continue }
            let subject = event.subjectID
            // A spell's own card moving, or a permanent arriving, isn't something it did to another.
            let named = resolved.filter { $0.targets.contains(subject) }
            let object: BoardFXState.StackItem
            if named.count == 1 { object = named[0] } else if alone { object = resolved[0] } else { continue }
            // A land or a mana rock tapped at that moment was tapped by its owner.
            if tapped.contains(subject), named.isEmpty, new.cards[subject]?.playerID == object.controllerID || new.cards[subject]?.isLand == true { continue }
            // What pays for itself (a sacrificed source, a source that taps or grows) shows on the card alone.
            guard subject != object.sourceID else { continue }
            guard reached.insert("\(target)").inserted else { continue }
            let source = object.isAbility ? object.sourceID.flatMap { id in old.cards[id]?.zone == .battlefield ? id : nil } : nil
            // An ability whose permanent isn't on the table has nowhere to come from but its card on the stack.
            lines.append(.abilityLine(from: source, to: target, tint: object.tint, boon: boon))
        }
        return lines
    }

    /// What a change is a line to, and whether it is good for whom it reaches.
    private static func effect(_ event: BoardFXEvent) -> (target: BoardFXStrikeTarget, boon: Bool)? {
        switch event {
        case let .damageMarked(id, _), let .tappedDown(id): return (.card(id), false)
        case let .leftBattlefield(id, _, _, _): return (.card(id), false)
        case let .countersChanged(id, kind, delta): return (.card(id), kind == .minusOne ? delta < 0 : delta > 0)
        case let .statsChanged(id, power, toughness): return (.card(id), power + toughness >= 0)
        case let .phased(id, _): return (.card(id), false)
        case let .lifeChanged(id, delta): return (.player(id), delta > 0)
        case let .cardsDrawn(id, _): return (.library(id), true)
        // The chain of a stolen card already says who takes it (controlChanged).
        default: return nil
        }
    }
}

/// Where a card or a portrait stands during an effect, relative to its place. Fractions are of its own height, so a small
/// card on a full board moves less.
struct BoardFXPose: Equatable {
    static let rest = BoardFXPose()
    var x: Double = 0
    var y: Double = 0
    var scale: Double = 1
    /// Degrees in the plane of the table.
    var turn: Double = 0
    /// Degrees about the card's horizontal middle: positive lifts the near edge, so it leans away from you.
    var lean: Double = 0
    var opacity: Double = 1
    /// Degrees about the card's upright middle, as it is turned over.
    var flip: Double = 0

    func adding(_ other: BoardFXPose) -> BoardFXPose {
        BoardFXPose(x: x + other.x, y: y + other.y, scale: scale * other.scale, turn: turn + other.turn, lean: lean + other.lean,
                    opacity: min(opacity, other.opacity), flip: flip + other.flip)
    }
}

/// One movement of a tile or a portrait, timed from its batch's first drawn frame (BoardFXClock).
struct BoardFXTileMove: Equatable {
    enum Kind: Equatable {
        /// Declared as an attacker: drops, then springs up and forward into its stance.
        case lift(direction: Double)
        /// Declared as a blocker: steps forward and squares up.
        case brace(direction: Double)
        /// Hit: gives way along `direction`, stops with the hit, comes back.
        case knock(force: BoardFXForce, direction: Double)
        /// Its ability is what is happening: a short swell.
        case answer
        /// Something good or bad was done to it.
        case swell, shrink
        /// Tapped down by something else.
        case shudder
        /// Something heavy came down near it (`weight` 1) or far away (0): it hops and settles, tilted `way`.
        case rock(weight: Double, way: Double)
    }
    let batch: Date
    let from: TimeInterval
    let kind: Kind

    var length: TimeInterval {
        switch kind {
        case .lift: return 0.42
        case .brace: return 0.36
        case let .knock(force, _): return 0.34 + force.stop
        case .answer: return 0.26
        case .swell, .shrink: return 0.4
        case .shudder: return 0.36
        case .rock: return 0.34
        }
    }
    var until: TimeInterval { from + length }

    /// `t`: seconds since the move began.
    func pose(at t: TimeInterval) -> BoardFXPose {
        guard t >= 0, t < length else { return .rest }
        let p = t / length
        switch kind {
        case let .lift(direction):
            // A crouch of three frames, then up past its place and back.
            let crouch = Self.bump(t / 0.12), spring = t < 0.07 ? 0 : Self.settle((t - 0.07) / (length - 0.07))
            return BoardFXPose(y: direction * (0.24 * spring - 0.05 * crouch), scale: 1 - 0.07 * crouch + 0.13 * spring, lean: -direction * 16 * spring)
        case let .brace(direction):
            let spring = Self.settle(p)
            return BoardFXPose(y: direction * 0.1 * spring, scale: 1 + 0.08 * spring, lean: direction * 9 * spring)
        case let .knock(force, direction):
            let stop = force.stop
            let turn = direction * [1.5, 3, 5, 8][force.rawValue]
            if t < stop + 0.03 {
                // Gives way in two frames and stays there while the hit stops.
                let k = min(1, t / 0.03)
                return BoardFXPose(y: direction * force.give * k, scale: 1 - 0.35 * force.give * k, turn: turn * k, lean: -direction * 60 * force.give * k)
            }
            let back = Self.ring((t - stop - 0.03) / (length - stop - 0.03))
            return BoardFXPose(y: direction * force.give * back, scale: 1 - 0.35 * force.give * back, turn: turn * back, lean: -direction * 60 * force.give * back)
        case .answer: return BoardFXPose(scale: 1 + 0.1 * Self.bump(p))
        case .swell: return BoardFXPose(scale: 1 + 0.12 * Self.bump(min(1, p * 1.2)))
        case .shrink: return BoardFXPose(scale: 1 - 0.09 * Self.bump(p))
        case let .rock(weight, way):
            return BoardFXPose(y: -0.16 * weight * Self.bump(min(1, p * 1.9)), scale: 1 + 0.05 * weight * Self.bump(min(1, p * 1.9)), turn: 6 * weight * way * sin(p * .pi * 3) * (1 - p))
        case .shudder: return BoardFXPose(x: 0.045 * sin(p * .pi * 7) * (1 - p), scale: 1 - 0.05 * Self.bump(p))
        }
    }

    /// 0 → 1 → 0.
    static func bump(_ p: Double) -> Double { p <= 0 || p >= 1 ? 0 : sin(.pi * p) }
    /// Up fast, a little past, back to 0: what springs into a place the tile then keeps by itself.
    static func settle(_ p: Double) -> Double { p <= 0 || p >= 1 ? 0 : sin(.pi * pow(p, 0.62)) * (1 - p * 0.35) }
    /// 1 → 0 with one swing past.
    static func ring(_ p: Double) -> Double { p <= 0 ? 1 : p >= 1 ? 0 : cos(p * .pi * 1.5) * pow(1 - p, 1.6) }

    /// Every move of one tile at `now`, together.
    static func pose(_ moves: [BoardFXTileMove], now: Date, origin: (Date) -> Date?) -> BoardFXPose {
        moves.reduce(.rest) { pose, move in
            guard let start = origin(move.batch) else { return pose }
            return pose.adding(move.pose(at: now.timeIntervalSince(start) - move.from))
        }
    }
}

/// The life a portrait shows while hits land: the old total until the first one, then down with each.
struct BoardFXLifeCount: Equatable {
    struct Step: Equatable { let at: TimeInterval; let life: Int }
    let batch: Date
    let before: Int
    let steps: [Step]

    func life(at t: TimeInterval) -> Int { steps.last { $0.at <= t }?.life ?? before }

    /// `strikes`: when each hit on this player lands and what it deals; `settles`: when the life number shows.
    init(batch: Date, before: Int, after: Int, strikes: [(at: TimeInterval, damage: Int)], settles: TimeInterval) {
        self.batch = batch
        self.before = before
        var steps: [Step] = [], life = before
        if after < before {
            for strike in strikes.sorted(by: { $0.at < $1.at }) where strike.at < settles {
                life = max(after, life - strike.damage)
                steps.append(Step(at: strike.at, life: life))
            }
        }
        steps.append(Step(at: settles, life: after))
        self.steps = steps
    }

    var settles: TimeInterval { steps.last?.at ?? 0 }

    /// What a portrait shows at `now`: the oldest count still going, else the total.
    static func shown(_ counts: [BoardFXLifeCount], total: Int, now: Date, origin: (Date) -> Date?) -> Int {
        for count in counts {
            guard let start = origin(count.batch) else { return count.before }
            let t = now.timeIntervalSince(start)
            if t < count.settles { return count.life(at: t) }
        }
        return total
    }
}

/// The way of one attacker through its strike. Wind-up, charge, hit, a stop, and home; a flyer rises first and comes down
/// from above, a trampler carries on into the player behind the blocker.
struct BoardFXStrikePath: Equatable {
    struct Place: Equatable {
        var center: CGPoint
        var pose: BoardFXPose
        /// 0 on the table, 1 high above it: how far its shadow falls from it.
        var lift: Double
    }

    let from: CGPoint
    /// Where the card's middle stands at the hit.
    let hit: CGPoint
    var through: CGPoint? = nil
    let height: CGFloat
    var force = BoardFXForce.hit
    var flying = false
    var duration: TimeInterval = 0.45
    /// How its tile leans while it attacks: it leaves from that pose and lands in it.
    static let stance: Double = 13

    static let home: TimeInterval = 0.24
    var impact: TimeInterval { BoardFXStrikeBeat.impact(duration) }
    /// When it turns back.
    var turnsBack: TimeInterval { (through == nil ? impact : BoardFXStrikeBeat.carry(duration)) + force.stop }
    var length: TimeInterval { turnsBack + Self.home }

    static func length(of strike: BoardFXStrike, duration: TimeInterval) -> TimeInterval {
        (strike.carriesInto == nil ? BoardFXStrikeBeat.impact(duration) : BoardFXStrikeBeat.carry(duration)) + strike.force.stop + home
    }

    private var unit: CGPoint {
        let dx = hit.x - from.x, dy = hit.y - from.y, d = max(1, hypot(dx, dy))
        return CGPoint(x: dx / d, y: dy / d)
    }

    func place(at t: TimeInterval) -> Place? {
        guard t >= 0, t < length else { return nil }
        let way: Double = unit.y <= 0 ? -1 : 1
        // It points where it goes, a little.
        let aim = Double(unit.x) * -way * 26
        let grow = 1.12 + 0.05 * Double(force.rawValue), high = flying ? 1.42 : grow
        let pull = height * (0.14 + 0.05 * CGFloat(force.rawValue))
        let back = CGPoint(x: from.x - unit.x * pull, y: from.y - unit.y * pull - (flying ? height * 0.3 : 0))
        let windup = BoardFXStrikeBeat.windup(duration)
        if t < windup {
            let k = Self.easeOut(t / windup)
            return Place(center: Self.mix(from, back, k), pose: BoardFXPose(scale: 1 + (high - 1) * k, turn: aim * 0.4 * k, lean: -way * Self.stance * (1 - k) + way * 16 * k), lift: k * (flying ? 1 : 0.5))
        }
        if t < impact {
            let p = (t - windup) / (impact - windup), k = p * p * (1.6 - 0.6 * p)
            var center = Self.mix(back, hit, k)
            // A flyer keeps its height most of the way and drops onto its target.
            if flying { center.y -= height * 0.35 * CGFloat(sin(.pi * p)) }
            return Place(center: center, pose: BoardFXPose(scale: high + (grow - high) * k, turn: aim, lean: way * (16 - 40 * k)),
                         lift: flying ? 1 - 0.85 * p * p : 0.5 - 0.35 * k)
        }
        let stopped = BoardFXPose(scale: grow - 0.06, turn: aim, lean: -way * 24)
        if let through {
            let carry = BoardFXStrikeBeat.carry(duration)
            if t < carry {
                // Slowed by the blocker, then through.
                let p = (t - impact) / (carry - impact), k = p * p
                return Place(center: Self.mix(hit, through, k), pose: stopped, lift: 0.3)
            }
        }
        let end = through ?? hit
        if t < turnsBack {
            // The stop: held against what it hit, with a shiver that dies out.
            let p = (t - (turnsBack - force.stop)) / force.stop, shiver = CGFloat(sin(p * .pi * 5) * (1 - p)) * height * 0.02 * CGFloat(force.rawValue)
            return Place(center: CGPoint(x: end.x + shiver, y: end.y), pose: stopped, lift: 0.15)
        }
        let p = (t - turnsBack) / Self.home, k = Self.easeOut(p)
        var center = Self.mix(end, from, k)
        center.y -= height * 0.12 * CGFloat(sin(.pi * p))
        return Place(center: center, pose: BoardFXPose(scale: 1 + (stopped.scale - 1) * (1 - k), turn: aim * (1 - k), lean: -way * (24 * (1 - k) + Self.stance * k)), lift: 0.6 * sin(.pi * p))
    }

    static func easeOut(_ t: Double) -> Double { 1 - pow(1 - min(max(t, 0), 1), 3) }
    static func mix(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
}

extension BoardFXStrikeTarget {
    var isPlayer: Bool { if case .player = self { return true }; return false }
    var id: String { switch self { case let .card(id), let .player(id), let .library(id): return id } }
}

extension BoardFXEvent {
    func leaves(_ card: String) -> Bool { if case .leftBattlefield(card, _, _, _) = self { return true }; return false }
}
