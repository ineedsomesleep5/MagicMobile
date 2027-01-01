import AVFoundation
import SwiftUI
import UIKit

// Board FX renderer. One Canvas draws every active effect as a pure function of
// elapsed time, with card flights layered above it: no per-particle state, no
// work while idle, and no hit testing. Event derivation lives in BoardEventTimeline.swift.

#if DEBUG
/// Visual QA: `MAGICMOBILE_BOARD_FX_FREEZE=<seconds>` holds every effect batch at that
/// moment and never prunes it, so a design preview can be screenshotted mid-effect.
enum BoardFXPreviewFreeze {
    static let seconds: TimeInterval? = ProcessInfo.processInfo.environment["MAGICMOBILE_BOARD_FX_FREEZE"].flatMap(TimeInterval.init)
}
#endif

/// Board positions in the overlay's coordinate space.
struct BoardFXAnchors {
    var viewerID: String
    var viewerPoint: CGPoint
    var opponentPoint: CGPoint
    var stackPoint: CGPoint
    /// Where the viewer's hand sits and where an opponent's hidden hand is implied.
    var viewerHandPoint: CGPoint
    var opponentHandPoint: CGPoint
    /// Player names, for the ribbon under an opponent's spell.
    var playerLabels: [String: String] = [:]
    /// Where each player's library lies, on boards that show it (Arena); elsewhere cards are drawn from the portrait.
    var libraries: [String: CGPoint] = [:]
    /// Each shown player's piles, where they lie, and where their floating mana shows (Arena board).
    var piles: [String: [BoardFXZone: CGRect]] = [:]
    var mana: [String: CGPoint] = [:]
    /// The portraits themselves, where the board knows them.
    var seats: [String: CGRect] = [:]
    var stackSize = CGSize(width: 100, height: 140)
    var screen = CGSize.zero

    /// Where a card of this zone is, and how large. Nil for a player the board doesn't show now.
    func spot(_ playerID: String, _ zone: BoardFXZone) -> (center: CGPoint, size: CGSize)? {
        guard let own = piles[playerID] else { return nil }
        switch zone {
        case .stack: return (stackPoint, stackSize)
        case .hand: return (handPoint(playerID), CGSize(width: playerID == viewerID ? 88 : 36, height: playerID == viewerID ? 123 : 50))
        case .command: return (playerPoint(playerID), CGSize(width: 30, height: 42))
        case .battlefield: return nil
        case .library, .graveyard, .exile: return own[zone].map { (CGPoint(x: $0.midX, y: $0.midY), $0.size) }
        }
    }

    func libraryPoint(_ playerID: String) -> CGPoint { libraries[playerID] ?? playerPoint(playerID) }
    func label(_ playerID: String?) -> String? { playerID.flatMap { playerLabels[$0] } }
    func playerPoint(_ playerID: String) -> CGPoint { playerID == viewerID ? viewerPoint : opponentPoint }
    func handPoint(_ playerID: String?) -> CGPoint { playerID == viewerID ? viewerHandPoint : opponentHandPoint }
}

struct BoardFXOverlay: View {
    let effects: [ActiveBoardFX]
    let subjects: [String: ZoneCard]
    /// Rendered card rectangles in this overlay's coordinate space.
    let cardBounds: [String: CGRect]
    let anchors: BoardFXAnchors
    let clock: BoardFXClock
    let prune: () -> Void
    /// Walnut Tavern: names under showcased cards are engraved brass plates.
    var tavern = false
    /// The Arena board keeps the stack's top card on the table, so a spell lands there with a flare of light instead of
    /// a centre showcase, and a permanent arrives straight from that card. A commander keeps its whole moment.
    var arena = false
    /// The objects on the stack now: a spell the Arena board never saw there (cast and resolved between two snapshots)
    /// is shown at the stack card's place for its reveal instead.
    var arenaStackIDs: Set<String> = []
    /// What the tiles and portraits do meanwhile, so a card that is leaving moves with the hit it took.
    var motion = BoardFXCardMotion()
    /// For a card inside a pile, the pile's cards: one of them has a place on the board.
    var piles: [String: [String]] = [:]
    var places = BoardFXPlaces()
    /// A full-screen scene begins, and what it is about: the board moves its camera there.
    var showBegins: (ActiveBoardFX, BoardFXShow, CGPoint) -> Void = { _, _, _ in }
    /// The look's cards and outlines (docs/MOTION.md). With one, the shared stage draws every effect; without (Hearth),
    /// this view's own painting does.
    @Environment(\.boardFXSurface) private var surface

    /// Cards that just left the battlefield no longer report bounds; keep their last rectangle.
    @State private var lastKnownBounds: [String: CGRect] = [:]
    /// Where each card sat before its latest move, and when it moved: a stolen card is taken from there.
    @State private var movedFrom: [String: (rect: CGRect, at: Date)] = [:]
    /// Where each steal (by effect) took its card from, fixed when the steal begins.
    @State private var pullOrigins: [Int: CGRect] = [:]
    /// Half the frame rate while the phone is hot (DeviceHeat).
    @ObservedObject private var heat = DeviceHeat.shared

