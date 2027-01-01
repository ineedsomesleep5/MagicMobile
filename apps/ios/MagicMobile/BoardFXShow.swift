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
        /// A creature of seven power or more lands.
        case giant
        /// Most of a table goes at once.
        case wipe
        /// Four or more tokens come at once.
        case swarm
        /// Three or more lands come at once, or ten mana is in the pool.
        case ramp
        case walker
        /// The same player's turn again.
        case extraTurn

        var isColour: Bool { [.white, .blue, .black, .red, .green].contains(self) }
    }

    /// What it happens to, and how long after the deed.
    struct Mark: Equatable {
        let target: BoardFXStrikeTarget
        var at: TimeInterval = 0
        /// The mana a land stands for, "W" to "G".
        var color: String? = nil
    }

    let kind: Kind
    let marks: [Mark]
    /// The object on the stack or the card it comes from, and whose it is.
    let source: String
    var controllerID: String? = nil
    /// The light it has, where that is the card's and not the scene's.
    var tint: BoardFXTint? = nil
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
        case .white, .blue, .black, .red, .green: return (short ? 0.35 : 0.75) + last
        case .commander: return short ? 0.6 : 1.4
        case .arrival: return 0.45
        case .crush: return 0.55
        case .finale: return Self.finale
        case .giant: return short ? 0.25 : 0.45
        case .wipe: return 0.5 + last
        case .swarm: return (short ? 0.25 : 0.4) + last
        case .ramp: return 0.8 + last
        case .walker: return short ? 0.25 : 0.65
        case .extraTurn: return 1
        }
    }
    private var last: TimeInterval { marks.map(\.at).max() ?? 0 }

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
        case .crush, .walker: depth = 0.5
        case .wipe, .extraTurn: depth = 0.45
        case .giant, .swarm, .ramp: depth = 0.35
        }
        let whole = deed + tail
        return depth * (short ? 0.7 : 1) * Self.smooth(t / 0.2) * Self.smooth((whole - t) / 0.25) * presence(at: t)
    }

    /// The cards it is about stay lit. What a whirl or a wipe takes goes with the table.
    var lights: Bool { kind != .blue && kind != .wipe }

    /// The camera's most: how near the board comes. 1 stays where it is.
    var nearest: Double {
        guard !short else { return 1 }
        switch kind {
        case .commander, .crush: return 1.12
        case .finale: return 1.2
        case .red: return 1.07
        case .green, .white, .blue, .walker, .giant: return 1.05
        case .black: return 1.04
        case .arrival, .wipe, .swarm, .ramp, .extraTurn: return 1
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
        case .crush: return deed + BoardFXForce.crushing.stop
        case .arrival, .giant: return deed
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

    /// A flash in the look's own warm light over the whole table, never white and one a scene: 0 to `brightest`.
    static let brightest = 0.55
    func flash(at t: TimeInterval) -> Double {
        guard !short, cut == nil else { return 0 }
        let since: TimeInterval
        switch kind {
        case .arrival, .giant: since = t - deed
        case .walker: since = t - deed + 0.15
        case .extraTurn: since = t - 0.55
        default: return 0
        }
        return Self.flash(since)
    }
    /// Up at once, gone in 0.3 s.
    static func flash(_ t: TimeInterval) -> Double { t > 0 && t < 0.3 ? brightest * min(1, t / 0.034) * pow(1 - t / 0.3, 2) : 0 }

    /// How much of a scene's picture there is: in with the deed, out with the scene.
    func colour(at t: TimeInterval) -> Double {
        guard t > 0, t < length else { return 0 }
        return Self.smooth((deed + tail - t) / (kind.isColour && !short ? 0.3 : 0.16)) * presence(at: t)
    }

    static func smooth(_ t: Double) -> Double { let u = min(max(t, 0), 1); return u * u * (3 - 2 * u) }

    // MARK: The name

    /// A commander's name as it is written up: what stands before the comma, and the rest under it.
    static func title(_ name: String) -> (name: String, epithet: String) {
        let parts = name.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        return (parts.first ?? name, parts.count > 1 ? parts[1] : "")
    }

    /// Where the middle of something `wide` stands so that it keeps `edge` points from both sides of a page `width` wide, while the board lies
    /// still and while it has come `nearest` about `focus`.
    static func steady(_ middle: CGFloat, wide: CGFloat, width: CGFloat, focus: CGFloat, nearest: CGFloat, edge: CGFloat = 20) -> CGFloat {
        let low = focus + (edge - focus) / nearest + wide / 2, high = focus + (width - edge - focus) / nearest - wide / 2
        return low > high ? (low + high) / 2 : min(max(middle, low), high)
    }

    /// Where a commander's name stands: under its card, which an opponent's spell shows larger and lower at first (arenaStack), or with the
    /// phone on its side in the middle of the table, left of the card. Never over the card, a portrait or a player's name.
    static func nameSpot(screen: CGSize, stack: CGPoint, card: CGSize, theirs: Bool, tall: CGFloat) -> CGPoint {
        guard screen.width <= screen.height else { return CGPoint(x: screen.width * 0.354, y: screen.height * 0.475) }
        return CGPoint(x: screen.width / 2, y: stack.y + card.height * (theirs ? 0.74 : 0.5) + tall * 0.44)
    }
    static func nameWidth(screen: CGSize) -> CGFloat { screen.width > screen.height ? screen.width * 0.53 : screen.width - 40 }
    /// The lowest a name's second line may end: over the phase and the buttons.
    static func nameFloor(screen: CGSize) -> CGFloat { screen.height * (screen.width > screen.height ? 0.8 : 0.43) }

    /// When a name's first letter sets out, and how much faster than off the board its letters come so that all of them stand by 0.95 s.
    static let nameLead: TimeInterval = 0.1
    static func pace(_ stands: TimeInterval) -> Double { max(1, stands / (0.95 - nameLead)) }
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
    static let giant = 7, tokens = 4, lands = 3, mana = 10
    /// How many a colour's picture is drawn for. More than that go as one wave.
    static let pictures = 6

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
        if let was = old.table.turn, was > 0, new.table.turn == was + 1, let player = new.table.active, player == old.table.active {
            return (BoardFXShow(kind: .extraTurn, marks: [], source: player, controllerID: player), 0)
        }
        let scene = colour(old, new, scheduled), wave = wipe(old, new, scheduled)
        // The smoke takes any number of them.
        if let wave, wave.0.marks.count > pictures, scene?.0.kind != .black { return wave }
        return scene ?? landing(new, scheduled) ?? wave ?? crowd(old, new, scheduled) ?? ramp(old, new, scheduled)
    }

    // MARK: What comes and goes at once

    /// The spell that is gone from the stack, if it is one alone.
    private static func resolved(_ old: BoardFXState, _ new: BoardFXState) -> BoardFXState.StackItem? {
        let waiting = Set(new.stack.map(\.id)), gone = old.stack.filter { !waiting.contains($0.id) }
        return gone.count == 1 ? gone[0] : nil
    }

    private static func landing(_ new: BoardFXState, _ scheduled: [ScheduledBoardFX]) -> (BoardFXShow, TimeInterval)? {
        let came = scheduled.compactMap { fx -> (fx: ScheduledBoardFX, card: BoardFXState.Card)? in
            guard case let .enteredBattlefield(id, _, _, _, _) = fx.event, let card = new.cards[id] else { return nil }
            return (fx, card)
        }
        func show(_ kind: BoardFXShow.Kind, _ one: (fx: ScheduledBoardFX, card: BoardFXState.Card)) -> (BoardFXShow, TimeInterval) {
            begin(BoardFXShow(kind: kind, marks: [.init(target: .card(one.card.id))], source: one.card.id, controllerID: one.card.playerID, tint: one.card.tint), deed: one.fx.landing, from: 0)
        }
        if let walker = came.first(where: { $0.card.isPlaneswalker }) { return show(.walker, walker) }
        guard let largest = came.filter({ $0.card.isCreature }).max(by: { ($0.card.power ?? 0) < ($1.card.power ?? 0) }), (largest.card.power ?? 0) >= giant else { return nil }
        return show(.giant, largest)
    }

    private static func wipe(_ old: BoardFXState, _ new: BoardFXState, _ scheduled: [ScheduledBoardFX]) -> (BoardFXShow, TimeInterval)? {
        // What falls in a fight falls one by one.
        guard !scheduled.contains(where: { $0.strike != nil }) else { return nil }
        let leaving = scheduled.filter { if case .leftBattlefield = $0.event { return true }; return false }.sorted { $0.delay < $1.delay }
        guard leaving.count >= BoardFXScheduler.sweepMinimum, let first = leaving.first else { return nil }
        let by = resolved(old, new)
        return begin(BoardFXShow(kind: .wipe, marks: leaving.map { .init(target: .card($0.event.subjectID), at: $0.delay - first.delay) }, source: by?.id ?? first.event.subjectID,
                                 controllerID: by?.controllerID, tint: by?.tint), deed: first.delay, from: 0)
    }

    private static func crowd(_ old: BoardFXState, _ new: BoardFXState, _ scheduled: [ScheduledBoardFX]) -> (BoardFXShow, TimeInterval)? {
        let came = arrivals(new, scheduled) { $0.isToken }
        guard let (player, marks, first) = came, marks.count >= tokens, case let .card(id) = marks[0].target else { return nil }
        // Who made them: what has just left the stack, else whatever is on it.
        return begin(BoardFXShow(kind: .swarm, marks: marks.filter { $0.at <= 0.35 }, source: resolved(old, new)?.id ?? id, controllerID: player, tint: new.cards[id]?.tint), deed: first, from: 0)
    }

    private static func ramp(_ old: BoardFXState, _ new: BoardFXState, _ scheduled: [ScheduledBoardFX]) -> (BoardFXShow, TimeInterval)? {
        if let (player, marks, first) = arrivals(new, scheduled, where: { $0.isLand }), marks.count >= lands, case let .card(id) = marks[0].target {
            return (BoardFXShow(kind: .ramp, marks: marks.filter { $0.at <= 0.35 }, source: resolved(old, new)?.id ?? id, controllerID: player), first)
        }
        for player in new.table.mana.keys.sorted() {
            guard new.table.mana[player, default: [:]].values.reduce(0, +) >= mana, old.table.mana[player, default: [:]].values.reduce(0, +) < mana else { continue }
            let marks = new.cards.values.filter { $0.zone == .battlefield && $0.playerID == player && $0.isLand && $0.tapped }.sorted { ($0.place, $0.id) < ($1.place, $1.id) }
                .prefix(8).enumerated().map { BoardFXShow.Mark(target: .card($0.element.id), at: Double($0.offset) * 0.03, color: $0.element.landColors.first) }
            return marks.isEmpty ? nil : (BoardFXShow(kind: .ramp, marks: marks, source: "mana", controllerID: player), 0)
        }
        return nil
    }

    /// What came to one player at once, in order, and when the first of it lands.
    private static func arrivals(_ new: BoardFXState, _ scheduled: [ScheduledBoardFX], where wanted: (BoardFXState.Card) -> Bool) -> (player: String, marks: [BoardFXShow.Mark], first: TimeInterval)? {
        var came: [String: [(card: BoardFXState.Card, at: TimeInterval)]] = [:]
        for fx in scheduled {
            if case let .enteredBattlefield(id, player, _, _, _) = fx.event, let card = new.cards[id], wanted(card) { came[player, default: []].append((card, fx.landing)) }
        }
        guard let most = came.max(by: { ($0.value.count, $1.key) < ($1.value.count, $0.key) }), let first = most.value.map(\.at).min() else { return nil }
        return (most.key, most.value.sorted { $0.at < $1.at }.map { .init(target: .card($0.card.id), at: $0.at - first, color: $0.card.landColors.first) }, first)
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
            // More lands are no news.
            if show.kind == .ramp, show.short { return nil }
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
