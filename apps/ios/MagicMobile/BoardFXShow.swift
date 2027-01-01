import CoreGraphics
import Foundation

// The full-screen scenes of the new looks and the staging around them (docs/MOTION.md, "Full-screen scenes"): which play is
// worth one, how long it is, and what the table does meanwhile. A show lies beside the schedule: it is built from effects that
// already have their times and moves none of them. Pure numbers; BoardFXShowStage draws.

struct BoardFXShow: Equatable {
    enum Kind: Equatable {
        /// A spell of that colour did what its colour does.
        case white, blue, black, red, green
        /// A commander was cast: its name in letters.
        case commander(String)
        /// A commander lands.
        case arrival
        /// A strike of ten or more.
        case crush
        /// The hit that ends the game.
        case finale

        var isColour: Bool { [.white, .blue, .black, .red, .green].contains(self) }
    }

    /// What it happens to, and how long after the deed.
    struct Mark: Equatable {
        let target: BoardFXStrikeTarget
        var at: TimeInterval = 0
    }

    let kind: Kind
    let marks: [Mark]
    /// The object on the stack or the card it comes from, and whose it is.
    let source: String
    var controllerID: String? = nil
    /// From its start until the deed itself: a line arrives, a blow lands.
    var deed: TimeInterval = 0
    /// What a card does after its first time in a game.
    var short = false
    /// Ended early by a tap, this long after its start.
    var cut: TimeInterval? = nil

    static let cutFade: TimeInterval = 0.12
    /// Two shows begin at least this far apart; what comes sooner gets its short form.
    static let apart: TimeInterval = 4
    /// The longest lead: what a scene does before its deed.
    static let lead: TimeInterval = 0.25, shortLead: TimeInterval = 0.15
    /// The last hit: two colours, held still, then a quiet until the portrait breaks.
    static let held: TimeInterval = 0.2, quiet: TimeInterval = 0.6
    /// The result comes up this long after the last hit.
    static let finale: TimeInterval = 1.9
    static let bend: TimeInterval = 0.4

    /// What is left of it after the deed.
    private var tail: TimeInterval {
        switch kind {
        case .white, .blue, .black, .red, .green: return (short ? 0.35 : 0.75) + (marks.map(\.at).max() ?? 0)
        case .commander: return short ? 0.6 : 1.4
        case .arrival: return 0.45
        case .crush: return 0.55
        case .finale: return Self.finale
        }
    }

    var length: TimeInterval { cut.map { $0 + Self.cutFade } ?? deed + tail }

    /// What a tap leaves of it: gone within a tenth of a second.
    func cut(at t: TimeInterval) -> BoardFXShow {
        guard cut == nil, kind != .finale, t < deed + tail else { return self }
        var show = self
        show.cut = max(0, t)
        return show
    }

    /// 1 while it plays, 0 once a tap has ended it.
    func presence(at t: TimeInterval) -> Double {
        guard let cut else { return 1 }
        return min(1, max(0, 1 - (t - cut) / Self.cutFade))
    }

    // MARK: What the table does

    /// How dark everything but the cards that matter is, 0 to 1. Never below 35 % of its light.
    func dim(at t: TimeInterval) -> Double {
        guard t > 0, t < length else { return 0 }
        let depth: Double
        switch kind {
        case .white, .red: depth = 0.5
        case .blue, .green: depth = 0.4
        // The smoke is the dark.
        case .black: depth = 0.3
        case .commander, .finale: depth = 0.65
        case .arrival: depth = 0
        case .crush: depth = 0.5
        }
        let whole = deed + tail
        return depth * (short ? 0.7 : 1) * Self.smooth(t / 0.2) * Self.smooth((whole - t) / 0.25) * presence(at: t)
    }

    /// The camera's most: how near the board comes. 1 stays where it is.
    var nearest: Double {
        guard !short else { return 1 }
        switch kind {
        case .commander, .crush: return 1.12
        case .finale: return 1.2
        case .red: return 1.07
        case .green, .white, .blue: return 1.05
        case .black: return 1.04
        case .arrival: return 1
        }
    }

    /// In over 0.3 s, out over 0.5: the board is back where it was when the show ends.
    func camera(at t: TimeInterval) -> Double {
        guard nearest > 1, t > 0, t < deed + tail else { return 1 }
        let whole = deed + tail
        return 1 + (nearest - 1) * Self.smooth(t / 0.3) * Self.smooth((whole - t) / min(0.5, whole * 0.5))
    }

    /// When the bent ring leaves, if this show has one, and how far along it is at `t`.
    var bends: TimeInterval? {
        guard !short else { return nil }
        switch kind {
        case .blue, .crush: return deed + (kind == .crush ? BoardFXForce.crushing.stop : 0)
        case .arrival: return deed
        case .finale: return deed + Self.held
        default: return nil
        }
    }