    var body: some View {
        Group {
            if effects.isEmpty {
                Color.clear.accessibilityHidden(true)
            } else {
                // 60 fps is smooth for card flights; ProMotion's 120 doubled the work of every flying card for no visible gain.
                // While the phone is hot, 30.
                TimelineView(.animation(minimumInterval: heat.effectsFrameInterval)) { timeline in
                    let now = BoardFXTime.slowdown == 1 ? timeline.date : BoardFXTime.now
                    let _ = clock.observe(effects, at: now)
                    if let surface {
                        BoardFXStage(effects: effects, subjects: subjects, motion: motion, anchors: anchors, clock: clock, surface: surface, now: now,
                                     stackEmpty: arenaStackIDs.isEmpty, pullOrigins: pullOrigins, still: places.still?.picture, rect: rect)
                    } else {
                    ZStack {
                        Canvas { context, size in
                            for effect in effects {
                                guard let p = progress(effect, now: now) else { continue }
                                let elapsed = p * effect.scheduled.duration
                                draw(effect.scheduled, progress: p, elapsed: elapsed, size: size, in: &context)
                            }
                        }
                        ForEach(flights) { flight in
                            if let p = progress(flight.effect, now: now), let placement = flight.placement(progress: p) {
                                Group {
                                    if placement.fullCard {
                                        CardTile(card: flight.card, selected: false, zoneName: "Effect",
                                                 width: placement.size.width, height: placement.size.height, ignoreTappedRotation: true)
                                    } else {
                                        // Same frame as the battlefield tile, so take-off and landing are seamless.
                                        ArenaBattlefieldCard(card: flight.card, zoneName: "Effect",
                                                             width: placement.size.width, height: placement.size.height)
                                    }
                                }
                                    .modifier(BoardFXShading(shading: flight.shading(progress: p), size: placement.size))
                                    .shadow(color: .black.opacity(0.55), radius: 10 + 8 * placement.lift, y: 6 + 10 * placement.lift)
                                    .scaleEffect(placement.scale)
                                    .rotationEffect(.degrees(placement.rotation))
                                    .opacity(placement.opacity)
                                    .position(placement.center)
                            }
                        }
                    }
                    }
                }
                .task(id: effects.last?.id) {
                    #if DEBUG
                    // A frozen preview keeps its effects on screen.
                    if BoardFXPreviewFreeze.seconds != nil { return }
                    #endif
                    // Wait for the last effect's end on the frame clock; batches not yet
                    // drawn count from now.
                    while !Task.isCancelled {
                        let now = BoardFXTime.now
                        let end = effects.map { effect in
                            (clock.origin(for: effect.start) ?? now).addingTimeInterval(effect.scheduled.end + effect.scheduled.aftermath)
                        }.max() ?? now
                        let wait = end.timeIntervalSince(now) + 0.05
                        if wait <= 0.05 && effects.allSatisfy({ clock.origin(for: $0.start) != nil }) { break }
                        try? await BoardFXTime.sleep(max(wait, 0.05))
                    }
                    guard !Task.isCancelled else { return }
                    prune()
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task { if let surface { await BoardFXStage.warmUp(scenes: surface.strength > 0) } }
        .onAppear { lastKnownBounds = cardBounds }
        .onChange(of: cardBounds) { old, bounds in
            let now = BoardFXTime.now
            for (id, rect) in bounds { if let before = old[id], before != rect { movedFrom[id] = (before, now) } }
            if movedFrom.count > 400 { movedFrom = [:] }
            lastKnownBounds.merge(bounds, uniquingKeysWith: { _, new in new })
            if lastKnownBounds.count > 400 { lastKnownBounds = bounds }
        }
        .onChange(of: effects.map(\.id)) { old, ids in
            if let surface, surface.strength > 0, let effect = effects.last, !old.contains(effect.id), case let .moment(.show(show)) = effect.scheduled.event, effect.scheduled.usesMotion {
                let places = show.marks.compactMap { point($0.target) }, count = CGFloat(max(1, places.count))
                showBegins(effect, show, places.isEmpty ? anchors.stackPoint : CGPoint(x: places.map(\.x).reduce(0, +) / count, y: places.map(\.y).reduce(0, +) / count))
            }
            // The board may move the stolen card before or after the steal arrives: a move in the last moment is
            // the one the steal made, otherwise the card has not moved yet.
            let now = BoardFXTime.now
            for effect in effects where pullOrigins[effect.id] == nil {
                let cardID: String
                switch effect.scheduled.event {
                case let .controlChanged(id, _, _), let .moment(.attached(id, _, _, true)): cardID = id
                default: continue
                }
                if let moved = movedFrom[cardID], now.timeIntervalSince(moved.at) < 0.6 {
                    pullOrigins[effect.id] = moved.rect
                } else if let rect = lastKnownBounds[cardID] {
                    pullOrigins[effect.id] = rect
                }
            }
            pullOrigins = pullOrigins.filter { ids.contains($0.key) }
        }
    }

    /// A card that has slid out of its row acts from the edge of the screen it is behind (Arena board; its row brings the first
    /// one in by itself).
    private func rect(_ cardID: String) -> CGRect? {
        guard let rect = place(cardID) else { return nil }
        guard arena, anchors.screen.width > rect.width, rect.midX < 0 || rect.midX > anchors.screen.width else { return rect }
        return rect.offsetBy(dx: min(max(rect.midX, 0), anchors.screen.width) - rect.midX, dy: 0)
    }

    private func place(_ cardID: String) -> CGRect? {
        if let own = cardBounds[cardID] ?? lastKnownBounds[cardID] { return own }
        guard let mates = piles[cardID] else { return nil }
        return mates.lazy.compactMap { cardBounds[$0] }.first ?? mates.lazy.compactMap { lastKnownBounds[$0] }.first
    }

    /// An opponent's name over the ribbon, so a glance says whose spell it is; nothing for yours.
    private func casterCaption(_ playerID: String?) -> String? {
        guard let playerID, playerID != anchors.viewerID else { return nil }
        return anchors.label(playerID)?.uppercased()
    }

    private func point(_ target: BoardFXStrikeTarget) -> CGPoint? {
        switch target {
        case let .card(id): return rect(id).map { CGPoint(x: $0.midX, y: $0.midY) }
        case let .player(id): return anchors.playerPoint(id)
        case let .library(id): return anchors.libraryPoint(id)
        }
    }

    private func progress(_ effect: ActiveBoardFX, now: Date) -> Double? {
        guard let origin = clock.origin(for: effect.start) else { return nil }
        var sinceStart = now.timeIntervalSince(origin)
        #if DEBUG
        if let freeze = BoardFXPreviewFreeze.seconds { sinceStart = min(sinceStart, freeze) }
        #endif
        let elapsed = sinceStart - effect.scheduled.delay
        guard elapsed >= 0, elapsed <= effect.scheduled.duration else { return nil }
        return elapsed / effect.scheduled.duration
    }

    private var flights: [BoardFXFlight] {
        effects.compactMap { effect in
            let fx = effect.scheduled
            guard fx.usesMotion, let card = subjects[fx.event.subjectID] else { return nil }
            switch fx.event {
            case let .enteredBattlefield(id, playerID, source, _, entrance):
                guard let target = rect(id) else { return nil }
                let origin = source == .stack ? anchors.stackPoint : anchors.handPoint(playerID)
                let kind: BoardFXFlight.Kind = entrance == .plain || arena
                    ? .arrive(from: origin, to: target)
                    : .showcaseArrive(from: origin, center: anchors.stackPoint, to: target, commander: entrance == .commander)
                return BoardFXFlight(effect: effect, card: card, kind: kind, tavern: tavern)
            case let .leftBattlefield(id, playerID, destination, _):
                guard let origin = rect(id) else { return nil }
                let target = destination == .hand ? anchors.handPoint(playerID) : anchors.playerPoint(playerID)
                return BoardFXFlight(effect: effect, card: card, kind: .depart(from: origin, to: target, destination: destination))
            case let .spellCast(stackID, _, controllerID, _, weight):
                // The Arena board's stack card carries every spell, commanders too (gold rim and crown); one that never
                // reached the board's stack still shows there while it's revealed.
                if arena {
                    // Only with nothing on the stack: a spell that resolved while the next one is shown stays gone.
                    guard weight != .ability, arenaStackIDs.isEmpty, !arenaStackIDs.contains(stackID) else { return nil }
                    return BoardFXFlight(effect: effect, card: card, kind: .cast(from: anchors.stackPoint, to: anchors.stackPoint, weight: weight),
                                         tavern: tavern)
                }
                // On the tavern table a commander rises out of its owner's medallion.
                let origin = tavern && weight == .commander ? anchors.playerPoint(controllerID ?? anchors.viewerID) : anchors.handPoint(controllerID)
                return BoardFXFlight(effect: effect, card: card,
                                     kind: .cast(from: origin, to: anchors.stackPoint, weight: weight), tavern: tavern)
            case let .combatStrike(id, target, _, _):
                guard let origin = rect(id), let hit = point(target) else { return nil }
                return BoardFXFlight(effect: effect, card: card, kind: .strike(from: origin, to: hit))
            case let .controlChanged(id, _, _):
                guard let target = rect(id) else { return nil }
                return BoardFXFlight(effect: effect, card: card, kind: .pulled(from: pullOrigins[effect.id] ?? target, to: target))
            default:
                return nil
            }
        }
    }

    private func draw(_ fx: ScheduledBoardFX, progress p: Double, elapsed: Double, size: CGSize,
                      in context: inout GraphicsContext) {
        let motion = fx.usesMotion
        switch fx.event {
        case .spellCast where arena:
            // The Arena stack card plays its own landing (ArenaStackCard: a bloom behind it, a shine, a few motes), so
            // nothing is painted over it here (Caleb, 2026-10-21: the light rays didn't look like the reference).
            return
        case let .spellCast(stackID, name, controllerID, tint, weight) where tavern && weight == .commander:
            // The tavern commander (storyboard): the table dims, the medallion flares, embers
            // follow the commander up to the middle, firelight holds it and a ribbon names it.
            let center = anchors.stackPoint
            let showcase = BoardFXFlight.showcaseSize(.commander, tavern: true)
            let origin = anchors.playerPoint(controllerID ?? anchors.viewerID)
            BoardFXPainter.tableDim(size, fade: BoardFXPainter.window(p, fadeIn: 0.1, fadeOut: 0.85), in: &context)
            BoardFXPainter.fireRing(at: origin, radius: 34, progress: min(1, elapsed / 1.2), elapsed: elapsed, seed: fx.id, in: &context)
            if motion {
                BoardFXPainter.emberStream(from: origin, to: center, progress: elapsed / 0.5, seed: fx.id, in: &context)
                let hold = CGRect(x: center.x - showcase.width / 2, y: center.y - showcase.height / 2,
                                  width: showcase.width, height: showcase.height)
                BoardFXPainter.fireHalo(around: hold, elapsed: elapsed, fade: BoardFXPainter.window(p, fadeIn: 0.15, fadeOut: 0.85),
                                        seed: fx.id, in: &context)
            }
            let title = BoardFXBannerPlan.title(name: name, isAbility: false, sourceName: subjects[stackID]?.card.name)
            BoardFXPainter.ribbonBanner(title, subtitle: "COMMANDER", at: CGPoint(x: center.x, y: center.y + showcase.height / 2 + 48),
                                        width: max(showcase.width * 1.45, 230), progress: p, in: &context)
        case let .spellCast(stackID, name, controllerID, tint, weight) where tavern:
            // Every other spell on the tavern table (Caleb, 2026-10-03): a lighter sibling of
            // the commander's moment. The table dims a little, the framed card hangs in light of
            // its own colour, and a ribbon names it, with the caster on an opponent's ribbon.
            let center = anchors.stackPoint
            let showcase = BoardFXFlight.showcaseSize(weight, tavern: true)
            let hold = CGRect(x: center.x - showcase.width / 2, y: center.y - showcase.height / 2,
                              width: showcase.width, height: showcase.height)
            let fade = BoardFXPainter.window(p, fadeIn: 0.12, fadeOut: 0.85)
            if weight != .ability {
                BoardFXPainter.tableDim(size, fade: fade, strength: weight == .big ? 0.75 : 0.55, in: &context)
            }
            if motion {
                BoardFXPainter.spellHalo(tint.color, around: hold, elapsed: elapsed, fade: fade, seed: fx.id,
                                         strength: weight == .big ? 1.25 : (weight == .ability ? 0.55 : 1), in: &context)
            }
            let title = BoardFXBannerPlan.title(name: name, isAbility: weight == .ability, sourceName: subjects[stackID]?.card.name)
            let bannerY = motion ? showcase.height / 2 + (weight == .ability ? 30 : 44) : BoardFXBannerPlan.reducedOffset
            BoardFXPainter.banner(title, subtitle: casterCaption(controllerID), at: CGPoint(x: center.x, y: center.y + bannerY),
                                  color: tint.color, progress: p, tavern: true, in: &context)
        case let .spellCast(stackID, name, _, tint, weight):
            let center = anchors.stackPoint
            let showcase = BoardFXFlight.castSize(weight)
            if weight == .big || weight == .commander {
                BoardFXPainter.screenFlash(size, color: weight == .commander ? BoardFXPainter.gold : tint.color,
                                           progress: elapsed / 0.6, in: &context)
                if motion {
                    BoardFXPainter.rays(at: center, color: weight == .commander ? BoardFXPainter.gold : tint.color,
                                        radius: showcase.height * 1.3, progress: p, elapsed: elapsed, in: &context)
                }
            }
            BoardFXPainter.runeBurst(at: center, color: tint.color, progress: min(1, elapsed / 1.1), seed: fx.id,
                                     motion: motion, in: &context)
            if motion && weight != .ability {
                let hold = CGRect(x: center.x - showcase.width / 2, y: center.y - showcase.height / 2,
                                  width: showcase.width, height: showcase.height)
                BoardFXPainter.elemental(tint, around: hold, elapsed: elapsed, fade: BoardFXPainter.window(p, fadeIn: 0.12, fadeOut: 0.85),
                                         seed: fx.id, in: &context)
            }
            // Below the showcased card for abilities too (the card covered it at +54).
            let bannerY = center.y + BoardFXBannerPlan.offset(showcaseHeight: showcase.height, motion: motion)
            let title = BoardFXBannerPlan.title(name: name, isAbility: weight == .ability, sourceName: subjects[stackID]?.card.name)
            BoardFXPainter.banner(title, subtitle: weight == .commander ? "COMMANDER" : nil,
                                  at: CGPoint(x: center.x, y: bannerY), color: weight == .commander ? BoardFXPainter.gold : tint.color,
                                  progress: p, tavern: tavern, in: &context)
        case let .enteredBattlefield(cardID, playerID, _, tint, entrance):
            guard let rect = rect(cardID) else { return }
            // With a flight, the glow is the landing; without one it plays immediately.
            let flying = motion && subjects[cardID] != nil
            let landing = flying ? BoardFXScheduler.landingFraction(entrance) : 0
            if flying && entrance != .plain && p < landing && !arena {
                let center = anchors.stackPoint
                let showcase = BoardFXFlight.castSize(entrance == .commander ? .commander : .spell)
                let hold = CGRect(x: center.x - showcase.width / 2, y: center.y - showcase.height / 2,
                                  width: showcase.width, height: showcase.height)
                let fade = BoardFXPainter.window(p / landing, fadeIn: 0.15, fadeOut: 0.75)
                if entrance == .commander && tavern {
                    let framed = BoardFXFlight.showcaseSize(.commander, tavern: true)
                    let held = CGRect(x: center.x - framed.width / 2, y: center.y - framed.height / 2, width: framed.width, height: framed.height)
                    BoardFXPainter.tableDim(size, fade: fade, in: &context)
                    BoardFXPainter.fireHalo(around: held, elapsed: elapsed, fade: fade, seed: fx.id, in: &context)
                    if let name = subjects[cardID]?.card.name {
                        BoardFXPainter.ribbonBanner(name, subtitle: "COMMANDER", at: CGPoint(x: center.x, y: held.maxY + 48),
                                                    width: max(framed.width * 1.45, 230), progress: min(1, p / (landing * 0.85)), in: &context)
                    }
                    return
                }
                if tavern {
                    // A spell nobody saw on the stack gets the tavern spell moment as it lands.
                    let framed = BoardFXFlight.showcaseSize(.spell, tavern: true)
                    let held = CGRect(x: center.x - framed.width / 2, y: center.y - framed.height / 2, width: framed.width, height: framed.height)
                    BoardFXPainter.tableDim(size, fade: fade, strength: 0.55, in: &context)
                    BoardFXPainter.spellHalo(tint.color, around: held, elapsed: elapsed, fade: fade, seed: fx.id, strength: 1, in: &context)
                    if let name = subjects[cardID]?.card.name {
                        BoardFXPainter.banner(name, subtitle: casterCaption(playerID), at: CGPoint(x: center.x, y: held.maxY + 44),
                                              color: tint.color, progress: min(1, p / (landing * 0.8)), tavern: true, in: &context)
                    }
                    return
                }
                if entrance == .commander {
                    BoardFXPainter.screenFlash(size, color: BoardFXPainter.gold, progress: elapsed / 0.7, in: &context)
                    BoardFXPainter.rays(at: center, color: BoardFXPainter.gold, radius: showcase.height * 1.35,
                                        progress: p / landing, elapsed: elapsed, in: &context)
                }
                BoardFXPainter.elemental(tint, around: hold, elapsed: elapsed, fade: fade, seed: fx.id, in: &context)
                if let name = subjects[cardID]?.card.name {
                    BoardFXPainter.banner(name, subtitle: entrance == .commander ? "COMMANDER" : nil,
                                          at: CGPoint(x: center.x, y: center.y + showcase.height / 2 + 22),
                                          color: entrance == .commander ? BoardFXPainter.gold : tint.color,
                                          progress: min(1, p / (landing * 0.8)), tavern: tavern, in: &context)
                }
            }
            guard !flying || p >= landing else { return }
            let glow = flying ? (p - landing) / (1 - landing) : p
            // A tavern commander lands in a burst of ember dust on the leather.
            let color = entrance == .commander ? (tavern ? BoardFXPainter.ember : BoardFXPainter.gold) : tint.color
            BoardFXPainter.arrivalGlow(rect, color: color, progress: glow, motion: motion, tavern: tavern, in: &context)
            if motion && tavern && entrance == .commander {
                BoardFXPainter.sparks(from: rect, color: BoardFXPainter.emberLight, count: 26, progress: glow, seed: fx.id + 7,
                                      style: .burst, in: &context)
                BoardFXPainter.shockwave(at: CGPoint(x: rect.midX, y: rect.maxY - 6), color: BoardFXPainter.ember.opacity(0.6),
                                         maxRadius: 110, progress: min(1, glow * 1.3), in: &context)
            }
            if motion && subjects[cardID]?.card.isToken == true {
                // A token gathers out of motes of its colour.
                BoardFXPainter.gather(into: rect, color: color, count: 20, progress: glow, seed: fx.id &+ 3, in: &context)
            }
            if motion {
                BoardFXPainter.sparks(from: rect, color: color, count: entrance == .commander ? 34 : 16, progress: glow,
                                      seed: fx.id, style: .rise, in: &context)
                if entrance == .commander {
                    BoardFXPainter.shockwave(at: CGPoint(x: rect.midX, y: rect.midY), color: color, maxRadius: 150,
                                             progress: glow, in: &context)
                }
            }
        case let .leftBattlefield(cardID, _, destination, tint):
            guard let rect = rect(cardID) else { return }
            if destination == .exile {
                // Behind the cold burn: a pillar of light and the turning sigil (Path to Exile and friends).
                BoardFXPainter.exileMoment(on: rect, progress: p, motion: motion, elapsed: elapsed, seed: fx.id, in: &context)
            }
            if !(motion && subjects[cardID] != nil) {
                BoardFXPainter.departure(rect, color: tint.color, destination: destination, progress: p, motion: motion, tavern: tavern, in: &context)
            }
            if motion {
                let style: BoardFXPainter.SparkStyle = destination == .exile ? .rise : .fall
                let color = destination == .exile ? Color(red: 0.72, green: 0.9, blue: 1) : Color(red: 1, green: 0.45, blue: 0.16)
                BoardFXPainter.sparks(from: rect, color: color, count: 22, progress: p, seed: fx.id, style: style, in: &context)
            }
        case let .damageMarked(cardID, amount):
            guard let rect = rect(cardID) else { return }
            BoardFXPainter.flash(rect, color: .red, progress: p, in: &context)
            if motion { BoardFXPainter.sparks(from: rect, color: Color(red: 1, green: 0.3, blue: 0.2), count: 12, progress: p, seed: fx.id, style: .burst, in: &context) }
            BoardFXPainter.number("-\(amount)", at: CGPoint(x: rect.midX, y: rect.midY), color: Color(red: 1, green: 0.32, blue: 0.28), size: 26, progress: p, motion: motion, in: &context)
        case let .countersChanged(cardID, kind, delta):
            guard let rect = rect(cardID) else { return }
            BoardFXPainter.counterMoment(kind, delta: delta, on: rect, progress: p, motion: motion, seed: fx.id, in: &context)
        case let .statsChanged(cardID, power, toughness):
            guard let rect = rect(cardID) else { return }
            BoardFXPainter.statsMoment(power: power, toughness: toughness, on: rect, progress: p, motion: motion, in: &context)
        case let .phased(cardID, out):
            guard let rect = rect(cardID) else { return }
            BoardFXPainter.phaseMoment(out: out, on: rect, progress: p, motion: motion, seed: fx.id, in: &context)
        case let .transformed(cardID, _):
            guard let rect = rect(cardID) else { return }
            BoardFXPainter.transformMoment(on: rect, color: BoardFXPainter.gold, progress: p, motion: motion, seed: fx.id, in: &context)
        case let .controlChanged(cardID, _, taker):
            guard let rect = rect(cardID) else { return }
            let grab = motion ? pullOrigins[fx.id] ?? rect : rect
            BoardFXPainter.chainMoment(from: anchors.playerPoint(taker), grab: grab, to: rect, progress: p, motion: motion,
                                       seed: fx.id, in: &context)
        case let .attackDeclared(cardID, tint):
            guard let rect = rect(cardID) else { return }
            BoardFXPainter.arrivalGlow(rect, color: BoardFXPainter.attackRed, progress: p, motion: motion, tavern: tavern, in: &context)
            if motion {
                BoardFXPainter.sparks(from: rect, color: tint.color, count: 10, progress: p, seed: fx.id, style: .burst, in: &context)
                BoardFXPainter.slash(across: rect, color: BoardFXPainter.attackRed, progress: p, in: &context)
            }
        case let .blockDeclared(cardID, attackerID):
            guard let blocker = rect(cardID) else { return }
            BoardFXPainter.arrivalGlow(blocker, color: BoardFXPainter.blockSteel, progress: p, motion: motion, tavern: tavern, in: &context)
            if let attacker = rect(attackerID) {
                BoardFXPainter.link(from: blocker, to: attacker, color: BoardFXPainter.blockSteel, progress: p, in: &context)
            }
        case .firstStrikeBeat:
            // XMage's first-strike damage step: named while its strikes, damage and deaths play.
            BoardFXPainter.banner("First strike", at: anchors.stackPoint, color: BoardFXPainter.attackRed, progress: p, in: &context)
        case let .combatStrike(attackerID, target, tint, _):
            guard let origin = rect(attackerID), let hit = point(target) else { return }
            let impact = BoardFXScheduler.strikeImpactFraction
            if motion && p > 0.15 && p < impact + 0.05 {
                BoardFXPainter.trail(from: CGPoint(x: origin.midX, y: origin.midY), to: hit, color: tint.color,
                                     progress: (p - 0.15) / (impact - 0.15), in: &context)
            }
            if p >= impact {
                let q = (p - impact) / (1 - impact)
                let hitRect = CGRect(x: hit.x - 30, y: hit.y - 30, width: 60, height: 60)
                BoardFXPainter.shockwave(at: hit, color: BoardFXPainter.attackRed, maxRadius: motion ? 70 : 40, progress: q, in: &context)
                if motion { BoardFXPainter.sparks(from: hitRect, color: Color(red: 1, green: 0.75, blue: 0.35), count: 20, progress: q, seed: fx.id, style: .burst, in: &context) }
            }
        case let .lifeChanged(playerID, delta):
            let point = anchors.playerPoint(playerID)
            let color = delta < 0 ? Color(red: 1, green: 0.3, blue: 0.26) : Color(red: 0.45, green: 1, blue: 0.55)
            // Bigger swings read bigger.
            let size = min(64, 34 + CGFloat(abs(delta)) * 2.5)
            BoardFXPainter.number(delta < 0 ? "\(delta)" : "+\(delta)", at: point, color: color, size: size, progress: p, motion: motion, in: &context)
        // Only the shared stage draws these.
        case .abilityLine, .cardsDrawn, .tappedDown, .moment: return
        }
    }
}

extension BoardFXTint {
    var color: Color {
        switch self {
        case .white: return Color(red: 1, green: 0.95, blue: 0.78)
        case .blue: return Color(red: 0.36, green: 0.66, blue: 1)
        case .black: return Color(red: 0.72, green: 0.48, blue: 0.95)
        case .red: return Color(red: 1, green: 0.42, blue: 0.22)
        case .green: return Color(red: 0.42, green: 0.9, blue: 0.45)
        case .multicolor: return Color(red: 1, green: 0.8, blue: 0.32)
        case .colorless: return Color(red: 0.82, green: 0.84, blue: 0.9)
        }
    }
}

enum BoardFXPainter {
    enum SparkStyle { case rise, fall, burst }

    static let gold = Color(red: 1, green: 0.8, blue: 0.36)
    static let attackRed = Color(red: 1, green: 0.36, blue: 0.2)
    static let blockSteel = Color(red: 0.55, green: 0.78, blue: 1)

    static func easeOut(_ t: Double) -> Double { 1 - pow(1 - min(max(t, 0), 1), 3) }
    static func easeIn(_ t: Double) -> Double { pow(min(max(t, 0), 1), 2.2) }

    /// 0 → 1 → 0 envelope over progress with linear fades.
    static func window(_ p: Double, fadeIn: Double, fadeOut: Double) -> Double {
        if p < fadeIn { return max(0, p / fadeIn) }
        if p > fadeOut { return max(0, 1 - (p - fadeOut) / max(0.001, 1 - fadeOut)) }
        return 1
    }

    /// Deterministic 0..<1 noise so particles need no stored state.
    static func noise(_ seed: Int, _ index: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: seed &* 73_856_093 ^ index &* 19_349_663 ^ salt &* 83_492_791)
        x ^= x >> 33; x &*= 0xff51afd7ed558ccd; x ^= x >> 33; x &*= 0xc4ceb9fe1a85ec53; x ^= x >> 33
        return Double(x % 10_000) / 10_000
    }

    static func sparks(from rect: CGRect, color: Color, count: Int, progress p: Double, seed: Int,
                       style: SparkStyle, in context: inout GraphicsContext) {
        var layer = context
        layer.blendMode = .plusLighter
        let t = p * 0.9
        for i in 0..<count {
            let origin = CGPoint(x: rect.minX + rect.width * noise(seed, i, 1), y: rect.minY + rect.height * noise(seed, i, 2))
            let speed = 40 + 90 * noise(seed, i, 3)
            let angle: Double
            let gravity: Double
            switch style {
            case .rise: angle = -.pi / 2 + (noise(seed, i, 4) - 0.5) * 0.9; gravity = -30
            case .fall: angle = .pi / 2 + (noise(seed, i, 4) - 0.5) * 1.4; gravity = 120
            case .burst: angle = noise(seed, i, 4) * 2 * .pi; gravity = 60
            }
            let x = origin.x + cos(angle) * speed * t
            let y = origin.y + sin(angle) * speed * t + gravity * t * t
            let radius = (1.2 + 2.2 * noise(seed, i, 5)) * (1 - p * 0.6)
            layer.opacity = (1 - p) * (0.6 + 0.4 * noise(seed, i, 6))
            layer.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
        }
    }

    /// Continuous color-identity particles around a showcased card: fire for red,
    /// frost for blue, leaves for green, light for white, smoke for black, gold
    /// glints for multicolor and steel sparks for colorless. `fade` scales it all.
    static func elemental(_ tint: BoardFXTint, around rect: CGRect, elapsed: Double, fade: Double, seed: Int,
                          in context: inout GraphicsContext) {
        guard fade > 0.01 else { return }
        var glow = context
        glow.blendMode = .plusLighter
        glow.opacity = 0.35 * fade
        glow.fill(Path(roundedRect: rect.insetBy(dx: -10, dy: -10), cornerRadius: 16),
                  with: .radialGradient(Gradient(colors: [tint.color.opacity(0.8), .clear]),
                                        center: CGPoint(x: rect.midX, y: rect.midY), startRadius: rect.width * 0.2,
                                        endRadius: rect.height * 0.75))
        let count = tint == .black ? 16 : 30
        for i in 0..<count {
            let rate = 0.55 + 0.6 * noise(seed, i, 11)
            let life = (elapsed * rate + noise(seed, i, 12)).truncatingRemainder(dividingBy: 1)
            // Emit along the card's edge.
            let edge = noise(seed, i, 13)
            let side = Int(noise(seed, i, 14) * 4)
            let start: CGPoint
            switch side {
            case 0: start = CGPoint(x: rect.minX + rect.width * edge, y: rect.maxY)
            case 1: start = CGPoint(x: rect.minX + rect.width * edge, y: rect.minY)
            case 2: start = CGPoint(x: rect.minX, y: rect.minY + rect.height * edge)
            default: start = CGPoint(x: rect.maxX, y: rect.minY + rect.height * edge)
            }
            let outward = CGPoint(x: start.x - rect.midX, y: start.y - rect.midY)
            let length = max(1, hypot(outward.x, outward.y))
            let out = CGPoint(x: outward.x / length, y: outward.y / length)
            var layer = context
            layer.blendMode = .plusLighter
            let alpha = fade * sin(.pi * life)
            switch tint {
            case .red:
                // Embers: rise and flicker from yellow to deep orange.
                let x = start.x + sin(elapsed * 6 + Double(i)) * 5 + out.x * 12 * life
                let y = start.y - 70 * life
                let r = 2.6 * (1 - life) + 0.8
                layer.opacity = alpha * (0.7 + 0.3 * sin(elapsed * 20 + Double(i)))
                let color = life < 0.4 ? Color(red: 1, green: 0.85, blue: 0.4) : Color(red: 1, green: 0.4, blue: 0.12)
                layer.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 1.6, width: r * 2, height: r * 3.2)), with: .color(color))
            case .blue:
                // Frost shards: small rotating diamonds drifting outward.
                let x = start.x + out.x * 34 * life
                let y = start.y + out.y * 34 * life + 10 * life
                let s = 4.5 * (1 - life * 0.5)
                layer.opacity = alpha * 0.9
                var shard = Path()
                shard.move(to: CGPoint(x: 0, y: -s * 1.6)); shard.addLine(to: CGPoint(x: s * 0.6, y: 0))
                shard.addLine(to: CGPoint(x: 0, y: s * 1.6)); shard.addLine(to: CGPoint(x: -s * 0.6, y: 0)); shard.closeSubpath()
                layer.translateBy(x: x, y: y)
                layer.rotate(by: .radians(elapsed * 2 + Double(i)))
                layer.fill(shard, with: .color(Color(red: 0.78, green: 0.93, blue: 1)))
            case .green:
                // Leaves: sway and spiral upward.
                let x = start.x + sin(elapsed * 3 + Double(i) * 1.7) * 14 * life + out.x * 10 * life
                let y = start.y - 55 * life
                layer.opacity = alpha * 0.85
                layer.translateBy(x: x, y: y)
                layer.rotate(by: .radians(elapsed * 3 + Double(i)))
                layer.fill(Path(ellipseIn: CGRect(x: -4.5, y: -2, width: 9, height: 4)),
                           with: .color(i.isMultiple(of: 3) ? Color(red: 0.8, green: 1, blue: 0.45) : Color(red: 0.35, green: 0.85, blue: 0.4)))
            case .white:
                // Motes of light drifting up with a soft halo.
                let x = start.x + out.x * 8 * life
                let y = start.y - 40 * life
                let r = 3 * (1 - life) + 1
                layer.opacity = alpha * 0.8
                layer.fill(Path(ellipseIn: CGRect(x: x - r * 2, y: y - r * 2, width: r * 4, height: r * 4)),
                           with: .color(Color(red: 1, green: 0.96, blue: 0.8).opacity(0.35)))
                layer.fill(Path(ellipseIn: CGRect(x: x - r / 2, y: y - r / 2, width: r, height: r)), with: .color(.white))
            case .black:
                // Smoke: slow expanding puffs, drawn normally so they darken.
                var smoke = context
                let x = start.x + out.x * 26 * life
                let y = start.y + out.y * 26 * life - 18 * life
                let r = 8 + 16 * life
                smoke.opacity = fade * 0.22 * (1 - life)
                smoke.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                           with: .color(Color(red: 0.16, green: 0.05, blue: 0.24)))
                layer.opacity = alpha * 0.8
                layer.fill(Path(ellipseIn: CGRect(x: x - 1.4, y: y - 1.4, width: 2.8, height: 2.8)),
                           with: .color(Color(red: 0.78, green: 0.5, blue: 1)))
            case .multicolor, .colorless:
                // Glints: four-point stars that twinkle in place, just outside the card.
                let x = start.x + out.x * 10
                let y = start.y + out.y * 10
                let s = 5 * sin(.pi * life)
                layer.opacity = alpha
                var star = Path()
                star.move(to: CGPoint(x: x, y: y - s)); star.addLine(to: CGPoint(x: x + s * 0.25, y: y))
                star.addLine(to: CGPoint(x: x, y: y + s)); star.addLine(to: CGPoint(x: x - s * 0.25, y: y)); star.closeSubpath()
                star.move(to: CGPoint(x: x - s, y: y)); star.addLine(to: CGPoint(x: x, y: y + s * 0.25))
                star.addLine(to: CGPoint(x: x + s, y: y)); star.addLine(to: CGPoint(x: x, y: y - s * 0.25)); star.closeSubpath()
                layer.fill(star, with: .color(tint == .multicolor ? gold : Color(white: 0.92)))
            }
        }
    }

    /// Slowly turning light rays behind a hero card.
    static func rays(at center: CGPoint, color: Color, radius: CGFloat, progress p: Double, elapsed: Double,
                     in context: inout GraphicsContext) {
        var layer = context
        layer.blendMode = .plusLighter
        layer.opacity = 0.5 * window(p, fadeIn: 0.12, fadeOut: 0.8)
        let count = 14
        for i in 0..<count {
            let angle = Double(i) / Double(count) * 2 * .pi + elapsed * 0.35
            let width = 0.09
            var ray = Path()
            ray.move(to: center)
            ray.addLine(to: CGPoint(x: center.x + cos(angle - width) * radius, y: center.y + sin(angle - width) * radius))
            ray.addLine(to: CGPoint(x: center.x + cos(angle + width) * radius, y: center.y + sin(angle + width) * radius))
            ray.closeSubpath()
            layer.fill(ray, with: .radialGradient(Gradient(colors: [color.opacity(0.9), .clear]), center: center,
                                                  startRadius: 0, endRadius: radius))
        }
    }

    /// Whole-board tint for big spells and commanders; `progress` 0...1 over the flash.
    static func screenFlash(_ size: CGSize, color: Color, progress p: Double, in context: inout GraphicsContext) {
        guard p < 1 else { return }
        var layer = context
        layer.blendMode = .plusLighter
        layer.opacity = 0.32 * (1 - max(0, p))
        layer.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color))
    }

    static func shockwave(at center: CGPoint, color: Color, maxRadius: CGFloat, progress p: Double,
                          in context: inout GraphicsContext) {
        guard p < 1 else { return }
        var layer = context
        layer.blendMode = .plusLighter
        let r = 8 + (maxRadius - 8) * easeOut(p)
        layer.opacity = 1 - p
        layer.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                     with: .color(color), lineWidth: 1 + 5 * (1 - p))
    }

    /// Diagonal claw mark across an attacker as it is declared.
    static func slash(across rect: CGRect, color: Color, progress p: Double, in context: inout GraphicsContext) {
        guard p < 0.6 else { return }
        let q = p / 0.6
        var layer = context
        layer.blendMode = .plusLighter
        layer.opacity = 1 - q
        for offset in [-8.0, 0, 8] {
            var cut = Path()
            let start = CGPoint(x: rect.minX + 4 + offset, y: rect.minY + 4)
            let end = CGPoint(x: rect.maxX - 4 + offset, y: rect.maxY - 4)
            cut.move(to: start)
            cut.addLine(to: CGPoint(x: start.x + (end.x - start.x) * easeOut(q * 1.6), y: start.y + (end.y - start.y) * easeOut(q * 1.6)))
            layer.stroke(cut, with: .color(color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
    }

    /// Glowing tether pairing a blocker with its attacker.
    static func link(from a: CGRect, to b: CGRect, color: Color, progress p: Double, in context: inout GraphicsContext) {
        var layer = context
        layer.blendMode = .plusLighter
        layer.opacity = window(p, fadeIn: 0.15, fadeOut: 0.7)
        var line = Path()
        let start = CGPoint(x: a.midX, y: a.midY), end = CGPoint(x: b.midX, y: b.midY)
        let reach = easeOut(p / 0.35)
        line.move(to: start)
        line.addLine(to: CGPoint(x: start.x + (end.x - start.x) * reach, y: start.y + (end.y - start.y) * reach))
        layer.stroke(line, with: .color(color.opacity(0.35)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        layer.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [7, 5], dashPhase: -p * 60))
    }

    /// Motion streak behind a charging attacker.
    static func trail(from: CGPoint, to: CGPoint, color: Color, progress p: Double, in context: inout GraphicsContext) {
        let head = easeIn(p) * 0.82
        let tail = max(0, head - 0.3)
        var layer = context
        layer.blendMode = .plusLighter
        layer.opacity = 0.8
        var streak = Path()
        streak.move(to: CGPoint(x: from.x + (to.x - from.x) * tail, y: from.y + (to.y - from.y) * tail))
        streak.addLine(to: CGPoint(x: from.x + (to.x - from.x) * head, y: from.y + (to.y - from.y) * head))
        layer.stroke(streak, with: .color(color.opacity(0.4)), style: StrokeStyle(lineWidth: 18, lineCap: .round))
        layer.stroke(streak, with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }

    static func arrivalGlow(_ rect: CGRect, color: Color, progress p: Double, motion: Bool, tavern: Bool = false,
                            in context: inout GraphicsContext) {
        var layer = context
        layer.blendMode = .plusLighter
        let grow = motion ? 14 * easeOut(p) : 0
        let frame = rect.insetBy(dx: -grow, dy: -grow)
        if tavern {
            // The tavern table lights the card from behind: a soft swell of light, no outline.
            layer.addFilter(.blur(radius: 9 + grow * 0.4))
            layer.opacity = 0.75 * (1 - p)
            layer.fill(Path(roundedRect: frame, cornerRadius: 12), with: .color(color))
            return
        }
        layer.opacity = 1 - p
        layer.stroke(Path(roundedRect: frame, cornerRadius: 8 + grow / 2), with: .color(color), lineWidth: 1 + 3 * (1 - p))
        layer.opacity = 0.35 * (1 - p)
        layer.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(color))
    }

    static func departure(_ rect: CGRect, color: Color, destination: BoardFXZone?, progress p: Double,
                          motion: Bool, tavern: Bool = false, in context: inout GraphicsContext) {
        let shrink = motion ? 0.2 * easeOut(p) : 0
        let drift: Double = motion ? (destination == .exile ? -18 : 14) * easeOut(p) : 0
        let frame = rect.insetBy(dx: rect.width * shrink / 2, dy: rect.height * shrink / 2).offsetBy(dx: 0, dy: drift)
        var layer = context
        if tavern {
            layer.addFilter(.blur(radius: 8))
            layer.opacity = 0.6 * (1 - p)
            layer.fill(Path(roundedRect: frame, cornerRadius: 10), with: .color(color))
            return
        }
        layer.opacity = 0.7 * (1 - p)
        layer.fill(Path(roundedRect: frame, cornerRadius: 6), with: .color(Color.black.opacity(0.55)))
        layer.stroke(Path(roundedRect: frame, cornerRadius: 6), with: .color(color), lineWidth: 2)
    }

    static func flash(_ rect: CGRect, color: Color, progress p: Double, in context: inout GraphicsContext) {
        var layer = context
        layer.blendMode = .plusLighter
        layer.opacity = 0.55 * max(0, 1 - p * 2.2)
        layer.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(color))
    }

    static func runeBurst(at center: CGPoint, color: Color, progress p: Double, seed: Int, motion: Bool,
                          in context: inout GraphicsContext) {
        guard p < 1 else { return }
        var layer = context
        layer.blendMode = .plusLighter
        let outer = motion ? 24 + 90 * easeOut(p) : 46
        let inner = motion ? 14 + 50 * easeOut(min(1, p * 1.3)) : 30
        layer.opacity = 1 - p
        layer.stroke(Path(ellipseIn: CGRect(x: center.x - outer, y: center.y - outer, width: outer * 2, height: outer * 2)),
                     with: .color(color), lineWidth: 2.5)
        layer.opacity = 0.7 * (1 - p)
        layer.stroke(Path(ellipseIn: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2)),
                     with: .color(color), style: StrokeStyle(lineWidth: 1.5, dash: [4, 6], dashPhase: p * 40))
        if motion {
            sparks(from: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12), color: color, count: 18,
                   progress: p, seed: seed, style: .burst, in: &context)
        }
    }

    static func banner(_ title: String, subtitle: String? = nil, at point: CGPoint, color: Color, progress p: Double,
                       tavern: Bool = false, in context: inout GraphicsContext) {
        let fade = window(p, fadeIn: 0.08, fadeOut: 0.82)
        guard fade > 0 else { return }
        if tavern {
            let natural = RibbonFit.natural(title) { context.resolve(ribbonName($0, size: $1)).measure(in: RibbonFit.bounds).width }
            ribbonBanner(title, subtitle: subtitle, at: point, width: min(max(natural / 0.66 + 12, 220), 360),
                         progress: p, seal: subtitle == "COMMANDER", in: &context)
            return
        }
        var layer = context
        layer.opacity = fade
        let text = layer.resolve(Text(title).font(.plaque(16, .heavy)).foregroundStyle(.white))
        let size = text.measure(in: CGSize(width: 300, height: 44))
        let caption = subtitle.map {
            layer.resolve(Text($0).font(.board(10, .black)).tracking(2).foregroundStyle(color))
        }
        let captionHeight: CGFloat = caption == nil ? 0 : 13
        let frame = CGRect(x: point.x - size.width / 2 - 14, y: point.y - size.height / 2 - 7 - captionHeight / 2,
                           width: size.width + 28, height: size.height + 14 + captionHeight)
        layer.fill(Path(roundedRect: frame, cornerRadius: 12), with: .color(Color.black.opacity(0.78)))
        layer.stroke(Path(roundedRect: frame, cornerRadius: 12), with: .color(color), lineWidth: 1.5)
        if let caption {
            layer.draw(caption, at: CGPoint(x: point.x, y: frame.minY + 11))
            layer.draw(text, at: CGPoint(x: point.x, y: point.y + captionHeight / 2))
        } else {
            layer.draw(text, at: point)
        }
    }

    /// An engraved brass plate with a rivet at each end, the tavern's name label.
    static func brassPlate(_ title: String, subtitle: String?, at point: CGPoint, opacity: Double,
                           in context: inout GraphicsContext) {
        var layer = context
        layer.opacity = opacity
        let ink = Color(red: 0.22, green: 0.11, blue: 0.04)
        let text = layer.resolve(Text(title).font(.plaque(17, .heavy)).foregroundStyle(ink))
        let size = text.measure(in: CGSize(width: 300, height: 44))
        let caption = subtitle.map {
            layer.resolve(Text($0).font(.plaque(9, .heavy)).tracking(2)
                .foregroundStyle(Color(red: 0.55, green: 0.18, blue: 0.08)))
        }
        let captionHeight: CGFloat = caption == nil ? 0 : 12
        let frame = CGRect(x: point.x - size.width / 2 - 24, y: point.y - size.height / 2 - 7 - captionHeight / 2,
                           width: size.width + 48, height: size.height + 14 + captionHeight)
        let plate = Path(roundedRect: frame, cornerRadius: 6)
        var shadow = layer
        shadow.addFilter(.shadow(color: .black.opacity(0.6), radius: 5, y: 3))
        shadow.fill(plate, with: .linearGradient(Gradient(colors: [Color(red: 0.98, green: 0.84, blue: 0.52), Color(red: 0.78, green: 0.55, blue: 0.22),
                                                                   Color(red: 0.58, green: 0.38, blue: 0.13)]),
                                                 startPoint: CGPoint(x: frame.midX, y: frame.minY), endPoint: CGPoint(x: frame.midX, y: frame.maxY)))
        layer.stroke(plate, with: .color(Color(red: 0.36, green: 0.22, blue: 0.07)), lineWidth: 1.2)
        layer.stroke(Path(roundedRect: frame.insetBy(dx: 2.5, dy: 2.5), cornerRadius: 4), with: .color(.white.opacity(0.25)), lineWidth: 0.8)
        for x in [frame.minX + 10, frame.maxX - 10] {
            let r: CGFloat = 3
            layer.fill(Path(ellipseIn: CGRect(x: x - r, y: frame.midY - r, width: r * 2, height: r * 2)),
                       with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.9, blue: 0.62), Color(red: 0.45, green: 0.29, blue: 0.09)]),
                                             center: CGPoint(x: x - 1, y: frame.midY - 1), startRadius: 0, endRadius: r))
        }
        if let caption {
            layer.draw(caption, at: CGPoint(x: point.x, y: frame.minY + 10))
            layer.draw(text, at: CGPoint(x: point.x, y: point.y + captionHeight / 2))
        } else {
            layer.draw(text, at: point)
        }
    }

    static func number(_ value: String, at point: CGPoint, color: Color, size: CGFloat, progress p: Double,
                       motion: Bool, in context: inout GraphicsContext) {
        let pop = motion && p < 0.18 ? 1 + 0.45 * (1 - p / 0.18) : 1
        let rise = motion ? -34 * easeOut(p) : -8 * p
        let fade = p > 0.65 ? (1 - p) / 0.35 : 1
        var layer = context
        layer.opacity = fade
        layer.translateBy(x: point.x, y: point.y + rise)
        layer.scaleBy(x: pop, y: pop)
        let shadow = layer.resolve(Text(value).font(.board(size, .black, design: .rounded)).foregroundStyle(.black.opacity(0.8)))
        layer.draw(shadow, at: CGPoint(x: 1.5, y: 2))
        let text = layer.resolve(Text(value).font(.board(size, .black, design: .rounded)).foregroundStyle(color))
        layer.draw(text, at: .zero)
    }
}

