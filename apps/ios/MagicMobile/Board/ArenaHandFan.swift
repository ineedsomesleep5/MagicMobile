import Observation
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// What the finger does in the hand: the card that stands up out of it, and the one held to be read. Only the hand and the reader
/// watch which card it is, so going from card to card never draws the table again (Caleb, 2027-01-01: swiping along the hand and
/// holding a card weren't smooth; each card passed redrew the whole board, and each card read the whole app).
@MainActor @Observable
final class ArenaHandFocus {
    var lifted: String? { didSet { if (lifted != nil) != isLifted { isLifted = lifted != nil } } }
    var reading: ZoneCard? {
        didSet {
            guard (reading != nil) != isReading else { return }
            isReading = reading != nil
            // Smart pass waits while a card is read.
            BoardPresentationHold.shared.reading = isReading
        }
    }
    private(set) var isLifted = false
    private(set) var isReading = false
    /// The cards around the finger: their large pictures are read before one of them is held.
    var near: [ZoneCard] = []
}

/// The Arena board's hand, the reference game's way (Caleb, 2026-10-20): it rests tucked along the bottom edge with only
/// the cards' tops showing (in portrait, behind the front rail). A touch or a slide along the hand pops up the card under
/// the finger while the rest stay tucked; a second tap plays it, and carrying it up off the hand and onto the table
/// plays it too. A hold magnifies the card under the finger and follows it along the hand. (Where the layout allows it,
/// a tap opens the hand into a raised fan instead; neither layout does today.) A card you draw flies off the top of your deck, shows itself, then joins the fan.
struct ArenaHandFan: View {
    let cards: [ZoneCard]
    /// Playable cards from your graveyard or exile (ArenaExtraHand): the end of the fan, shimmering, with their zone.
    var extraCards: [ZoneCard] = []
    let legalActions: [LegalAction]
    let pendingCardInstanceId: String?
    let canvas: ArenaCanvas
    let posture: ArenaHandPosture
    @Binding var inspectedCard: ZoneCard?
    @Binding var interactionState: GameBoardInteractionState
    @Binding var isOverPlayerDropZone: Bool
    let focus: ArenaHandFocus
    /// A spectator's stand-in: their hand stays hidden and only its size shows.
    var hiddenCount: Int? = nil
    /// How many cards your library has: a card that comes while it stays as it was didn't come from there.
    let library: Int
    let raise: () -> Void
    /// Puts an opened hand back down (after a card is played from it).
    var lower: () -> Void = {}
    let onDropFeedback: (String) -> Void
    let onActionChoice: ([LegalAction], String) -> Void
    let runAction: (LegalAction) -> Void
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.holdCardInspection) private var inspection
    @Environment(\.look) private var look
    @Environment(\.cardDesign) private var design
    private var liftedCardID: String? {
        get { focus.lifted }
        nonmutating set { if focus.lifted != newValue { focus.lifted = newValue } }
    }
    @State private var dragging: (id: String, start: CGPoint, offset: CGSize)?
    /// The spread row's swipe, in design points from its first card.
    /// Pictures only: MAGICMOBILE_ARENA_HAND=spread-end starts at the last card.
    @State private var spreadScroll: CGFloat = ProcessInfo.processInfo.environment["MAGICMOBILE_ARENA_HAND"] == "spread-end" ? 10_000 : 0
    /// A touch on the spread row: where it began and the swipe then; sideways it swipes the row, up it carries the card.
    @State private var spreadTouch: (start: CGPoint, scroll: CGFloat, swiping: Bool)?
    /// A slide over the resting or popped hand: where it began, and whether it turned out to be a sideways scrub.
    @State private var restTouch: (start: CGPoint, scrubbing: Bool)?
    /// The card this touch stood up, and the one that stood before it.
    @State private var stoodUp: (id: String, before: String?)?
    /// Where a hold began: pulled up off the hand, the held card is carried like a drag.
    @State private var holdStart: CGPoint?
    @State private var known: ArenaHeldCards?
    @Environment(\.boardFXCardMotion) private var motion
    /// Cards on their way in from the deck: 0 at the deck, 1 on show, 2 home in the fan.
    @State private var arrivals: [String: Int] = [:]

    private var layout: ArenaLayout { canvas.layout }
    private var cardSize: CGSize { canvas.size(layout.hand.card) }

    var body: some View {
        ZStack {
            if let hiddenCount {
                hiddenFan(count: hiddenCount)
            } else {
                if posture == .spread, let grid = ArenaHandFanLayout.spread(count: cards.count + extraCards.count, hand: layout.hand) {
                    // A soft shade under the spread cards, so the table behind doesn't read through the gaps.
                    let top = canvas.y(grid.top) - canvas.length(10)
                    let bottom = layout.railTop.map { canvas.y($0) } ?? canvas.screen.height
                    LinearGradient(colors: [.black.opacity(0), .black.opacity(0.55), .black.opacity(0.62)], startPoint: .top, endPoint: .bottom)
                        .frame(width: canvas.screen.width, height: max(0, bottom - top))
                        .position(x: canvas.screen.width / 2, y: (top + bottom) / 2)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                        .accessibilityHidden(true)
                    if grid.maxScroll > 0 {
                        // Where the row is swiped to, as the reference's hand shows it: a thin track over the row.
                        let track = canvas.length(90)
                        let thumb = track * grid.width / grid.contentWidth
                        ZStack(alignment: .leading) {
                            Capsule().fill(ArenaMenuStyle.veil(0.18)).frame(width: track, height: 3)
                            Capsule().fill(ArenaMenuStyle.gold).frame(width: thumb, height: 3)
                                .offset(x: (track - thumb) * min(1, max(0, spreadScroll / grid.maxScroll)))
                        }
                        .position(x: canvas.screen.width / 2, y: canvas.y(grid.top) - canvas.length(2))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
                ForEach(Array((cards + extraCards).enumerated()), id: \.element.id) { index, card in
                    handCard(card, index: index, extra: index >= cards.count)
                }
                if !(cards + extraCards).isEmpty {
                    // One surface for the whole touch, in the screen's own points: the fan's strip and, over its whole picture, the
                    // popped card (Caleb, 2026-10-21: it couldn't be dragged from its top). The table around them keeps its touches.
                    let band = touchBand
                    touchSurface([band, liftedFrame].compactMap { $0 }, band: band).zIndex(1500)
                }
                if let dragging, let card = (cards + extraCards).first(where: { $0.id == dragging.id }) {
                    dragPreview(card, start: dragging.start, offset: dragging.offset)
                }
            }
        }
        .frame(width: canvas.screen.width, height: canvas.screen.height)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("board.hand.scroll")
        .onChange(of: held, initial: true) { _, now in noteArrivals(now) }
        .onChange(of: (cards + extraCards).map(\.id)) { _, ids in
            if let dragging, !ids.contains(dragging.id) { self.dragging = nil; isOverPlayerDropZone = false }
            if let liftedCardID, !ids.contains(liftedCardID) { self.liftedCardID = nil }
            if let card = focus.reading, !ids.contains(card.id) { stopReading() }
        }
        .onChange(of: posture) { _, now in
            if now == .resting { liftedCardID = nil }
            if now != .spread { spreadScroll = 0 }
        }
        .onChange(of: cards.count + extraCards.count) { _, count in
            spreadScroll = min(spreadScroll, ArenaHandFanLayout.spread(count: count, hand: layout.hand)?.maxScroll ?? 0)
        }
    }

    // MARK: Cards

    private func slot(_ index: Int) -> ArenaHandSlot {
        let design = ArenaHandFanLayout.slot(index: index, count: cards.count + extraCards.count, posture: posture, hand: layout.hand,
                                             scroll: spreadScroll)
        return ArenaHandSlot(center: canvas.point(design.center), rotation: design.rotation, scale: design.scale)
    }

    @ViewBuilder
    private func handCard(_ card: ZoneCard, index: Int, extra: Bool) -> some View {
        let playable = GameBoardInteractionState.legalPlayActions(for: card, actions: legalActions)
        let lifted = liftedCardID == card.id
        let home = slot(index)
        // Its first frame is drawn before `noteArrivals` hears of it: it must be on the library then, not already in the hand.
        let arrival = arrivals[card.id] ?? (arriving.contains(card.id) ? 0 : nil)
        let position = arrival.map { arrivalPoint($0, home: home) } ?? liftedPoint(home, lifted: lifted)
        let scale = arrival.map { arrivalScale($0, home: home) } ?? (lifted ? liftedScale : home.scale)
        ArenaHandFace(card: card, pending: pendingCardInstanceId == card.instanceId, land: playable.contains { $0.type == "play_land" },
                      spell: playable.contains { $0.type == "cast_spell" }, size: cardSize)
            .equatable()
            // Off the library it is still face down, and turns over on its way.
            .modifier(ArenaDealtCard(face: arrival == 0 ? 0 : 1, width: cardSize.width))
            .overlay(alignment: .top) {
                // The card shows its own cost; one that came without it (played from another zone) takes the action's.
                if (card.card.manaCost ?? "").isEmpty, let cost = playable.first?.manaCost, !crowded || lifted || posture == .spread,
                   design.fullArt(look) || !costStandsBeside(index) {
                    HandManaCost(cost: cost)
                        .offset(y: -14).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topLeading) {
                // The next card covers the printed cost, so it stands down the left edge. Where the printed one shows (the last card,
                // a lifted one, the spread hand) there is no second (Caleb, 2026-12-31).
                // Our own card has its cost down the side already.
                if !design.fullArt(look), costStandsBeside(index), !card.card.isLand {
                    LookCostStrip(cost: (card.card.manaCost ?? "").isEmpty ? playable.first?.manaCost : card.card.manaCost, cardWidth: cardSize.width)
                }
            }
            .overlay { if extra { ArenaExtraCardShimmer(zone: playable.first?.sourceZone ?? "") } }
            // Where a lesson's coach can ring this card (LessonViews.swift).
            .anchorPreference(key: PortraitCardBoundsKey.self, value: .bounds) { ["hand:" + card.instanceId: $0] }
            .scaleEffect(scale)
            .rotationEffect(.degrees(lifted || arrival != nil ? 0 : home.rotation), anchor: .bottom)
            .opacity(dragging?.id == card.id ? 0 : 1)
            // One that comes back from a pile or from the table is here when its flight is.
            .modifier(BoardFXMoves(moves: [], hidden: motion.landings[card.instanceId].map { [$0] } ?? []))
            .position(position)
            .zIndex(lifted ? 900 : arrival == 1 ? 950 : Double(index))
            .animation(reduceMotion ? nil : postureAnimation, value: posture)
            // Up with a little spring, back down without one.
            .animation(reduceMotion ? nil : lifted ? .spring(response: 0.24, dampingFraction: 0.76) : .smooth(duration: 0.2), value: lifted)
            .animation(reduceMotion ? nil : .easeInOut(duration: arrival == 1 ? 0.42 : 0.22), value: arrival)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(extra ? "\(card.card.name), playable from your \(playable.first?.sourceZone ?? "zone")" : card.card.name)
            .accessibilityHint("Tap to open the hand or lift the card, tap again to play. Hold to inspect. Slide along the hand, then up onto the table to play.")
            .accessibilityAction { inspectedCard = card }
            .accessibilityAction(named: "Inspect card") { inspectedCard = card }
            .accessibilityAction(named: "Play card") { play(card) }
            .accessibilityIdentifier(card.accessibilityIdentifier(zoneName: "Hand"))
    }

    /// The card after this one lies over its printed cost.
    private func costStandsBeside(_ index: Int) -> Bool {
        let all = cards + extraCards
        guard posture != .spread, index + 1 < all.count, all[index].id != liftedCardID else { return false }
        return all[index + 1].id != dragging?.id
    }

    /// Up: a quick ease-out with a small overshoot; down: a quicker ease-in (the reference's 0.22 s and 0.18 s).
    private var postureAnimation: Animation {
        posture != .resting ? .timingCurve(0.2, 0.9, 0.3, 1.12, duration: posture == .spread ? 0.28 : 0.22)
            : .timingCurve(0.5, 0, 0.75, 0.4, duration: 0.18)
    }

    /// A lifted card from a raised hand grows to read; one popped out of the tucked hand shows whole, a little larger.
    private var liftedScale: CGFloat {
        if posture == .spread { return slot(0).scale * 1.1 }
        return posture == .raised ? 1.24 : crowded ? 1.3 : 1.18
    }

    /// Past eight cards the fan is crowded: costs show only on the popped card, which pops larger.
    private var crowded: Bool { cards.count + extraCards.count > 8 }

    private func liftedPoint(_ home: ArenaHandSlot, lifted: Bool) -> CGPoint {
        guard lifted else { return home.center }
        // A spread card is already whole: it only rises a little.
        let rise = canvas.length(posture == .spread ? 14 : posture == .raised ? layout.hand.lift : layout.hand.liftDown)
        // Never below the point where the whole card clears the bottom edge.
        let floor = posture == .resting ? canvas.liftFloor : nil
        let highest = (floor ?? canvas.screen.height - canvas.length(8)) - cardSize.height * liftedScale / 2
        return CGPoint(x: home.center.x, y: min(home.center.y - rise, highest))
    }

    /// The fan's touch surface: every card's home frame, down to the layout's touch line.
    private var touchBand: CGRect {
        let count = cards.count + extraCards.count
        let frames = (0..<count).map { index -> CGRect in
            let home = slot(index)
            let size = CGSize(width: cardSize.width * home.scale, height: cardSize.height * home.scale)
            return CGRect(x: home.center.x - size.width / 2, y: home.center.y - size.height / 2, width: size.width, height: size.height)
        }
        guard let first = frames.first else { return .zero }
        let union = frames.dropFirst().reduce(first) { $0.union($1) }
        let bottom = min(canvas.screen.height, layout.hand.touchBottom.map { canvas.y($0) } ?? canvas.screen.height)
        return CGRect(x: union.minX, y: union.minY, width: union.width, height: max(0, bottom - union.minY))
    }

    /// A card popped out of the hand, where it shows now.
    private func liftedFrame(_ index: Int) -> CGRect {
        let center = liftedPoint(slot(index), lifted: true)
        let size = CGSize(width: cardSize.width * liftedScale, height: cardSize.height * liftedScale)
        return CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }

    private var liftedFrame: CGRect? {
        guard let liftedCardID, let index = (cards + extraCards).firstIndex(where: { $0.id == liftedCardID }) else { return nil }
        return liftedFrame(index)
    }

    private func touchSurface(_ areas: [CGRect], band: CGRect) -> some View {
        ArenaHandTouch(areas: areas, down: { touched(at: $0) }, tap: { tapped(at: $0) },
                       hold: { held(at: $0) }, holdEnded: { endHold(at: $0, cancelled: $1) },
                       pan: { panned(to: $0, band: band) }, panEnded: { panEnded(at: $0, cancelled: $1) },
                       panStart: { panStarted(at: $0) }, lost: { letGo() })
            .contentShape(ArenaTouchAreas(areas: areas))
            .accessibilityHidden(true)
    }

    /// The card under a point: of the cards whose home slot spans its x, the top one (each card lies over the one before).
    private func card(at point: CGPoint) -> ZoneCard? {
        let all = cards + extraCards
        guard !all.isEmpty else { return nil }
        if posture == .spread { return spreadCard(at: point) }
        let homes = all.indices.map { slot($0) }
        if let liftedCardID, let index = all.firstIndex(where: { $0.id == liftedCardID }),
           abs(point.x - homes[index].center.x) <= cardSize.width * liftedScale / 2,
           point.y >= liftedPoint(homes[index], lifted: true).y - cardSize.height * liftedScale / 2 {
            return all[index]
        }
        if let index = all.indices.last(where: { abs(point.x - homes[$0].center.x) <= cardSize.width * homes[$0].scale / 2 }) {
            return all[index]
        }
        return all.indices.min { abs(point.x - homes[$0].center.x) < abs(point.x - homes[$1].center.x) }.map { all[$0] }
    }

    /// The spread hand's card under a point: its whole picture, the popped one first; else the nearest card.
    private func spreadCard(at point: CGPoint) -> ZoneCard? {
        let all = cards + extraCards
        if let liftedCardID, let index = all.firstIndex(where: { $0.id == liftedCardID }), liftedFrame(index).contains(point) {
            return all[index]
        }
        func frame(_ index: Int) -> CGRect {
            let home = slot(index)
            let size = CGSize(width: cardSize.width * home.scale, height: cardSize.height * home.scale)
            return CGRect(x: home.center.x - size.width / 2, y: home.center.y - size.height / 2, width: size.width, height: size.height)
        }
        if let index = all.indices.first(where: { frame($0).insetBy(dx: -3, dy: -10).contains(point) }) { return all[index] }
        return all.indices.min { hypot(point.x - slot($0).center.x, point.y - slot($0).center.y)
            < hypot(point.x - slot($1).center.x, point.y - slot($1).center.y) }.map { all[$0] }
    }

    /// The card a slide along the hand is over: each card owns the strip of it that shows, measured at the finger's
    /// height along its tilt, so a slide moves one card at a time however high or low the finger runs. A popped card's
    /// larger picture is ignored here (it covered its neighbours and made a slide skip them), and the finger has to pass
    /// a few points into the next strip before the pop moves on.
    private func scrubCard(at point: CGPoint) -> ZoneCard? {
        let all = cards + extraCards
        guard !all.isEmpty else { return nil }
        let homes = all.indices.map { slot($0) }
        func left(_ index: Int) -> CGFloat {
            let home = homes[index]
            let angle = home.rotation * .pi / 180
            // rotationEffect turns each card about the bottom of its frame.
            let pivotY = home.center.y + cardSize.height / 2
            let centerline = home.center.x + (pivotY - point.y) * CGFloat(tan(angle))
            return centerline - cardSize.width * home.scale / 2 / CGFloat(max(0.5, cos(angle)))
        }
        let index = all.indices.last { left($0) <= point.x } ?? 0
        if let liftedCardID, let current = all.firstIndex(where: { $0.id == liftedCardID }), current != index {
            let margin = canvas.length(6)
            let next = current + 1 < all.count ? left(current + 1) : .infinity
            if point.x >= left(current) - margin && point.x < next + margin { return all[current] }
        }
        return all[index]
    }

    private func hiddenFan(count: Int) -> some View {
        ForEach(0..<min(count, 12), id: \.self) { index in
            let design = ArenaHandFanLayout.slot(index: index, count: min(count, 12), posture: .resting, hand: layout.hand)
            ArenaCardBack()
                .frame(width: cardSize.width, height: cardSize.height)
                .scaleEffect(design.scale)
                .rotationEffect(.degrees(design.rotation), anchor: .bottom)
                .position(canvas.point(design.center))
        }
        .accessibilityElement()
        .accessibilityLabel(count == 1 ? "1 card in hand" : "\(count) cards in hand")
    }

    // MARK: Taps and drags

    /// The card under the finger stands up as the finger lands on it, not when it leaves. (The spread row waits: there a touch may
    /// be a swipe.)
    private func touched(at point: CGPoint) {
        stoodUp = nil
        noteNear(point)
        guard posture != .spread, !(posture == .resting && layout.hand.opensOnTap), let card = card(at: point), liftedCardID != card.id else { return }
        stoodUp = (card.id, liftedCardID)
        liftedCardID = card.id
        GameHaptics.selection()
    }

    /// The system took the touch (a swipe home): as it was before.
    private func letGo() {
        if let stoodUp, liftedCardID == stoodUp.id { liftedCardID = stoodUp.before }
        stoodUp = nil
    }

    private func tapped(at point: CGPoint) {
        guard let card = card(at: point) else { return }
        if stoodUp?.id == card.id {
            GameAudio.shared.play(.cardPickup)
        } else if liftedCardID == card.id {
            play(card)
        } else if posture == .resting && layout.hand.opensOnTap {
            raise()
        } else {
            liftedCardID = card.id
            GameAudio.shared.play(.cardPickup)
            GameHaptics.selection()
        }
        stoodUp = nil
    }

    /// A hold magnifies the card under the finger; sliding while holding moves the magnifier along the hand. Pulled up
    /// off the hand, the held card is picked up and carried (Caleb, 2026-10-25: a press that paused before the drag never
    /// carried, most of all on the spread hand's large cards).
    private func held(at point: CGPoint) {
        if var current = dragging {
            current.offset = CGSize(width: point.x - current.start.x, height: point.y - current.start.y)
            dragging = current
            noteDropZone(canvas.drops(at: point, from: current.start))
            return
        }
        let start = holdStart ?? point
        if holdStart == nil { holdStart = point }
        if start.y - point.y >= canvas.length(36), let card = focus.reading ?? card(at: start) {
            stopReading()
            carry(card, from: start, to: point)
            return
        }
        guard let card = posture == .spread ? spreadCard(at: point) : scrubCard(at: point), focus.reading?.id != card.id else { return }
        if focus.reading == nil { inspection?.begin(animated: true) { focus.reading = nil } }
        noteNear(point)
        focus.reading = card
        // The one being read is the one that stands up.
        if posture != .spread { liftedCardID = card.id }
        GameHaptics.selection()
    }

    /// A hold that carried its card plays it where it lands, as a drag does; otherwise the magnifier closes, and a card that stood
    /// up only to be read lies down again (or the next tap would play it).
    private func endHold(at point: CGPoint, cancelled: Bool) {
        holdStart = nil
        if dragging != nil { return panEnded(at: point, cancelled: cancelled) }
        stopReading()
        if posture != .spread { liftedCardID = stoodUp?.before }
        stoodUp = nil
    }

    private func stopReading() {
        if focus.reading != nil { if let inspection { inspection.end() } }
        if focus.reading != nil { focus.reading = nil }
    }

    /// The finger's card and its neighbours: their large pictures are made ready.
    private func noteNear(_ point: CGPoint) {
        let all = cards + extraCards
        guard let card = posture == .spread ? spreadCard(at: point) : scrubCard(at: point), let index = all.firstIndex(where: { $0.id == card.id }) else { return }
        let near = Array(all[max(0, index - 2)...min(all.count - 1, index + 2)])
        if focus.near.map(\.id) != near.map(\.id) { focus.near = near }
    }

    private func noteDropZone(_ over: Bool) { if isOverPlayerDropZone != over { isOverPlayerDropZone = over } }

    /// The card leaves the hand and follows the finger.
    private func carry(_ card: ZoneCard, from start: CGPoint, to point: CGPoint) {
        GameAudio.shared.play(.cardPickup)
        liftedCardID = nil
        stoodUp = nil
        dragging = (card.id, start, CGSize(width: point.x - start.x, height: point.y - start.y))
        noteDropZone(canvas.drops(at: point, from: start))
        interactionState.mode = .draggingCard(cardId: card.instanceId,
                                              legalActionIds: GameBoardInteractionState.legalPlayActions(for: card, actions: legalActions).map(\.id))
    }

    private func play(_ card: ZoneCard) {
        liftedCardID = nil
        switch DragCastDropResolver.resolve(card: card, legalActions: legalActions, droppedInPlayArea: true) {
        case let .submit(action):
            interactionState.mode = .awaitingCastSnapshot(actionId: action.id)
            if action.type == "cast_spell" { GameAudio.shared.play(.cardPlay) }
            runAction(action)
            lower()
        case let .requiresChoice(actions, message):
            onActionChoice(actions, message)
        case let .rejected(message):
            onDropFeedback(message)
            GameHaptics.warning()
        case .ignored:
            break
        }
    }

    /// Along the hand the card under the finger pops up; carried up off the hand, that card is picked up and follows the
    /// finger until it is dropped.
    private func panned(to point: CGPoint, band: CGRect) {
        let all = cards + extraCards
        if var current = dragging {
            current.offset = CGSize(width: point.x - current.start.x, height: point.y - current.start.y)
            dragging = current
            noteDropZone(canvas.drops(at: point, from: current.start))
            return
        }
        // Spread, every card shows whole: a sideways swipe moves the row, a slide up carries the card it starts on.
        if posture == .spread, var touch = spreadTouch {
            let dx = point.x - touch.start.x, dy = point.y - touch.start.y
            // Decide nothing until the finger has moved, or 0 >= 0 locks every drag into a swipe (Caleb, 2026-10-25: cards
            // couldn't be carried).
            if !touch.swiping && hypot(dx, dy) < canvas.length(6) { return }
            if touch.swiping || abs(dx) >= abs(dy) || dy > 0 {
                touch.swiping = true
                spreadTouch = touch
                let maxScroll = ArenaHandFanLayout.spread(count: all.count, hand: layout.hand)?.maxScroll ?? 0
                spreadScroll = min(max(touch.scroll - dx / max(canvas.scale, 0.01), 0), maxScroll)
                return
            }
            guard let card = spreadCard(at: touch.start) else { return }
            spreadTouch = nil
            carry(card, from: touch.start, to: point)
            return
        }
        // A slide that sets off upward carries the card it began on (an Android tester, 2026-10-26: on a thin card the climb
        // through the fan scrubbed onto a neighbour, which was then carried instead); one that sets off sideways scrubs.
        if let touch = restTouch, !touch.scrubbing {
            let dx = point.x - touch.start.x, dy = point.y - touch.start.y
            if hypot(dx, dy) < canvas.length(6) { return }
            if dy < 0, abs(dy) > abs(dx), let card = card(at: touch.start) {
                restTouch = nil
                carry(card, from: touch.start, to: point)
                return
            }
            restTouch = (touch.start, true)
        }
        if point.y >= band.minY - canvas.length(12) {
            guard let card = scrubCard(at: point), liftedCardID != card.id else { return }
            liftedCardID = card.id
            GameHaptics.selection()
            return
        }
        let popped = liftedCardID.flatMap { id in all.first { $0.id == id } }
        guard let card = popped ?? card(at: CGPoint(x: point.x, y: band.midY)) else { return }
        carry(card, from: point, to: point)
    }

    /// Where a slide began (before the recogniser's own threshold): the spread row decides from it whether it swipes or
    /// carries.
    private func panStarted(at point: CGPoint) {
        spreadTouch = posture == .spread ? (point, spreadScroll, false) : nil
        restTouch = posture == .spread ? nil : (point, false)
    }

    /// A slide that never left the hand leaves its card popped up; a carried card plays if it lands on the table.
    private func panEnded(at point: CGPoint, cancelled: Bool) {
        stoodUp = nil
        spreadTouch = nil
        restTouch = nil
        guard let current = dragging, let card = (cards + extraCards).first(where: { $0.id == current.id }) else { return }
        let dropped = !cancelled && canvas.drops(at: point, from: current.start)
        dragging = nil
        noteDropZone(false)
        guard dropped else {
            interactionState.mode = .idle
            return
        }
        switch DragCastDropResolver.resolve(card: card, legalActions: legalActions, droppedInPlayArea: true) {
        case .ignored:
            interactionState.mode = .idle
        case let .rejected(message):
            onDropFeedback(message)
            interactionState.mode = .idle
        case let .requiresChoice(actions, message):
            onDropFeedback(message)
            onActionChoice(actions, message)
            interactionState.mode = .idle
        case let .submit(action):
            interactionState.mode = .awaitingCastSnapshot(actionId: action.id)
            if action.type == "cast_spell" { GameAudio.shared.play(.cardPlay) }
            runAction(action)
            lower()
        }
    }

    /// The dragged card follows the finger, half again its size, leaning with the drag; over the table it settles a
    /// little smaller, the way the reference's card shrinks toward the stack.
    private func dragPreview(_ card: ZoneCard, start: CGPoint, offset: CGSize) -> some View {
        let finger = CGPoint(x: start.x + offset.width, y: start.y + offset.height)
        let over = canvas.drops(at: finger, from: start)
        let actions = GameBoardInteractionState.legalPlayActions(for: card, actions: legalActions)
        return CardTile(card: card, selected: false, legal: actions.contains { $0.type == "play_land" },
                        castOffered: actions.contains { $0.type == "cast_spell" }, zoneName: "Hand",
                        width: cardSize.width, height: cardSize.height)
            .scaleEffect(over ? 1.38 : 1.5)
            .rotationEffect(.degrees(max(-12, min(12, Double(offset.width) * 0.06))))
            .shadow(color: (over && !actions.isEmpty ? TavernPalette.ember : .black).opacity(0.7), radius: over ? 16 : 10, y: 8)
            .position(x: finger.x, y: finger.y - 10)
            .zIndex(2000)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: Draws

    /// A card that joins the hand after the opening hand flies in from the deck. Several at once (a new hand, a big draw)
    /// just slide in.
    private var held: ArenaHeldCards { ArenaHeldCards(ids: cards.map(\.id), library: library) }
    private var arriving: [String] { reduceMotion ? [] : held.drawn(since: known) }

    private func noteArrivals(_ now: ArenaHeldCards) {
        let new = reduceMotion ? [] : now.drawn(since: known)
        known = now
        guard !new.isEmpty else { return }
        // Up to three are shown one by one; a new hand is dealt straight into the fan.
        let each = new.count <= 3
        for (offset, id) in new.enumerated() {
            arrivals[id] = 0
            let delay = Double(offset) * (each ? 0.25 : 0.06)
            Task { @MainActor in
                try? await BoardFXTime.sleep(delay + 0.02)
                if each {
                    arrivals[id] = 1
                    try? await BoardFXTime.sleep(0.5 + 0.4)
                }
                arrivals[id] = 2
                try? await BoardFXTime.sleep(0.24)
                arrivals[id] = nil
            }
        }
    }

    private func arrivalPoint(_ phase: Int, home: ArenaHandSlot) -> CGPoint {
        switch phase {
        case 0: return canvas.point(layout.viewerLibrary)
        case 1: return canvas.point(CGPoint(x: layout.draw.midX, y: layout.draw.midY))
        default: return home.center
        }
    }

    private func arrivalScale(_ phase: Int, home: ArenaHandSlot) -> CGFloat {
        switch phase {
        case 0: return layout.viewerPile.width / layout.hand.card.width
        case 1: return layout.draw.width / layout.hand.card.width
        default: return home.scale
        }
    }
}

/// A card that comes off a library: its back at 0, its face at 1, turned over in between. At rest it is the card itself.
struct ArenaDealtCard: ViewModifier, Animatable {
    var face: Double
    let width: CGFloat

    var animatableData: Double {
        get { face }
        set { face = newValue }
    }

    func body(content: Content) -> some View {
        let turn = BoardFXTurnOver(face)
        content.opacity(turn.showsBack ? 0 : 1)
            .overlay { if turn.showsBack { ArenaCardBack().frame(width: width, height: width * 88 / 63) } }
            .rotation3DEffect(.degrees(turn.angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
    }
}

/// A hand card's picture, drawn again when the card or its glow changes and not each time a card stands up or lies down.
private struct ArenaHandFace: View, Equatable {
    let card: ZoneCard
    let pending: Bool
    let land: Bool
    let spell: Bool
    let size: CGSize

    var body: some View {
        CardTile(card: card, selected: false, pending: pending, legal: land, castOffered: spell, zoneName: "Hand", width: size.width, height: size.height)
    }
}

/// Where the hand takes touches.
private struct ArenaTouchAreas: Shape {
    let areas: [CGRect]
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for area in areas { path.addRect(area) }
        return path
    }
}

/// One touch surface over the whole fan, as large as the board and live only in `areas`, so it never moves under the finger. The
/// touch is told as it lands; then it is a tap, a hold (0.28 s, which goes on telling where the finger is), or a slide from the
/// moment the finger has moved a little. Points are in the surface's space, the screen's points.
struct ArenaHandTouch: UIViewRepresentable {
    let areas: [CGRect]
    var down: (CGPoint) -> Void = { _ in }
    var tap: (CGPoint) -> Void
    var hold: (CGPoint) -> Void
    /// Where the hold ended, and whether the system cancelled it.
    var holdEnded: (CGPoint, Bool) -> Void
    var pan: (CGPoint) -> Void
    var panEnded: (CGPoint, Bool) -> Void
    /// Where a slide began, told once before its first move.
    var panStart: (CGPoint) -> Void = { _ in }
    /// The system took a touch that was neither held nor slid yet.
    var lost: () -> Void = {}

    func makeUIView(context: Context) -> TouchView { TouchView(self) }
    func updateUIView(_ view: TouchView, context: Context) { view.touch.report = self }

    final class TouchView: UIView {
        let touch: Recognizer

        init(_ report: ArenaHandTouch) {
            touch = Recognizer(report)
            super.init(frame: .zero)
            backgroundColor = .clear
            isAccessibilityElement = false
            addGestureRecognizer(touch)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { touch.report.areas.contains { $0.contains(point) } }
    }

    /// Follows the first finger from the moment it lands. A system recogniser would wait ten points before it told of a slide.
    final class Recognizer: UIGestureRecognizer {
        enum Stage { case idle, down, held, sliding }
        static let holdAfter: TimeInterval = 0.28
        /// A finger that lies still wanders less than this.
        static let slop: CGFloat = 6

        var report: ArenaHandTouch
        private(set) var stage = Stage.idle
        private var finger: UITouch?
        private var start = CGPoint.zero, last = CGPoint.zero
        private var holding: Timer?

        init(_ report: ArenaHandTouch) {
            self.report = report
            super.init(target: nil, action: nil)
            delaysTouchesEnded = false
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard finger == nil, let touch = touches.first else { return touches.forEach { ignore($0, for: event) } }
            touches.filter { $0 !== touch }.forEach { ignore($0, for: event) }
            finger = touch
            start = touch.location(in: view)
            last = start
            stage = .down
            state = .began
            report.down(start)
            // In the common modes, or it would wait while anything on the board scrolls.
            let timer = Timer(timeInterval: Self.holdAfter, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.stage == .down else { return }
                    self.stage = .held
                    self.report.hold(self.last)
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            holding = timer
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let finger, touches.contains(finger) else { return }
            last = finger.location(in: view)
            if stage == .down, hypot(last.x - start.x, last.y - start.y) >= Self.slop {
                holding?.invalidate()
                stage = .sliding
                report.panStart(start)
            }
            state = .changed
            switch stage {
            case .held: report.hold(last)
            case .sliding: report.pan(last)
            case .down, .idle: break
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let finger, touches.contains(finger) else { return }
            last = finger.location(in: view)
            finish(cancelled: false)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let finger, touches.contains(finger) else { return }
            finish(cancelled: true)
        }

        private func finish(cancelled: Bool) {
            let stage = stage
            clear()
            switch stage {
            case .down: if cancelled { report.lost() } else { report.tap(last) }
            case .held: report.holdEnded(last, cancelled)
            case .sliding: report.panEnded(last, cancelled)
            case .idle: break
            }
            state = cancelled ? .cancelled : .ended
        }

        /// Reset with a finger still down (the view went, or was turned off): the touch is over.
        override func reset() {
            super.reset()
            if stage != .idle { finishQuietly() }
        }

        private func finishQuietly() {
            let stage = stage
            clear()
            switch stage {
            case .down: report.lost()
            case .held: report.holdEnded(last, true)
            case .sliding: report.panEnded(last, true)
            case .idle: break
            }
        }

        private func clear() {
            holding?.invalidate()
            holding = nil
            finger = nil
            stage = .idle
        }
    }
}

/// The card held in the hand, large over the dimmed table. It grows out of the hand, follows the finger from card to card in place,
/// and goes as the finger lifts. It alone is drawn again for each card.
struct ArenaHandReader: View {
    let focus: ArenaHandFocus
    let size: CGSize
    let center: CGPoint
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // The large pictures around the finger, read before they are held. Draws nothing.
            ForEach(focus.near.filter { NativeCardArtworkPolicy.permitsLookup(card: $0) }) { card in
                NativeCardArtworkView(card: card, variant: .inspection) { _, _ in Color.clear }
                    .frame(width: 1, height: 1).clipped().opacity(0).accessibilityHidden(true)
            }
            if let card = focus.reading {
                ArenaDim.color.opacity(0.45).ignoresSafeArea().transition(.opacity)
                CardInspector(card: card)
                    .frame(width: size.width, height: size.height)
                    .position(center)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.7, anchor: .bottom).combined(with: .opacity))
            }
        }
        .allowsHitTesting(false)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.26, dampingFraction: 0.84), value: focus.isReading)
    }
}

/// What the table does about the hand without being drawn again: the arrows and plates go while a card is read.
struct ArenaQuietWhileReading: ViewModifier {
    let focus: ArenaHandFocus
    func body(content: Content) -> some View { content.opacity(focus.isReading ? 0 : 1) }
}

/// An arrow from one side of the table to the other runs beneath the row of words and buttons between them.
struct ArenaUnderTheRow: ViewModifier {
    let row: [CGRect]
    func body(content: Content) -> some View {
        if row.isEmpty { content } else {
            content.mask {
                ZStack(alignment: .topLeading) {
                    Color.black.padding(-300)
                    ForEach(Array(row.enumerated()), id: \.offset) { _, part in
                        RoundedRectangle(cornerRadius: 10).frame(width: part.width, height: part.height).offset(x: part.minX, y: part.minY).blur(radius: 3)
                            .blendMode(.destinationOut)
                    }
                }
                .compositingGroup()
            }
        }
    }
}

/// The hand over your portrait and the rest of your side: raised or spread, or with a card standing up out of it where no rail tucks it.
struct ArenaHandLevel: ViewModifier {
    let focus: ArenaHandFocus
    let raised: Bool
    let rail: Bool
    var stoodUp: () -> Void = {}
    func body(content: Content) -> some View {
        content.zIndex(raised || (focus.isLifted && !rail) ? 68 : 50)
            .onChange(of: focus.isLifted || focus.isReading) { _, up in if up { stoodUp() } }
    }
}

/// The hand's small arrow steps aside while a card stands up in its place: it was drawn over the card's words (phone test, 2027-01-01).
struct ArenaUnderRaisedCard: ViewModifier {
    let focus: ArenaHandFocus
    let active: Bool

    func body(content: Content) -> some View {
        let hidden = active && focus.isLifted
        content.opacity(hidden ? 0 : 1).allowsHitTesting(!hidden).accessibilityHidden(hidden)
    }
}

private extension CGPoint {
    static func + (origin: CGPoint, point: CGPoint) -> CGPoint { CGPoint(x: origin.x + point.x, y: origin.y + point.y) }
}

/// The shimmer around a card you can play from your graveyard or exile, with that zone's mark in its corner.
struct ArenaExtraCardShimmer: View {
    let zone: String

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: width * 0.06)
                    .strokeBorder(LinearGradient(colors: [Color(red: 0.75, green: 0.6, blue: 1), Color(red: 0.45, green: 0.85, blue: 1),
                                                          Color(red: 0.75, green: 0.6, blue: 1)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: max(1.5, width * 0.025))
                    .shadow(color: Color(red: 0.6, green: 0.55, blue: 1), radius: width * 0.06)
                Image(sign: zone.lowercased() == "graveyard" ? "flame.fill" : "sparkles")
                    .font(.system(size: max(9, width * 0.12), weight: .black))
                    .foregroundStyle(.white)
                    .padding(width * 0.05)
                    .background(Circle().fill(Color(red: 0.32, green: 0.22, blue: 0.55)))
                    .overlay(Circle().strokeBorder(TavernPalette.brass, lineWidth: 1))
                    .offset(x: -width * 0.06, y: -width * 0.06)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