    func bend(at t: TimeInterval) -> Double? {
        guard let bends, cut == nil, t >= bends, t < bends + Self.bend else { return nil }
        return (t - bends) / Self.bend
    }

    /// The last hit is held in two colours.
    func isHeld(at t: TimeInterval) -> Bool { kind == .finale && t >= deed && t < deed + Self.held }

    /// How much of a colour's picture there is: in with the deed, out with the scene.
    func colour(at t: TimeInterval) -> Double {
        guard t > 0, t < length else { return 0 }
        return Self.smooth((deed + tail - t) / (short ? 0.18 : 0.3)) * presence(at: t)
    }

    static func smooth(_ t: Double) -> Double { let u = min(max(t, 0), 1); return u * u * (3 - 2 * u) }

    // MARK: The name

    /// A commander's name as it is written up: what stands before the comma, and the rest under it.
    static func title(_ name: String) -> (name: String, epithet: String) {
        let parts = name.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        return (parts.first ?? name, parts.count > 1 ? parts[1] : "")
    }

    /// How many letters of a name stand at `t`, and how far the newest has come: one every three frames, all by 0.9 s.
    static func letters(_ count: Int, at t: TimeInterval) -> (standing: Int, newest: Double) {
        guard count > 0, t >= 0.1 else { return (0, 0) }
        let step = min(0.05, 0.75 / Double(count)), place = (t - 0.1) / step
        return (min(count, Int(place) + 1), min(1, (place - Double(min(count - 1, Int(place)))) * step / 0.09))
    }
}

/// What has been shown in this game, so a card plays its scene in full once.
struct BoardFXShowMemory: Equatable {
    var seen: Set<String> = []
    var last: (start: Date, end: Date)?

    static func == (a: Self, b: Self) -> Bool { a.seen == b.seen && a.last?.start == b.last?.start && a.last?.end == b.last?.end }
}

enum BoardFXShowReader {
    /// A spell that changed this many permanents is worth a scene whatever it cost.
    static let several = 3
    static let manaValue = 4
    static let growth = 4

    /// The one show of this update and when it starts (seconds after the update), or none. `scheduled` is only read.
    static func show(from old: BoardFXState, to new: BoardFXState, scheduled: [ScheduledBoardFX], commanders: Set<String> = []) -> (show: BoardFXShow, at: TimeInterval)? {
        if let last = finale(old, new, scheduled) { return last }
        for fx in scheduled {
            if case let .spellCast(id, name, controller, _, .commander) = fx.event {
                return (BoardFXShow(kind: .commander(name), marks: [], source: id, controllerID: controller), fx.delay)
            }
        }
        if let blow = crush(scheduled) { return blow }
        for fx in scheduled {
            guard case let .enteredBattlefield(id, player, _, _, _) = fx.event, let card = new.cards[id], !card.isToken, commanders.contains(card.name) else { continue }
            return begin(BoardFXShow(kind: .arrival, marks: [.init(target: .card(id))], source: id, controllerID: player), deed: fx.landing, from: 0)
        }
        return colour(old, new, scheduled)
    }

    /// Starts a show so that its deed falls on `deed`, with as much lead as there is time for.
    private static func begin(_ show: BoardFXShow, deed: TimeInterval, from earliest: TimeInterval, lead: TimeInterval = BoardFXShow.lead) -> (BoardFXShow, TimeInterval) {
        var show = show
        let at = max(earliest, deed - lead)
        show.deed = max(0, deed - at)
        return (show, at)
    }

    private static func finale(_ old: BoardFXState, _ new: BoardFXState, _ scheduled: [ScheduledBoardFX]) -> (BoardFXShow, TimeInterval)? {
        guard new.table.over, !old.table.over, let player = new.table.out.subtracting(old.table.out).sorted().first else { return nil }
        let hits = scheduled.filter { $0.strike != nil }
        let hit = hits.map(\.handoff).max() ?? scheduled.first { if case .lifeChanged(player, _) = $0.event { return true }; return false }?.delay ?? 0
        let source = hits.max { $0.handoff < $1.handoff }?.event.subjectID ?? player
        return begin(BoardFXShow(kind: .finale, marks: [.init(target: .player(player))], source: source), deed: hit, from: 0, lead: 0.3)
    }

    private static func crush(_ scheduled: [ScheduledBoardFX]) -> (BoardFXShow, TimeInterval)? {
        // The heaviest comes last in a volley.
        guard let fx = scheduled.last(where: { $0.strike?.force == .crushing }), case let .combatStrike(id, target, _, _) = fx.event else { return nil }
        return begin(BoardFXShow(kind: .crush, marks: [.init(target: target)], source: id), deed: fx.handoff, from: 0)
    }