/// Brief horizontal shake for hits on the local player. Integer values rest at zero.
struct BoardImpactShake: GeometryEffect {
    var animatableData: CGFloat
    /// Points of sideways travel; big hits also jolt the board down a little.
    var amplitude: CGFloat = 6

    func effectValue(size: CGSize) -> ProjectionTransform {
        let decay = 1 - animatableData.truncatingRemainder(dividingBy: 1)
        let offset = sin(animatableData * .pi * 6) * amplitude * decay
        let jolt = amplitude > 8 ? abs(sin(animatableData * .pi * 4)) * amplitude * 0.35 * decay : 0
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: jolt))
    }
}

/// A red edge that flares when you take a big hit.
struct BoardHitVignette: View {
    let strength: Double

    var body: some View {
        RadialGradient(colors: [.clear, .clear, Color(red: 0.85, green: 0.05, blue: 0.02).opacity(0.55)],
                       center: .center, startRadius: 0, endRadius: 520)
            .opacity(strength)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Board events to recorded cues (Resources/Audio, credited in CREDITS.txt and the Sound Lab).
/// Ambient session: respects the silent switch and mixes with the player's music.
@MainActor
enum BoardFXSound {
    static let key = GameAudio.effectsKey

    /// What arrived, so it can sound like what it is (BoardFXArrivalSound).
    struct Arrival: Equatable {
        var card = CardIdentity(name: "", typeLine: "", oracleText: nil)
        var isToken = false

        init(card: CardIdentity = CardIdentity(name: "", typeLine: "", oracleText: nil), isToken: Bool = false) {
            self.card = card
            self.isToken = isToken
        }

        init(_ zoneCard: ZoneCard) {
            self.init(card: zoneCard.card, isToken: zoneCard.card.isToken == true)
        }
    }

    /// The sound for one arrival: a basic land's place; a creature's voice, or a card placed on the table when its type
    /// has none; or the one sound for its kind of card.
    static func arrivalCues(_ plan: BoardFXArrivalSound) -> [(sound: GameSound, volume: Float)] {
        switch plan {
        case let .basicLand(kind):
            let land: [String: GameSound] = ["plains": .landPlains, "island": .landIsland, "swamp": .landSwamp,
                                             "mountain": .landMountain, "forest": .landForest]
            return [(land[kind] ?? .landDrop, 1)]
        case .otherLand: return [(.landDrop, 1)]
        case let .creature(heavy, voice):
            // The voice alone; a creature with no voice yet lands as a card placed on the table (Caleb, round 13).
            return [(voice.flatMap(GameSound.voice) ?? (heavy ? .arriveCreatureHeavy : .arriveCreature), 1)]
        case .artifact: return [(.arriveArtifact, 1)]
        case .enchantment: return [(.arriveEnchantment, 1)]
        case .planeswalker: return [(.arrivePlaneswalker, 1)]
        case .other: return [(.arriveCreature, 1)]
        }
    }

    /// Sounds for one board transition, each timed to the effect it accompanies. Casts sound like their card type
    /// (`casts`: stack object id to its card); GameAudio's cooldowns turn bursts into a flurry.
    @MainActor
    static func play(_ scheduled: [ScheduledBoardFX], viewerID: String, arrivals: [String: Arrival] = [:],
                     casts: [String: CardIdentity] = [:]) {
        let hasStrike = scheduled.contains { if case .combatStrike = $0.event { return true }; return false }
        // Cues due at the same moment start together from one timer: separate timers drifted ~50 ms apart and smeared
        // a hit.
        let all = cues(scheduled, viewerID: viewerID, arrivals: arrivals, casts: casts, hasStrike: hasStrike)
        for cue in all where cue.endsBy != nil {
            GameAudio.shared.play(cue.sound, after: cue.at, endingWithin: (cue.endsBy ?? cue.at) - cue.at, volume: cue.volume)
        }
        let due = Dictionary(grouping: all.filter { $0.endsBy == nil }) { cue in (cue.at * 1000).rounded() }
        for (_, together) in due {
            let delay = together[0].at, group = together.map { (sound: $0.sound, volume: $0.volume) }
            guard together.count > 1 else { GameAudio.shared.play(together[0].sound, after: delay, volume: together[0].volume); continue }
            // The group's start is set `lead` ahead, so it is readied that much early and still lands on the frame.
            let lead = min(0.1, max(delay, 0.02))
            Task { @MainActor in
                if delay - lead > 0.005 { try? await Task.sleep(for: .seconds(delay - lead)) }
                GameAudio.shared.playTogether(group, lead: lead)
            }
        }
    }

    struct Cue: Equatable {
        let sound: GameSound
        let at: TimeInterval
        var volume: Float = 1
        /// A creature's voice plays while its card comes in and finishes as it lands (Caleb, 2026-10-19): `at` is when
        /// the card starts entering, `endsBy` when it lands. A voice longer than the entry starts with it.
        var endsBy: TimeInterval? = nil
    }

    /// The moments' sounds, all of them sounds the app already has. A turn has its chime, a draw its own.
    private static func cues(_ moment: BoardFXMoment, at: TimeInterval, viewerID: String) -> [Cue] {
        switch moment {
        case .turn, .commanderDamage: return []
        case .untapped: return [Cue(sound: .cardPickup, at: at, volume: 0.45)]
        case .mana: return [Cue(sound: .uiTick, at: at, volume: 0.5)]
        case .countered: return [Cue(sound: .exile, at: at, volume: 0.8), Cue(sound: .block, at: at, volume: 0.6)]
        // A spell done with goes quietly; what it did is heard.
        case let .moved(_, cards, from, to, _):
            guard from != .stack else { return [] }
            if to == .command { return [Cue(sound: .lifeGain, at: at + BoardFXMoment.flight, volume: 0.6)] }
            return [Cue(sound: to == .exile ? .exile : .cardPlay, at: at, volume: 0.6)]
                + (cards.count > 2 ? [Cue(sound: .cardPickup, at: at + BoardFXMoment.landing(cards.count - 1), volume: 0.5)] : [])
        case .shuffled: return [Cue(sound: .shuffle, at: at, volume: 0.6)]
        // A colour's picture takes the heavy spell's sound; a name, a landing and a hit have their own.
        case let .show(show):
            let deed = at + show.deed
            switch show.kind {
            case .white, .blue, .black, .red, .green, .wipe, .walker: return [Cue(sound: .spellBig, at: max(at, deed - 0.1), volume: show.short ? 0.45 : 0.75)]
            case .giant: return [Cue(sound: .playerHit, at: deed, volume: show.short ? 0.5 : 0.85)]
            case .ramp: return [Cue(sound: .lifeGain, at: deed + 0.34, volume: 0.5)]
            case .commander, .arrival, .crush, .finale, .swarm, .extraTurn: return []
            }
        case let .attached(_, _, _, flies): return flies ? [Cue(sound: .arriveArtifact, at: at + BoardFXMoment.clasp, volume: 0.6)] : []
        case .poisoned: return [Cue(sound: .counter, at: at, volume: 0.7)]
        // Your own end of the game has its own music.
        case let .knockedOut(player, last): return last && player == viewerID ? [] : [Cue(sound: .playerHit, at: at), Cue(sound: .death, at: at + 0.1)]
        }
    }

    static func cues(_ scheduled: [ScheduledBoardFX], viewerID: String, arrivals: [String: Arrival] = [:],
                     casts: [String: CardIdentity] = [:], hasStrike: Bool) -> [Cue] {
        var cues: [Cue] = []
        for fx in scheduled {
            switch fx.event {
            case let .spellCast(stackID, _, controllerID, _, weight):
                let cast = GameSound.cast(BoardFXCastSound.of(casts[stackID]))
                // Opponents' spells sit a little further back in the mix.
                let level: Float = controllerID == viewerID ? 1 : 0.75
                switch weight {
                case .ability:
                    // Only your own abilities chime; a pod's triggers would otherwise chatter.
                    if controllerID == viewerID { cues.append(Cue(sound: .ability, at: fx.delay)) }
                case .commander: cues.append(Cue(sound: .commanderCast, at: fx.delay, volume: level))
                case .big:
                    cues.append(Cue(sound: cast, at: fx.delay, volume: level))
                    cues.append(Cue(sound: .spellBig, at: fx.delay + 0.05, volume: level))
                case .spell: cues.append(Cue(sound: cast, at: fx.delay, volume: level))
                }
            case .attackDeclared: cues.append(Cue(sound: .attack, at: fx.delay))
            case .blockDeclared: cues.append(Cue(sound: .block, at: fx.delay))
            case let .combatStrike(_, target, _, _):
                // The heavier the hit, the fuller it sounds; ten and more is both at once (Arena board).
                let volume: Float = fx.strike.map { [0.6, 0.85, 1, 1][$0.force.rawValue] } ?? 1
                let sound: GameSound = target == .player(viewerID) ? .playerHit : .strike
                cues.append(Cue(sound: sound, at: fx.handoff, volume: volume))
                if fx.strike?.force == .crushing { cues.append(Cue(sound: sound == .strike ? .playerHit : .strike, at: fx.handoff)) }
                if let player = fx.strike?.carriesInto {
                    cues.append(Cue(sound: player == viewerID ? .playerHit : .strike, at: fx.delay + BoardFXStrikeBeat.carry(fx.duration), volume: volume))
                }
            case .firstStrikeBeat: break
            case .damageMarked:
                if !hasStrike { cues.append(Cue(sound: .strike, at: fx.delay, volume: 0.7)) }
            case let .leftBattlefield(_, _, to, _):
                switch to {
                case .exile?: cues.append(Cue(sound: .exile, at: fx.delay))
                case .hand?, .library?: cues.append(Cue(sound: .cardPickup, at: fx.delay))
                default: cues.append(Cue(sound: .death, at: fx.delay))
                }
            case let .enteredBattlefield(id, _, _, _, entrance):
                let arrival = arrivals[id] ?? Arrival()
                let plan = BoardFXArrivalSound.plan(card: arrival.card, isToken: arrival.isToken, commander: entrance == .commander)
                for cue in arrivalCues(plan) {
                    cues.append(cue.sound.isCreatureVoice
                                ? Cue(sound: cue.sound, at: fx.delay, volume: cue.volume, endsBy: fx.landing)
                                : Cue(sound: cue.sound, at: fx.landing, volume: cue.volume))
                }
            case let .countersChanged(_, _, delta): cues.append(Cue(sound: .counter, at: fx.delay, volume: delta > 0 ? 1 : 0.5))
            case .statsChanged: cues.append(Cue(sound: .counter, at: fx.delay, volume: 0.4))
            case .phased: cues.append(Cue(sound: .exile, at: fx.delay, volume: 0.55))
            case .transformed: cues.append(Cue(sound: .cardPlay, at: fx.delay))
            case .abilityLine:
                // Lines leave together, so one chime. What they do has its own sound.
                if !cues.contains(where: { $0.sound == .ability }) { cues.append(Cue(sound: .ability, at: fx.delay, volume: 0.45)) }
            case .cardsDrawn: break
            case .tappedDown: cues.append(Cue(sound: .cardPickup, at: fx.delay, volume: 0.7))
            case let .moment(moment): cues += self.cues(moment, at: fx.delay, viewerID: viewerID)
            case .controlChanged: cues.append(Cue(sound: .steal, at: fx.delay + fx.duration * BoardFXScheduler.stealHookFraction))
            case let .lifeChanged(id, delta):
                if delta > 0 {
                    cues.append(Cue(sound: .lifeGain, at: fx.delay, volume: id == viewerID ? 1 : 0.55))
                } else if id == viewerID, !hasStrike {
                    cues.append(Cue(sound: .lifeLoss, at: fx.delay))
                }
            }
        }
        return cues
    }
}

enum BoardFXHaptics {
    @MainActor
    static func play(_ scheduled: [ScheduledBoardFX], viewerID: String) {
        let weighed = scheduled.filter { $0.strike != nil }
        // On the Arena board each hit is felt as hard as it is.
        for fx in weighed.prefix(5) {
            let force = fx.strike?.force ?? .hit
            DispatchQueue.main.asyncAfter(deadline: .now() + fx.handoff) {
                UIImpactFeedbackGenerator(style: [.light, .medium, .heavy, .heavy][force.rawValue]).impactOccurred(intensity: [0.6, 0.8, 0.85, 1][force.rawValue])
            }
        }
        if weighed.isEmpty, let strike = scheduled.filter({ if case .combatStrike = $0.event { return true }; return false }).map(\.handoff).min() {
            DispatchQueue.main.asyncAfter(deadline: .now() + strike) {
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            }
        }
        if let hit = scheduled.first(where: { if case let .lifeChanged(id, delta) = $0.event { return id == viewerID && delta < 0 }; return false }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + hit.delay) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        } else if scheduled.contains(where: { if case .leftBattlefield = $0.event { return true }; return false }) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        if let hero = scheduled.first(where: {
            if case .enteredBattlefield(_, _, _, _, .commander) = $0.event { return true }; return false
        }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + hero.landing) {
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            }
        }
    }
}

/// Hearth or Arena (BoardMode): the board's layout, chosen here and in the game menu; it changes at once, mid-game too.
struct BoardModePicker: View {
    @AppStorage(BoardMode.key) private var mode = BoardMode.defaultValue
    @Environment(\.arenaBoard) private var arena

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                // Under the page's own "Board" title the picker is the table you play on (the judge: no repeated label).
                Text(arena ? "Table" : "Board")
                    .font(.plaque(16, .semibold))
                // The Arena look names the choice and nothing more (the judge, 2026-10-22: no helper lines).
                if !arena {
                    Text(BoardMode.resolved(mode).summary)
                        .font(.plaque(12))
                        .opacity(0.65)
                        .lineLimit(2)
                }
            }
            if arena {
                ArenaSegmented(options: BoardMode.allCases.map { ($0.title, $0.rawValue) }, selection: $mode,
                               identifier: "settings.boardMode", stretch: true)
            } else {
                Picker("Board", selection: $mode) {
                    ForEach(BoardMode.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings.boardMode")
            }
        }
        .modifier(TavernSettingsPanel())
    }
}

struct BoardEffectsPicker: View {
    /// Off where sound has a page of its own (the menu's Options).
    var includesAudio = true
    @AppStorage(BoardFXLevel.key) private var level = BoardFXLevel.defaultValue
    @Environment(\.arenaBoard) private var arena

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(arena ? "Effects" : "Board Effects")
                    .font(.plaque(16, .semibold))
                if !arena {
                    Text("Spell, combat and life animations. Reduce Motion always limits them.")
                        .font(.plaque(12))
                        .opacity(0.65)
                        .lineLimit(2)
                }
            }
            if arena {
                ArenaSegmented(options: BoardFXLevel.allCases.map { ($0.title, $0.rawValue) }, selection: $level,
                               identifier: "settings.boardEffects", stretch: true)
            } else {
                Picker("Board Effects", selection: $level) {
                    ForEach(BoardFXLevel.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings.boardEffects")
            }
            if includesAudio { GameAudioSettings() }
        }
        .modifier(TavernSettingsPanel())
    }
}