    private static func colour(_ old: BoardFXState, _ new: BoardFXState, _ scheduled: [ScheduledBoardFX]) -> (BoardFXShow, TimeInterval)? {
        // A fight's wounds are not a spell's doing.
        guard !scheduled.contains(where: { $0.strike != nil }) else { return nil }
        let waiting = Set(new.stack.map(\.id))
        let countered = Set(BoardFXMomentReader.countered(from: old, to: new))
        let resolved = old.stack.filter { !waiting.contains($0.id) && !$0.isAbility && !countered.contains($0.id) }
        // Two spells gone at once: nobody can say which did what.
        guard resolved.count == 1, let spell = resolved.first else { return nil }
        for color in spell.colors {
            guard let kind = BoardFXShow.Kind(color: color) else { continue }
            let deeds = deeds(of: kind, by: spell, old: old, new: new, scheduled)
            guard !deeds.isEmpty, spell.manaValue >= manaValue || Set(deeds.map(\.target.id)).count >= several, let first = deeds.map(\.at).min() else { continue }
            let marks = deeds.sorted { $0.at < $1.at }.prefix(8).map { BoardFXShow.Mark(target: $0.target, at: $0.at - first) }
            let base = scheduled.map(\.delay).min() ?? 0
            return begin(BoardFXShow(kind: kind, marks: marks, source: spell.id, controllerID: spell.controllerID), deed: first, from: base)
        }
        return nil
    }

    /// What the spell did that is its colour's, and when each shows.
    private static func deeds(of kind: BoardFXShow.Kind, by spell: BoardFXState.StackItem, old: BoardFXState, new: BoardFXState, _ scheduled: [ScheduledBoardFX]) -> [BoardFXShow.Mark] {
        func left(_ zones: Set<BoardFXZone?>) -> [BoardFXShow.Mark] {
            scheduled.compactMap { fx in
                guard case let .leftBattlefield(id, _, zone, _) = fx.event, zones.contains(zone) else { return nil }
                return .init(target: .card(id), at: fx.delay)
            }
        }
        switch kind {
        case .white: return left([.exile])
        case .blue: return left([.hand, .library])
        case .black:
            let gone = left([.graveyard, nil]).filter { old.cards[$0.target.id]?.isCreature == true }
            return gone.count >= 2 ? gone : []
        case .red:
            var burnt = left([.graveyard, nil])
            for fx in scheduled {
                switch fx.event {
                case let .damageMarked(id, _) where !burnt.contains(where: { $0.target.id == id }): burnt.append(.init(target: .card(id), at: fx.delay))
                case let .lifeChanged(player, delta) where delta < 0 && player != spell.controllerID: burnt.append(.init(target: .player(player), at: fx.delay))
                default: break
                }
            }
            return burnt
        case .green:
            let lands = scheduled.compactMap { fx -> BoardFXShow.Mark? in
                guard case let .enteredBattlefield(id, player, _, _, _) = fx.event, player == spell.controllerID, new.cards[id]?.isLand == true else { return nil }
                return .init(target: .card(id), at: fx.landing)
            }
            if !lands.isEmpty { return lands }
            var grown: [BoardFXShow.Mark] = [], much = 0
            for fx in scheduled {
                let gain: Int, id: String
                switch fx.event {
                case let .statsChanged(card, power, _): (id, gain) = (card, power)
                case let .countersChanged(card, .plusOne, delta): (id, gain) = (card, delta)
                default: continue
                }
                guard gain > 0 else { continue }
                much += gain
                if !grown.contains(where: { $0.target.id == id }) { grown.append(.init(target: .card(id), at: fx.delay)) }
            }
            return much >= growth ? grown : []
        default: return []
        }
    }

    /// Full the first time a card does it, short after that or when shows come fast, and never two at once.
    static func admit(_ found: (show: BoardFXShow, at: TimeInterval), name: String, now: Date, speed: GameSpeed, memory: inout BoardFXShowMemory) -> (show: BoardFXShow, at: TimeInterval)? {
        var show = found.show
        let start = now.addingTimeInterval(found.at)
        if show.kind != .finale {
            if let last = memory.last {
                guard start >= last.end else { return nil }
                if start.timeIntervalSince(last.start) < BoardFXShow.apart { show.short = true }
            }
            let key = "\(show.kind.key)|\(name)"
            if memory.seen.contains(key) || speed == .fast { show.short = true }
            memory.seen.insert(key)
        }
        // The short form starts nearer its deed, which stays where it is.
        let late = show.short ? max(0, show.deed - BoardFXShow.shortLead) : 0
        show.deed -= late
        memory.last = (start, start.addingTimeInterval(late + show.length))
        return (show, found.at + late)
    }
}

extension BoardFXShow.Kind {
    init?(color: String) {
        switch color {
        case "W": self = .white
        case "U": self = .blue
        case "B": self = .black
        case "R": self = .red
        case "G": self = .green
        default: return nil
        }
    }

    var key: String { if case .commander = self { return "commander" }; return "\(self)" }
}