/// Sound effects and music, each with a level. Changes apply immediately.
struct GameAudioSettings: View {
    @Environment(\.arenaOpenSoundLab) private var openSoundLab
    @AppStorage(GameAudio.effectsKey, store: MagicMobilePreferences.current) private var effects = true
    @AppStorage(GameAudio.worldSoundsKey, store: MagicMobilePreferences.current) private var worldSounds = true
    @AppStorage(GameAudio.musicKey, store: MagicMobilePreferences.current) private var music = true
    @AppStorage(GameAudio.effectsVolumeKey, store: MagicMobilePreferences.current) private var effectsVolume = 0.9
    @AppStorage(GameAudio.musicVolumeKey, store: MagicMobilePreferences.current) private var musicVolume = GameAudio.defaultMusicVolume
    @AppStorage(VoiceChatRules.pushToTalkKey, store: MagicMobilePreferences.current) private var pushToTalk = false
    @State private var soundLabOpen = false

    /// A level of zero reads as off, and switching music back on brings back a level you can hear.
    private var musicOn: Binding<Bool> {
        Binding(get: { music && musicVolume > 0 }, set: { on in
            music = on
            if on && musicVolume <= 0.02 { musicVolume = GameAudio.defaultMusicVolume }
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TavernToggle(title: "Effect Sounds", isOn: $effects, identifier: "settings.boardSounds")
            if effects {
                TavernSlider(value: $effectsVolume, label: "Effects volume", identifier: "settings.effectsVolume")
                TavernToggle(title: "World Sounds", isOn: $worldSounds, identifier: "settings.worldSounds")
            }
            TavernToggle(title: "Music", isOn: musicOn, identifier: "settings.music")
            if musicOn.wrappedValue {
                TavernSlider(value: $musicVolume, label: "Music volume", identifier: "settings.musicVolume")
            }
            TavernToggle(title: "Push to Talk", isOn: $pushToTalk, identifier: "settings.pushToTalk")
            HStack(spacing: 8) {
                Spacer(minLength: 4)
                Button {
                    // Inside Options it is a page of the panel; elsewhere a sheet.
                    if let openSoundLab { openSoundLab() } else { soundLabOpen = true }
                } label: {
                    Label("Sound Lab", sign: "waveform")
                }
                .buttonStyle(TavernButtonStyle(kind: .secondary, compact: true))
                .accessibilityIdentifier("settings.soundLab")
            }
        }
        .onChange(of: effects) { _, on in
            GameAudio.shared.settingsChanged()
            if on { GameAudio.shared.play(.uiToggle) }
        }
        .onChange(of: worldSounds) { _, _ in GameAudio.shared.settingsChanged() }
        .onChange(of: music) { _, _ in GameAudio.shared.settingsChanged() }
        .onChange(of: musicVolume) { _, _ in GameAudio.shared.settingsChanged() }
        .onChange(of: effectsVolume) { _, _ in GameAudio.shared.play(.uiTick) }
        .sheet(isPresented: $soundLabOpen) { SoundLabView() }
    }
}

/// One card face moving across the board for an effect.
struct BoardFXFlight: Identifiable {
    enum Kind {
        case arrive(from: CGPoint, to: CGRect)
        /// Rise to the center, hold long enough to read, then settle into the slot.
        case showcaseArrive(from: CGPoint, center: CGPoint, to: CGRect, commander: Bool)
        case depart(from: CGRect, to: CGPoint, destination: BoardFXZone?)
        case cast(from: CGPoint, to: CGPoint, weight: BoardFXSpellWeight)
        /// Wind up, charge the target, hit, and return to the slot.
        case strike(from: CGRect, to: CGPoint)
        /// Stolen: waits on its old side until the taker's chain hooks it, then is dragged to its new slot.
        case pulled(from: CGRect, to: CGRect)
    }

    struct Placement {
        var center: CGPoint
        var size: CGSize
        var scale: CGFloat
        var rotation: Double
        var opacity: Double
        /// Full printed card (showcases) rather than the battlefield frame.
        var fullCard = false
        /// 0 on the table, 1 held high above it (deeper shadow).
        var lift: Double = 0
    }

    let effect: ActiveBoardFX
    let card: ZoneCard
    let kind: Kind
    /// Walnut Tavern: every showcase is the framed battlefield tile, not the printed card.
    var tavern = false

    var id: Int { effect.id }

    /// The held size: on the tavern table the framed tile (1 : 1.08), elsewhere the printed card.
    static func showcaseSize(_ weight: BoardFXSpellWeight, tavern: Bool) -> CGSize {
        guard tavern else { return castSize(weight) }
        switch weight {
        case .ability: return CGSize(width: 80, height: 86)
        case .spell: return CGSize(width: 150, height: 162)
        case .big: return CGSize(width: 166, height: 180)
        case .commander: return CGSize(width: 180, height: 194)
        }
    }

    /// Showcase size: large enough to read the card at the center of the board.
    static func castSize(_ weight: BoardFXSpellWeight) -> CGSize {
        switch weight {
        case .ability: return CGSize(width: 76, height: 106)
        case .spell: return CGSize(width: 150, height: 210)
        case .big, .commander: return CGSize(width: 166, height: 232)
        }
    }

    /// Quadratic arc between two points, lifted toward the top of the screen.
    static func arc(_ a: CGPoint, _ b: CGPoint, lift: CGFloat, t: Double) -> CGPoint {
        let control = CGPoint(x: (a.x + b.x) / 2, y: min(a.y, b.y) - lift)
        let u = 1 - t
        return CGPoint(x: u * u * a.x + 2 * u * t * control.x + t * t * b.x,
                       y: u * u * a.y + 2 * u * t * control.y + t * t * b.y)
    }

    static func lerp(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    /// How far a stolen card has been dragged (0 at the hook, 1 in its new slot).
    static func pullTravel(progress p: Double) -> Double {
        let hook = BoardFXScheduler.stealHookFraction, land = BoardFXScheduler.stealLandingFraction
        let t = min(max((p - hook) / (land - hook), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// The stolen card's centre on the chain: the chain painter follows the same path.
    static func pulledCenter(from: CGRect, to: CGRect, progress p: Double) -> CGPoint {
        arc(CGPoint(x: from.midX, y: from.midY), CGPoint(x: to.midX, y: to.midY), lift: 24, t: pullTravel(progress: p))
    }

    enum Shading: Equatable {
        case none
        case dissolve(progress: Double, edge: Color)
        case foil(phase: Double)
    }

    /// Graveyard (or unknown) and exile departures burn away; bounces fly.
    static func dissolves(_ destination: BoardFXZone?) -> Bool {
        destination == nil || destination == .graveyard || destination == .exile
    }

    func shading(progress p: Double) -> Shading {
        switch kind {
        case let .depart(_, _, destination) where Self.dissolves(destination):
            let edge = destination == .exile ? Color(red: 0.75, green: 0.92, blue: 1) : Color(red: 1, green: 0.52, blue: 0.12)
            return .dissolve(progress: p, edge: edge)
        case .cast, .showcaseArrive:
            return .foil(phase: p * 2.2)
        default:
            return .none
        }
    }

    /// Rise, hold and exit for a showcase whose total run is `duration` seconds.
    private func showcase(from: CGPoint, center: CGPoint, size: CGSize, progress p: Double, duration: TimeInterval,
                          holdEnd: Double, fullCard: Bool = true) -> Placement? {
        let rise = min(0.3, 0.42 / duration)
        if p < rise {
            let t = BoardFXPainter.easeOut(p / rise)
            return Placement(center: Self.arc(from, center, lift: 50, t: t), size: size, scale: 0.45 + 0.6 * t,
                             rotation: -8 * (1 - t), opacity: min(1, p / rise * 3), fullCard: fullCard, lift: t)
        }
        // Hold still (a slow breath) so the card can be read.
        let hold = (p - rise) / max(0.001, holdEnd - rise)
        let bob = sin(min(hold, 1) * .pi * 2) * 3
        return Placement(center: CGPoint(x: center.x, y: center.y + bob), size: size, scale: 1.05 - 0.05 * min(hold, 1),
                         rotation: 0, opacity: 1, fullCard: fullCard, lift: 1)
    }

    func placement(progress p: Double) -> Placement? {
        let duration = effect.scheduled.duration
        switch kind {
        case let .arrive(from, to):
            let landing = BoardFXScheduler.arrivalFlightFraction
            guard p < landing else { return nil }
            let t = BoardFXPainter.easeOut(p / landing)
            return Placement(center: Self.arc(from, CGPoint(x: to.midX, y: to.midY), lift: 60, t: t),
                             size: to.size, scale: 1.35 - 0.35 * t, rotation: -8 * (1 - t), opacity: min(1, p / landing * 4),
                             lift: 1 - t)
        case let .showcaseArrive(from, center, to, commander):
            let landing = BoardFXScheduler.landingFraction(commander ? .commander : .showcase)
            guard p < landing else { return nil }
            let size = Self.showcaseSize(commander ? .commander : .spell, tavern: tavern)
            let framed = tavern
            let settle = landing - min(0.2, 0.48 / duration)
            if p < settle {
                return showcase(from: from, center: center, size: size, progress: p, duration: duration, holdEnd: settle,
                                fullCard: !framed)
            }
            // Settle into the slot, shrinking to the tile's width.
            let t = BoardFXPainter.easeIn((p - settle) / (landing - settle))
            let target = CGPoint(x: to.midX, y: to.midY)
            let finalScale = to.width / size.width
            return Placement(center: Self.arc(center, target, lift: 20, t: t), size: size,
                             scale: 1 - (1 - finalScale) * t, rotation: 0, opacity: 1, fullCard: !framed, lift: 1 - t)
        case let .depart(from, _, destination) where Self.dissolves(destination):
            // Burn away in place with a slight lift; the shader does the rest.
            let t = BoardFXPainter.easeOut(p)
            return Placement(center: CGPoint(x: from.midX, y: from.midY - 10 * t), size: from.size,
                             scale: 1 + 0.06 * t, rotation: 0, opacity: 1, lift: t * 0.3)
        case let .depart(from, to, _):
            let t = p * p
            return Placement(center: Self.arc(CGPoint(x: from.midX, y: from.midY), to, lift: 30, t: t),
                             size: from.size, scale: 1 - 0.6 * t, rotation: 14 * t, opacity: 1 - t, lift: 0.4)
        case let .cast(from, to, weight):
            let size = Self.showcaseSize(weight, tavern: tavern)
            let framed = tavern
            // Exit: shrink toward the stack and fade over the last third of a second.
            let exit = 1 - min(0.3, 0.35 / duration)
            if p < exit {
                return showcase(from: from, center: to, size: size, progress: p, duration: duration, holdEnd: exit, fullCard: !framed)
            }
            let t = BoardFXPainter.easeIn((p - exit) / (1 - exit))
            return Placement(center: to, size: size, scale: 1 - 0.45 * t, rotation: 0, opacity: 1 - t, fullCard: !framed, lift: 1 - t)
        case let .pulled(from, to):
            guard p < BoardFXScheduler.stealLandingFraction else { return nil }
            let t = Self.pullTravel(progress: p)
            // A jolt as the hook bites, then a lean into the drag.
            let bite = min(max((p - BoardFXScheduler.stealHookFraction * 0.85) / 0.12, 0), 1)
            let jolt = sin(bite * .pi * 3) * 4 * (1 - t)
            let lean = (to.midX >= from.midX ? 7.0 : -7.0) * sin(t * .pi)
            let size = CGSize(width: from.width + (to.width - from.width) * t, height: from.height + (to.height - from.height) * t)
            let center = Self.pulledCenter(from: from, to: to, progress: p)
            return Placement(center: CGPoint(x: center.x + jolt, y: center.y), size: size, scale: 1 + 0.1 * sin(t * .pi),
                             rotation: lean, opacity: 1, lift: sin(t * .pi))
        case let .strike(from, to):
            let home = CGPoint(x: from.midX, y: from.midY)
            let dx = to.x - home.x, dy = to.y - home.y
            let distance = max(1, hypot(dx, dy))
            let unit = CGPoint(x: dx / distance, y: dy / distance)
            let windup = 0.15, impact = BoardFXScheduler.strikeImpactFraction, recoil = impact + 0.1
            // Stop with the card's leading edge on the target.
            let reach = max(0, distance - from.height * 0.45)
            let hit = CGPoint(x: home.x + unit.x * reach, y: home.y + unit.y * reach)
            let back = CGPoint(x: home.x - unit.x * 14, y: home.y - unit.y * 14)
            let tilt = unit.x >= 0 ? 1.0 : -1.0
            if p < windup {
                let t = BoardFXPainter.easeOut(p / windup)
                return Placement(center: Self.lerp(home, back, t), size: from.size, scale: 1 + 0.1 * t,
                                 rotation: -5 * tilt * t, opacity: 1, lift: t)
            }
            if p < impact {
                let t = BoardFXPainter.easeIn((p - windup) / (impact - windup))
                return Placement(center: Self.lerp(back, hit, t), size: from.size, scale: 1.1 + 0.08 * t,
                                 rotation: -5 * tilt * (1 - t) + 6 * tilt * t, opacity: 1, lift: 1)
            }
            if p < recoil {
                // Brief squash on contact.
                return Placement(center: hit, size: from.size, scale: 1.12, rotation: 6 * tilt, opacity: 1, lift: 0.8)
            }
            let t = BoardFXPainter.easeOut((p - recoil) / (1 - recoil))
            return Placement(center: Self.lerp(hit, home, t), size: from.size, scale: 1.12 - 0.12 * t,
                             rotation: 6 * tilt * (1 - t), opacity: 1, lift: 0.8 * (1 - t))
        }
    }
}

/// Frame clock for effect batches. A snapshot can stall the main thread while the
/// board relays out; each batch starts on its first drawn frame instead of at
/// ingest, so no opening plays off-screen. Reference type on purpose: it is written
/// while rendering and must not invalidate views.
final class BoardFXClock {
    private var firstFrames: [Date: Date] = [:]

    func observe(_ effects: [ActiveBoardFX], at now: Date) {
        for effect in effects where firstFrames[effect.start] == nil {
            firstFrames[effect.start] = now
        }
        if firstFrames.count > 32 {
            let live = Set(effects.map(\.start))
            firstFrames = firstFrames.filter { live.contains($0.key) }
        }
    }

    func origin(for batch: Date) -> Date? { firstFrames[batch] }
}

private struct BoardFXClockKey: EnvironmentKey {
    static let defaultValue = BoardFXClock()
}

private struct UntapWaveKey: EnvironmentKey {
    static let defaultValue: [String: Int] = [:]
}

private struct BoardFXCardMotionKey: EnvironmentKey {
    static let defaultValue = BoardFXCardMotion()
}

extension EnvironmentValues {
    /// The cards of this row that are untapping together, by their place in it (BoardFXUntapMemory).
    var untapWave: [String: Int] {
        get { self[UntapWaveKey.self] }
        set { self[UntapWaveKey.self] = newValue }
    }
    var boardFXCardMotion: BoardFXCardMotion {
        get { self[BoardFXCardMotionKey.self] }
        set { self[BoardFXCardMotionKey.self] = newValue }
    }

    var boardFXClock: BoardFXClock {
        get { self[BoardFXClockKey.self] }
        set { self[BoardFXClockKey.self] = newValue }
    }
}

/// Applied to real board tiles: hides a card while a flight stands in for it,
/// lunges new attackers, and holds attackers and blockers forward with a glow.
/// Layout and anchors are unaffected.
struct BoardFXCardMotionModifier: ViewModifier {
    let cardID: String
    /// The tile stands for a pile: when some of it goes out to hit, the pile stays.
    var pile = false
    @Environment(\.boardFXCardMotion) private var motion
    @Environment(\.boardFXClock) private var clock
    @Environment(\.tavernBoard) private var tavern
    @Environment(\.arenaBoard) private var arena
    /// The window currently hiding the tile (for windows that start later).
    @State private var hiding: BoardFXCardMotion.Hidden?
    /// Windows that have finished; the tile shows again unless another window covers it.
    @State private var revealed = Set<BoardFXCardMotion.Hidden>()

    @ViewBuilder func body(content: Content) -> some View {
        if arena { shared(content) } else { hearth(content) }
    }

    /// Every look's tile: its stance, and its moves on the same frame clock as the cards that fly (BoardFXMoves).
    private func shared(_ content: Content) -> some View {
        let stance = motion.stances[cardID], moves = stance?.moves == true
        let kind = stance?.kind ?? .attacking, direction = stance?.direction ?? 0
        // The new looks' rows stand close to the line between the tables: a step that leaves the phase's name free.
        let own = LookSkin.look != .today
        let forward: CGFloat = !moves ? 0 : CGFloat(direction) * (own ? 5 : kind == .blocking ? 7 : 12)
        // Attackers lean into it: the edge toward the opponent goes down, the near one comes up.
        let lean: Double = !moves ? 0 : -direction * (kind == .attacking ? BoardFXStrikePath.stance : kind == .chosen ? 9 : 0)
        return content
            .background {
                if let stance, stance.kind != .chosen {
                    TavernTileGlow(color: stance.kind == .blocking ? BoardFXPainter.blockSteel : BoardFXPainter.attackRed).transition(.opacity)
                }
            }
            .rotation3DEffect(.degrees(lean), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .scaleEffect(!moves ? 1 : kind == .chosen ? 1.08 : own ? 1.03 : 1.05)
            .offset(y: forward)
            .animation(.spring(response: 0.32, dampingFraction: 0.68), value: stance)
            .modifier(BoardFXMoves(moves: motion.moves[cardID] ?? [], hidden: pile ? [] : motion.hidden[cardID] ?? []))
            .keyframeAnimator(initialValue: 0.0, trigger: motion.flips[cardID] ?? -1) { view, angle in
                view.rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
            } keyframes: { _ in
                CubicKeyframe(90.0, duration: 0.2)
                MoveKeyframe(-90.0)
                SpringKeyframe(0.0, duration: 0.42, spring: .bouncy)
            }
    }

    private func hearth(_ content: Content) -> some View {
        let windows = motion.hidden[cardID] ?? []
        let hidden = windows.contains { !revealed.contains($0) && ($0.from <= 0 || hiding == $0) }
        let lunge = motion.lunges[cardID]
        let stance = motion.stances[cardID]
        // Direction 0 (no lunge) keeps the offset at zero when the trigger resets.
        let direction = CGFloat(lunge?.direction ?? 0)
        let stanceColor = stance?.kind == .blocking ? BoardFXPainter.blockSteel : BoardFXPainter.attackRed
        let forward: CGFloat = stance?.moves == true ? CGFloat(stance!.direction) * (stance!.kind == .attacking ? 12 : 7) : 0
        return content
            .overlay {
                if stance != nil && !tavern {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(stanceColor, lineWidth: 2)
                        .shadow(color: stanceColor.opacity(0.9), radius: 8)
                        .padding(-2)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .background {
                // The tavern board lights attackers and blockers from behind: glow, no outline.
                if stance != nil && tavern {
                    TavernTileGlow(color: stanceColor).transition(.opacity)
                }
            }
            .scaleEffect(stance?.moves == true ? 1.05 : 1)
            .offset(y: forward)
            .animation(.spring(response: 0.38, dampingFraction: 0.72), value: stance)
            .opacity(hidden ? 0 : 1)
            .keyframeAnimator(initialValue: CGFloat.zero, trigger: lunge?.token ?? -1) { view, value in
                view.offset(y: value * direction)
            } keyframes: { _ in
                SpringKeyframe(CGFloat(22), duration: 0.18, spring: .snappy)
                SpringKeyframe(CGFloat.zero, duration: 0.34, spring: .bouncy)
            }
            // A new face: the tile turns away edge-on and comes back showing it.
            .keyframeAnimator(initialValue: 0.0, trigger: motion.flips[cardID] ?? -1) { view, angle in
                view.rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
            } keyframes: { _ in
                CubicKeyframe(90.0, duration: 0.2)
                MoveKeyframe(-90.0)
                SpringKeyframe(0.0, duration: 0.42, spring: .bouncy)
            }
            .task(id: windows) {
                revealed.formIntersection(windows)
                guard !windows.isEmpty else { return }
                // Time the windows on the overlay's frame clock (see BoardFXClock). A double
                // striker has one window per strike, so its tile shows between them.
                var polls = 0
                while windows.contains(where: { clock.origin(for: $0.batch) == nil }) && polls < 60 && !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(33)); polls += 1
                }
                let timed = windows.map { window -> (window: BoardFXCardMotion.Hidden, origin: Date) in
                    (window, clock.origin(for: window.batch) ?? BoardFXTime.now)
                }.sorted { $0.origin.addingTimeInterval($0.window.from) < $1.origin.addingTimeInterval($1.window.from) }
                for (window, origin) in timed where !revealed.contains(window) {
                    if window.from > 0 {
                        let start = origin.addingTimeInterval(window.from).timeIntervalSince(BoardFXTime.now)
                        if start > 0 { try? await BoardFXTime.sleep(start) }
                        guard !Task.isCancelled else { return }
                        hiding = window
                    }
                    let wait = origin.addingTimeInterval(window.until).timeIntervalSince(BoardFXTime.now)
                    if wait > 0 { try? await BoardFXTime.sleep(wait) }
                    guard !Task.isCancelled else { return }
                    revealed.insert(window)
                    if hiding == window { hiding = nil }
                }
            }
    }
}

extension View {
    func boardFXCardMotion(_ cardID: String, pile: Bool = false) -> some View {
        modifier(BoardFXCardMotionModifier(cardID: cardID, pile: pile))
    }
}

/// Applies the Metal card shaders from BoardFXShaders.metal.
struct BoardFXShading: ViewModifier {
    let shading: BoardFXFlight.Shading
    let size: CGSize

    func body(content: Content) -> some View {
        switch shading {
        case .none:
            content
        case let .dissolve(progress, edge):
            content.colorEffect(ShaderLibrary.mmDissolve(.float2(size), .float(progress), .color(edge)))
        case let .foil(phase):
            content.colorEffect(ShaderLibrary.mmFoil(.float2(size), .float(phase), .float(1)))
        }
    }
}

/// Turn-start ribbon: a gold-edged band sweeps across the board with the owner's name.
struct BoardTurnBanner: View {
    let title: String
    let turn: Int
    let isViewer: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.tavernBoard) private var tavern
    @Environment(\.arenaBoard) private var arena
    @Environment(\.look) private var look
    @State private var shown = false
    @State private var sweep: CGFloat = -1

    private var tavernKit: Bool { tavern && TavernUIKit.available }

    var body: some View {
        if arena, look != .today {
            // A look's phase sign lies across the middle: the banner stands on the side of the table whose turn it is.
            GeometryReader { room in lookBanner.position(x: room.size.width / 2, y: room.size.height * (isViewer ? 0.63 : 0.33)) }
        } else if arena { arenaBanner } else { classicBanner }
    }

    /// The Arena board's banner (the reference's): a slim gold title on a brass hairline that draws out from the middle,
    /// with a sweep of light through the letters. No band: it plays over the draw for under a second.
    private var arenaBanner: some View {
        let accent = isViewer ? BoardFXPainter.gold : Color(red: 0.62, green: 0.74, blue: 1)
        return ZStack {
            LinearGradient(colors: [.clear, accent, Color(red: 1, green: 0.93, blue: 0.7), accent, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: 360, height: 2)
                .shadow(color: accent, radius: 8)
                .scaleEffect(x: shown ? 1 : 0.02, y: 1)
                .offset(y: 4)
            RadialGradient(colors: [accent.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 140)
                .frame(width: 300, height: 70)
                .blendMode(.plusLighter)
                .opacity(shown ? 1 : 0)
            Text(title)
                .font(.plaque(26, .bold))
                .plated(1.5)
                .foregroundStyle(LinearGradient(colors: [.white, accent], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.85), radius: 2, y: 1)
                .shadow(color: accent.opacity(0.7), radius: 10)
                .overlay {
                    LinearGradient(colors: [.clear, .white.opacity(0.95), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 46)
                        .offset(x: sweep * 140)
                        .blendMode(.plusLighter)
                        .mask { Text(title).font(.plaque(26, .bold)).plated(1.5) }
                }
                .offset(y: -12)
                .opacity(shown ? 1 : 0)
                .scaleEffect(shown ? 1 : 0.86)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), turn \(turn)")
        .onAppear {
            if reduceMotion { shown = true; return }
            withAnimation(.easeOut(duration: 0.28)) { shown = true }
            withAnimation(.easeInOut(duration: 0.7).delay(0.12)) { sweep = 1 }
        }
    }

    /// The same banner in a look: its own type and the colours its phase sign has, on a dark band that reads on any table.
    private var lookBanner: some View {
        let accent = isViewer ? LookSignals.current.mine : LookSignals.current.theirs
        return Text(title).font(ArenaMenuStyle.title(30)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            .shadow(color: .black, radius: 2, y: 1)
            .padding(.horizontal, 54).frame(height: 54).frame(maxWidth: 380)
            .background {
                VStack(spacing: 0) {
                    line(accent)
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.82), location: 0.2), .init(color: .black.opacity(0.82), location: 0.8),
                                           .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
                    line(accent)
                }
                .scaleEffect(x: shown ? 1 : 0.1)
            }
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(title), turn \(turn)")
            .onAppear { if reduceMotion { shown = true } else { withAnimation(.easeOut(duration: 0.2)) { shown = true } } }
    }

    private func line(_ accent: Color) -> some View {
        LinearGradient(colors: [.clear, accent, accent, .clear], startPoint: .leading, endPoint: .trailing).frame(height: 2)
    }

    private var classicBanner: some View {
        let accent = isViewer ? BoardFXPainter.gold : Color(red: 0.62, green: 0.74, blue: 1)
        return ZStack {
            Group {
                if tavernKit {
                    tavernBand
                } else {
                    LinearGradient(colors: [.clear, Color.black.opacity(0.86), Color.black.opacity(0.86), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(height: 104)
                        .overlay(alignment: .top) { edge(accent) }
                        .overlay(alignment: .bottom) { edge(accent) }
                }
            }
            .scaleEffect(x: shown ? 1 : 0.05, y: 1)
            VStack(spacing: 2) {
                Text(title.plated)
                    .font(.plaque(40, .black))
                    .plated(3)
                    .foregroundStyle(LinearGradient(colors: [.white, accent, accent.opacity(0.8)], startPoint: .top, endPoint: .bottom))
                    .overlay {
                        // Light sweep across the title.
                        LinearGradient(colors: [.clear, .white.opacity(0.9), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 70)
                            .offset(x: sweep * 220)
                            .blendMode(.plusLighter)
                            .mask {
                                Text(title.plated)
                                    .font(.plaque(40, .black))
                                    .plated(3)
                            }
                    }
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if tavernKit {
                    TavernTag(text: "TURN \(turn)")
                } else {
                    Text("Turn \(turn)")
                        .font(.caption.weight(.heavy))
                        .plated(2)
                        .foregroundStyle(accent.opacity(0.85))
                }
            }
            .shadow(color: accent.opacity(0.6), radius: 14)
            .offset(y: shown ? 0 : 14)
            .opacity(shown ? 1 : 0)
        }
        .padding(.horizontal, 6)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), turn \(turn)")
        .onAppear {
            if reduceMotion { shown = true; return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { shown = true }
            withAnimation(.easeInOut(duration: 1.1).delay(0.25)) { sweep = 1 }
        }
    }

    /// The tavern's banner: a leather ribbon in brass trim with large pennant end caps.
    private var tavernBand: some View {
        TavernFill(material: .leather)
            .overlay(LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.4)], startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay { TavernBrassFrame(scale: 0.75) }
            .overlay(alignment: .leading) { bannerCap("tavern-ui-cap-left").offset(x: -33) }
            .overlay(alignment: .trailing) { bannerCap("tavern-ui-cap-right").offset(x: 33) }
            .frame(height: 100)
            .padding(.horizontal, 30)
            .shadow(color: .black.opacity(0.55), radius: 10, y: 5)
    }

    @ViewBuilder
    private func bannerCap(_ name: String) -> some View {
        if let image = UIImage(named: name) {
            Image(uiImage: image).resizable().frame(width: 54, height: 54)
        }
    }

    private func edge(_ color: Color) -> some View {
        LinearGradient(colors: [.clear, color, color, .clear], startPoint: .leading, endPoint: .trailing)
            .frame(height: 2)
            .shadow(color: color, radius: 6)
    }
}

/// Animated backdrop for the game-over panel, edge to edge with no banding: one continuous
/// tint sized to the screen diagonal (so the status bar, top bar, board and dock share it),
/// turning rays and rising motes for a win, falling ash for a loss.
struct GameResultBackdrop: View {
    let victory: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                wash(size)
                if !reduceMotion {
                    TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                        let t = timeline.date.timeIntervalSince(start)
                        Canvas { context, size in draw(in: &context, size: size, t: t) }
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func wash(_ size: CGSize) -> some View {
        let reach = max(1, hypot(size.width, size.height) * 0.6)
        let center = UnitPoint(x: 0.5, y: 0.42)
        return RadialGradient(colors: victory
                ? [Color(red: 0.62, green: 0.46, blue: 0.12).opacity(0.62), Color(red: 0.40, green: 0.28, blue: 0.07).opacity(0.46)]
                : [Color(red: 0.42, green: 0.05, blue: 0.04).opacity(0.62), Color(red: 0.20, green: 0.02, blue: 0.02).opacity(0.5)],
                center: center, startRadius: 0, endRadius: reach)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, t: Double) {
        let center = CGPoint(x: size.width / 2, y: size.height * 0.42)
        let intro = min(1, t / 0.8)
        let reach = hypot(size.width, size.height)
        if victory {
            BoardFXPainter.rays(at: center, color: BoardFXPainter.gold, radius: reach * 0.7,
                                progress: 0.4, elapsed: t * 0.6, in: &context)
            // Motes rise across the whole screen, not a band.
            for i in 0..<70 {
                let speed = 0.05 + 0.08 * BoardFXPainter.noise(9, i, 1)
                let life = (t * speed + BoardFXPainter.noise(9, i, 2)).truncatingRemainder(dividingBy: 1)
                let x = size.width * BoardFXPainter.noise(9, i, 3) + sin(t * 0.8 + Double(i)) * 14
                let y = size.height * (1.02 - 1.08 * life)
                let r = 1.2 + 2.4 * BoardFXPainter.noise(9, i, 4)
                var mote = context
                mote.blendMode = .plusLighter
                mote.opacity = intro * sin(.pi * life) * (0.55 + 0.45 * sin(t * 3 + Double(i)))
                mote.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                          with: .color(i % 3 == 0 ? .white : BoardFXPainter.gold))
            }
        } else {
            for i in 0..<60 {
                let life = (t * (0.06 + 0.08 * BoardFXPainter.noise(3, i, 1)) + BoardFXPainter.noise(3, i, 2))
                    .truncatingRemainder(dividingBy: 1)
                let x = size.width * BoardFXPainter.noise(3, i, 3) + sin(t + Double(i)) * 12
                let y = size.height * (1.08 * life - 0.04)
                var ash = context
                ash.opacity = 0.5 * sin(.pi * life) * intro
                ash.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3)),
                         with: .color(Color(red: 0.75, green: 0.7, blue: 0.68)))
            }
        }
    }
}

// MARK: - The commander's moment on the tavern table (storyboard ui-ref/commander-cast-storyboard.png)

extension BoardFXPainter {
    static let ember = Color(red: 1, green: 0.52, blue: 0.2)
    static let emberLight = Color(red: 1, green: 0.85, blue: 0.45)

    /// The table darkens around the commander so the firelight carries the moment.
    static func tableDim(_ size: CGSize, fade: Double, strength: Double = 1, in context: inout GraphicsContext) {
        guard fade > 0.01 else { return }
        var layer = context
        layer.opacity = 0.6 * fade * strength
        let center = CGPoint(x: size.width / 2, y: size.height * 0.45)
        layer.fill(Path(CGRect(origin: .zero, size: size)),
                   with: .radialGradient(Gradient(colors: [.black.opacity(0.25), .black]), center: center,
                                         startRadius: 80, endRadius: max(size.width, size.height) * 0.75))
    }

    /// A ring of flame flaring around the commander's medallion as it leaves its seat.
    static func fireRing(at center: CGPoint, radius: CGFloat, progress p: Double, elapsed: Double, seed: Int,
                         in context: inout GraphicsContext) {
        let fade = window(p, fadeIn: 0.12, fadeOut: 0.55)
        guard fade > 0.01 else { return }
        var glow = context
        glow.blendMode = .plusLighter
        glow.opacity = fade
        glow.fill(Path(ellipseIn: CGRect(x: center.x - radius * 1.7, y: center.y - radius * 1.7, width: radius * 3.4, height: radius * 3.4)),
                  with: .radialGradient(Gradient(colors: [ember.opacity(0.75), Color(red: 1, green: 0.3, blue: 0.08).opacity(0.3), .clear]),
                                        center: center, startRadius: radius * 0.7, endRadius: radius * 1.7))
        for i in 0..<40 {
            let angle = Double(i) / 40 * 2 * .pi + elapsed * 0.9
            let flicker = 0.55 + 0.45 * sin(elapsed * 11 + Double(i) * 1.7)
            let inner = radius * 0.98
            let length = radius * (0.16 + 0.3 * flicker * (0.5 + 0.5 * noise(seed, i, 3)))
            let start = CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner)
            let end = CGPoint(x: center.x + cos(angle) * (inner + length), y: center.y + sin(angle) * (inner + length) - length * 0.35)
            var tongue = Path()
            tongue.move(to: start)
            tongue.addLine(to: end)
            glow.stroke(tongue, with: .linearGradient(Gradient(colors: [emberLight, ember, .clear]), startPoint: start, endPoint: end),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        sparks(from: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2), color: ember,
               count: 22, progress: p, seed: seed, style: .rise, in: &context)
    }

    /// Embers streaming behind the rising commander along its arc from `from` to `to`.
    static func emberStream(from: CGPoint, to: CGPoint, progress p: Double, seed: Int, in context: inout GraphicsContext) {
        guard p > 0, p < 1.5 else { return }
        var layer = context
        layer.blendMode = .plusLighter
        let head = min(1, p)
        let tailFade = p < 1 ? 1 : max(0, (1.5 - p) / 0.5)
        for i in 0..<46 {
            let t = Double(i) / 46 * head
            let age = head - t
            let point = BoardFXFlight.arc(from, to, lift: 50, t: t)
            let jitter = CGPoint(x: (noise(seed, i, 1) - 0.5) * 16, y: (noise(seed, i, 2) - 0.5) * 16 - age * 34)
            let size = 1.6 + 3.2 * (1 - age) * noise(seed, i, 4)
            layer.opacity = max(0, 1 - age * 1.5) * tailFade
            layer.fill(Path(ellipseIn: CGRect(x: point.x + jitter.x - size / 2, y: point.y + jitter.y - size / 2, width: size, height: size)),
                       with: .color(i % 3 == 0 ? emberLight : ember))
        }
    }

    /// Warm firelight behind a held commander, embers circling it.
    static func fireHalo(around rect: CGRect, elapsed: Double, fade: Double, seed: Int, in context: inout GraphicsContext) {
        guard fade > 0.01 else { return }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var glow = context
        glow.blendMode = .plusLighter
        glow.opacity = 0.6 * fade
        // The light fades out well inside its own disc, so no edge shows.
        let reach = rect.height * 0.95
        glow.fill(Path(ellipseIn: CGRect(x: center.x - reach, y: center.y - reach, width: reach * 2, height: reach * 2)),
                  with: .radialGradient(Gradient(colors: [ember.opacity(0.85), Color(red: 1, green: 0.3, blue: 0.1).opacity(0.35), .clear]),
                                        center: center, startRadius: rect.width * 0.3, endRadius: reach))
        var motes = context
        motes.blendMode = .plusLighter
        for i in 0..<36 {
            let speed = 0.5 + 0.5 * noise(seed, i, 7)
            let angle = Double(i) / 36 * 2 * .pi + elapsed * speed * 1.3
            let rx = rect.width * 0.72 + 12 * noise(seed, i, 8)
            let ry = rect.height * 0.62 + 12 * noise(seed, i, 9)
            let point = CGPoint(x: center.x + cos(angle) * rx, y: center.y + sin(angle) * ry + sin(elapsed * 3 + Double(i)) * 4)
            let size = 1.6 + 2.8 * noise(seed, i, 10)
            motes.opacity = fade * (0.35 + 0.65 * (0.5 + 0.5 * sin(elapsed * 7 + Double(i) * 2.1)))
            motes.fill(Path(ellipseIn: CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size)),
                       with: .color(i % 3 == 0 ? emberLight : ember))
        }
    }

    /// Light in a spell's own colour behind its held card, motes drifting round it like dust in
    /// lamplight: the commander's firelight for everyone else, calmer and tinted.
    static func spellHalo(_ color: Color, around rect: CGRect, elapsed: Double, fade: Double, seed: Int, strength: Double,
                          in context: inout GraphicsContext) {
        guard fade > 0.01 else { return }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var glow = context
        glow.blendMode = .plusLighter
        glow.opacity = 0.5 * fade * strength
        let reach = rect.height * 0.9
        glow.fill(Path(ellipseIn: CGRect(x: center.x - reach, y: center.y - reach, width: reach * 2, height: reach * 2)),
                  with: .radialGradient(Gradient(colors: [color.opacity(0.8), color.opacity(0.3), .clear]),
                                        center: center, startRadius: rect.width * 0.3, endRadius: reach))
        var motes = context
        motes.blendMode = .plusLighter
        let count = Int(22 * strength)
        for i in 0..<count {
            let speed = 0.3 + 0.4 * noise(seed, i, 7)
            let angle = Double(i) / Double(count) * 2 * .pi + elapsed * speed
            let rx = rect.width * 0.7 + 14 * noise(seed, i, 8)
            let ry = rect.height * 0.6 + 14 * noise(seed, i, 9)
            let point = CGPoint(x: center.x + cos(angle) * rx,
                                y: center.y + sin(angle) * ry - elapsed * 6 + sin(elapsed * 2 + Double(i)) * 3)
            let size = 1.4 + 2.4 * noise(seed, i, 10)
            motes.opacity = fade * (0.3 + 0.7 * (0.5 + 0.5 * sin(elapsed * 5 + Double(i) * 2.1)))
            motes.fill(Path(ellipseIn: CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size)),
                       with: .color(i % 4 == 0 ? .white : color))
        }
    }

    /// The commander's parchment ribbon unrolling under it: COMMANDER over the name, with a red
    /// wax seal pressed at its centre.
    static func ribbonBanner(_ title: String, subtitle: String?, at point: CGPoint, width: CGFloat, progress p: Double,
                             seal: Bool = true, in context: inout GraphicsContext) {
        let fade = window(p, fadeIn: 0.1, fadeOut: 0.86)
        guard fade > 0 else { return }
        let unroll = easeOut(min(1, p / 0.22))
        let w = width * (0.3 + 0.7 * unroll)
        let h = width * 0.24
        let rect = CGRect(x: point.x - w / 2, y: point.y - h / 2, width: w, height: h)
        var layer = context
        layer.opacity = fade
        if let ribbon = TavernCardParts.ribbon {
            var shadow = layer
            shadow.addFilter(.shadow(color: .black.opacity(0.6), radius: 5, y: 3))
            shadow.draw(Image(uiImage: ribbon), in: rect)
        } else {
            layer.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(Color(red: 0.93, green: 0.84, blue: 0.64)))
        }
        var text = layer
        text.opacity = fade * max(0, (unroll - 0.55) / 0.45)
        // The name shrinks to the ribbon's face and, at the smallest size, ends in an ellipsis:
        // it never runs off the ribbon. Nothing is resolved while the name is still hidden.
        if text.opacity > 0 {
            let fit = RibbonFit.fit(title, face: w * 0.66) { text.resolve(ribbonName($0, size: $1)).measure(in: RibbonFit.bounds).width }
            let nameY = subtitle == nil ? rect.midY - h * 0.04 : rect.minY + h * 0.58
            if let subtitle {
                let caption = text.resolve(Text(subtitle).font(.plaque(10, .heavy)).tracking(2.5)
                    .foregroundStyle(Color(red: 0.5, green: 0.16, blue: 0.07)))
                text.draw(caption, at: CGPoint(x: point.x, y: rect.minY + h * 0.3))
            }
            text.draw(text.resolve(ribbonName(fit.text, size: fit.size)), at: CGPoint(x: point.x, y: nameY))
        }
        // The seal presses in once the ribbon is open.
        let press = max(0, min(1, (p - 0.2) / 0.08))
        guard seal, press > 0 else { return }
        let r = h * 0.24 * (1.4 - 0.4 * press)
        let seal = CGPoint(x: point.x, y: rect.maxY + r * 0.15)
        var wax = layer
        wax.opacity = fade * press
        wax.addFilter(.shadow(color: .black.opacity(0.55), radius: 3, y: 2))
        wax.fill(Path(ellipseIn: CGRect(x: seal.x - r, y: seal.y - r, width: r * 2, height: r * 2)),
                 with: .radialGradient(Gradient(colors: [Color(red: 0.86, green: 0.18, blue: 0.12), Color(red: 0.5, green: 0.05, blue: 0.04)]),
                                       center: CGPoint(x: seal.x - r * 0.3, y: seal.y - r * 0.3), startRadius: 0, endRadius: r * 1.2))
        var emblem = layer
        emblem.opacity = fade * press
        emblem.stroke(Path(ellipseIn: CGRect(x: seal.x - r * 0.7, y: seal.y - r * 0.7, width: r * 1.4, height: r * 1.4)),
                      with: .color(Color(red: 0.35, green: 0.03, blue: 0.02).opacity(0.7)), lineWidth: 1)
        emblem.draw(emblem.resolve(Text(Image(sign: "crown.fill")).font(.system(size: r * 0.8, weight: .bold))
            .foregroundStyle(Color(red: 0.38, green: 0.03, blue: 0.02))), at: seal)
    }
}

extension BoardFXPainter {
    static func ribbonName(_ string: String, size: CGFloat) -> Text {
        Text(string).font(.plaque(size, .heavy))
            .foregroundStyle(Color(red: 0.2, green: 0.1, blue: 0.04))
    }
}

/// How a ribbon banner's name fits its face, measured once per name and face width (in half points). The ribbon
/// unrolls over many frames and used to re-measure the name at up to ten sizes on every one of them (Instruments,
/// 2026-10-18). Only the Canvas on the main thread uses it.
enum RibbonFit {
    static let bounds = CGSize(width: 2000, height: 60)
    private struct Key: Hashable { let title: String; let halfPoints: Int }
    private static var fits: [Key: (size: CGFloat, text: String)] = [:]
    private static var naturals: [String: CGFloat] = [:]

    /// The name at 19 pt, as wide as it would like to be.
    static func natural(_ title: String, measure: (String, CGFloat) -> CGFloat) -> CGFloat {
        if let width = naturals[title] { return width }
        if naturals.count > 256 { naturals.removeAll() }
        let width = measure(title, 19)
        naturals[title] = width
        return width
    }

    /// The largest size from 19 down to 10 at which the name fits `face`, then shortened with an ellipsis if even 10 is
    /// too wide.
    static func fit(_ title: String, face: CGFloat, measure: (String, CGFloat) -> CGFloat) -> (size: CGFloat, text: String) {
        let key = Key(title: title, halfPoints: Int((face * 2).rounded(.down)))
        if let fit = fits[key] { return fit }
        let limit = CGFloat(key.halfPoints) / 2
        var size: CGFloat = 19
        var shown = title
        var width = measure(shown, size)
        while width > limit && size > 10 {
            size -= 1
            width = measure(shown, size)
        }
        while width > limit && shown.count > 4 {
            shown = String(shown.dropLast(2)).trimmingCharacters(in: .whitespaces) + "…"
            width = measure(shown, size)
        }
        if fits.count > 1024 { fits.removeAll() }
        fits[key] = (size, shown)
        return (size, shown)
    }
}
