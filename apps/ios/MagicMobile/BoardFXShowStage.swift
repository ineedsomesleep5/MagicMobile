import SwiftUI

// How the full-screen scenes are drawn (BoardFXShow says when): the colours' pictures on the shared stage, the dark and the
// camera around the board, and the bent ring over it. All of it is a function of the time since the show began, sized by the
// tiles it happens to, and nothing of it is mounted while no show plays.

/// What the scenes need to know about the board that is on the screen. Written as the board is laid out, read while a show draws.
final class BoardFXPlaces {
    /// Every card, portrait and pile in the board's own points.
    var bounds: [String: CGRect] = [:]
    /// The players' portraits, by every id the snapshot knows them by.
    var seats: [String: CGRect] = [:]
    /// This table has scenes: one of the new looks, held upright.
    var staged = false

    func rect(_ target: BoardFXStrikeTarget) -> CGRect? {
        switch target {
        case let .card(id): return bounds[id]
        case let .player(id): return seats[id]
        case .library: return nil
        }
    }
}

extension BoardFXStage {
    /// The show of this moment and how long it has run.
    func show(_ running: [Running]) -> (item: Running, show: BoardFXShow)? {
        for item in running.reversed() { if case let .moment(.show(show)) = item.fx.event, item.t >= 0, item.t < show.length { return (item, show) } }
        return nil
    }

    /// Where something happens and how large it is there.
    func tile(_ target: BoardFXStrikeTarget) -> CGRect? {
        switch target {
        case let .card(id): return rect(id)
        case let .player(id):
            if let seat = anchors.seats[id] { return seat }
            let at = anchors.playerPoint(id)
            return CGRect(x: at.x - 30, y: at.y - 30, width: 60, height: 60)
        case .library: return nil
        }
    }

    static let scenePictures = 6

    /// The colours' pictures. Water and roots lie under the cards that fly, and so does the smoke they are lost in; light and fire stand over them.
    func scene(_ running: [Running], under: Bool) -> [Burst] {
        guard surface.strength > 0, let (item, show) = show(running), item.fx.usesMotion, show.kind.isColour else { return [] }
        let t = item.t - show.deed, life = show.colour(at: item.t), solid = surface.brightTable ? 1.0 : 0
        // The short form is the same picture, run faster.
        let pace = show.short ? 1.7 : 1.0
        guard life > 0 else { return [] }
        let marks = show.marks.prefix(Self.scenePictures).enumerated().compactMap { index, mark in tile(mark.target).map { (index: index, rect: $0, t: (t - mark.at) * pace) } }
        // One thing alone gets the larger picture.
        let size = surface.strength * (marks.count == 1 ? 1.35 : 1)
        func seed(_ index: Int) -> Double { Double((item.id &* 7 &+ index &* 13) % 89) + 0.5 }
        func picture(_ id: String, _ frame: CGRect, _ shader: Shader) -> Burst { Burst(id: "\(item.id)-\(id)", frame: frame, shader: shader) }

        switch (show.kind, under) {
        case (.white, false):
            return marks.map { mark in
                let wide = mark.rect.width * size, frame = CGRect(x: mark.rect.midX - wide * 1.5, y: 0, width: wide * 3, height: mark.rect.maxY + wide * 0.5)
                return picture("pillar\(mark.index)", frame, ShaderLibrary.mmPillar(.float2(frame.width / 2, mark.rect.maxY - mark.rect.height * 0.12), .float(wide), .float(mark.t), .float(life),
                                                                                    .color(Self.holy), .float(seed(mark.index)), .float(solid)))
            }
        case (.blue, true):
            return marks.map { mark in
                let side = max(mark.rect.width, mark.rect.height) * 2.3 * size
                let frame = CGRect(x: mark.rect.midX - side / 2, y: mark.rect.midY - side / 2, width: side, height: side)
                return picture("whirl\(mark.index)", frame, ShaderLibrary.mmWhirl(.float2(frame.size), .float(mark.t), .float(life), .color(Self.water), .color(Self.deep),
                                                                                  .float(seed(mark.index)), .float(solid)))
            }
        case (.black, true):
            let frame = CGRect(origin: .zero, size: anchors.screen), middle = focus(show)
            // It closes until the cards are lost in it, and opens again.
            let shut = show.short ? 0.62 : 0.84, left = show.length - item.t
            let close = (0.26 + (shut - 0.26) * BoardFXShow.smooth(item.t / (show.short ? 0.22 : 0.42))) * BoardFXShow.smooth(item.t / 0.08)
                * BoardFXShow.smooth(left / (show.short ? 0.25 : 0.36)) * show.presence(at: item.t)
            return [picture("smoke", frame, ShaderLibrary.mmSmoke(.float2(middle.x, middle.y), .float(frame.height * 0.46), .float(item.t * pace), .float(close), .float(anchors.viewerHandPoint.y - 20), .color(Self.violet), .float(seed(0))))]
        case (.red, false):
            return marks.flatMap { mark -> [Burst] in
                let w = mark.rect.width * size, h = mark.rect.height * size
                let frame = CGRect(x: mark.rect.midX - w * 1.25, y: mark.rect.midY - h * 2, width: w * 2.5, height: h * 3.1)
                let fire = picture("fire\(mark.index)", frame, ShaderLibrary.mmBlaze(.float2(frame.width / 2, mark.rect.midY - frame.minY), .float2(w, h), .float(mark.t), .float(life),
                                                                                    .float(seed(mark.index)), .float(solid), .float(mark.index == 0 && !show.short ? 1 : 0)))
                // The blow itself: cracks, sparks and the ring of a heavy hit.
                return impact("\(item.id)-blow\(mark.index)", at: middle(mark.rect), force: marks.count == 1 ? .crushing : .heavy, height: h, light: Self.flame,
                              angle: -.pi / 2, t: mark.t, seed: item.id + mark.index, flash: false) + [fire]
            }
        case (.green, true):
            let home = show.controllerID.flatMap { tile(.player($0)) } ?? CGRect(origin: anchors.stackPoint, size: .zero), below = home.midY > anchors.screen.height / 2
            // Two roots to one thing, one each to several.
            let strands = marks.flatMap { mark in (0..<(marks.count == 1 ? 3 : marks.count < 4 ? 2 : 1)).map { (mark: mark, strand: $0) } }
            return strands.prefix(7).enumerated().map { place, item in
                let rect = item.mark.rect, spread = CGFloat(item.strand) - (marks.count == 1 ? 1 : marks.count < 4 ? 0.5 : 0)
                let to = CGPoint(x: rect.midX + spread * rect.width * 0.34, y: rect.midY + rect.height * (below ? 0.3 : -0.3))
                // Out of the ground on both sides of its player, never over the life.
                let seat = CGPoint(x: home.midX + (to.x < home.midX ? -1 : 1) * home.width * (0.62 + 0.16 * CGFloat(place)), y: below ? home.maxY : home.minY)
                let thick = rect.width * 0.17 * size, length = hypot(to.x - seat.x, to.y - seat.y)
                let bow = length * (0.12 + 0.05 * CGFloat(item.strand)) * (place % 2 == 0 ? 1 : -1)
                // They are there when the land lands or the creature grows, and grow thin at the end.
                let head = BoardFXPainter.easeOut((item.mark.t / pace + show.deed) / max(0.18, show.deed))
                let pad = abs(bow) + thick * 4.5
                let frame = CGRect(x: min(seat.x, to.x) - pad, y: min(seat.y, to.y) - pad, width: abs(to.x - seat.x) + pad * 2, height: abs(to.y - seat.y) + pad * 2)
                return picture("root\(place)", frame, ShaderLibrary.mmRoot(.float2(seat.x - frame.minX, seat.y - frame.minY), .float2(to.x - frame.minX, to.y - frame.minY), .float(bow),
                                                                           .float(head), .float(thick), .float(life), .color(Self.leaf), .float(seed(place))))
            }
        default: return []
        }
    }

    static let holy = Color(red: 1, green: 0.84, blue: 0.45)
    static let water = Color(red: 0.22, green: 0.6, blue: 1), deep = Color(red: 0.01, green: 0.05, blue: 0.16)
    static let violet = Color(red: 0.62, green: 0.24, blue: 1)
    static let flame = Color(red: 1, green: 0.42, blue: 0.12)
    static let leaf = Color(red: 0.45, green: 0.92, blue: 0.3)

    /// The middle of what a show is about.
    func focus(_ show: BoardFXShow) -> CGPoint {
        let places = show.marks.compactMap { tile($0.target).map(middle) }
        guard !places.isEmpty else { return anchors.stackPoint }
        return CGPoint(x: places.map(\.x).reduce(0, +) / CGFloat(places.count), y: places.map(\.y).reduce(0, +) / CGFloat(places.count))
    }

    /// The colour that plays over this update: what leaves with it leaves its way.
    func scene(of batch: Date, _ running: [Running]) -> BoardFXShow.Kind? {
        guard surface.strength > 0, let (item, show) = show(running), item.effect.start == batch, show.kind.isColour else { return nil }
        return show.kind
    }

    // MARK: The freeze

    /// The frames in which everything stands still at a hit of ten or more: what comes of it shows after them.
    func stop(_ strike: BoardFXStrike) -> TimeInterval { surface.strength > 0 && strike.force == .crushing ? strike.force.stop : 0 }

    /// How long the numbers of what was hit wait for that.
    func stop(for id: String, _ item: Running, _ running: [Running]) -> TimeInterval {
        for other in running where other.effect.start == item.effect.start {
            guard let strike = other.fx.strike, case let .combatStrike(attacker, target, _, _) = other.fx.event else { continue }
            if attacker == id || target.id == id { return stop(strike) }
        }
        return 0
    }

    /// Both cards washed in warm white while they stand.
    func drawWash(_ running: [Running], in context: inout GraphicsContext) {
        for item in running where item.fx.usesMotion {
            guard let strike = item.fx.strike, case let .combatStrike(id, target, _, _) = item.fx.event, stop(strike) > 0, let (path, hit, from) = path(item.fx),
                  item.t >= path.impact, item.t < path.impact + stop(strike) + 0.07, let place = path.place(at: item.t) else { continue }
            let p = (item.t - path.impact) / stop(strike)
            var layer = context
            layer.opacity = p < 1 ? 0.78 : 0.78 * (1 - (p - 1) * stop(strike) / 0.07)
            let warm = GraphicsContext.Shading.color(Color(red: 1, green: 0.94, blue: 0.82))
            switch target {
            case let .card(other): if let rect = rect(other) { layer.fill(surface.outline(subject(other), moved(other, rect)), with: warm) }
            case let .player(player): layer.fill(surface.portraitOutline(anchors.seats[player] ?? CGRect(x: hit.x - 28, y: hit.y - 28, width: 56, height: 56)), with: warm)
            case .library: break
            }
            let w = from.width * place.pose.scale, h = from.height * place.pose.scale
            layer.translateBy(x: place.center.x, y: place.center.y)
            layer.rotate(by: .degrees(place.pose.turn))
            layer.fill(surface.outline(subject(id), CGRect(x: -w / 2, y: -h / 2, width: w, height: h)), with: warm)
        }
    }

    // MARK: The name

    /// A commander's name over the table, letter by letter, each landing on its place.
    func drawName(_ running: [Running], size: CGSize, in context: inout GraphicsContext) {
        guard surface.strength > 0, let (item, show) = show(running), case let .commander(full) = show.kind else { return }
        let (name, epithet) = BoardFXShow.title(full), count = name.count, motion = item.fx.usesMotion && !show.short
        let (standing, newest) = motion ? BoardFXShow.letters(count, at: item.t) : (count, 1)
        guard standing > 0 else { return }
        let gone = BoardFXShow.smooth((show.length - item.t) / 0.25) * show.presence(at: item.t) * (motion ? 1 : BoardFXShow.smooth(item.t / 0.15))
        func line(_ text: String, _ points: CGFloat) -> GraphicsContext.ResolvedText { context.resolve(Text(text).font(surface.title(points)).foregroundStyle(surface.flare)) }
        // As large as the name fits, and never over the card it belongs to.
        let room = size.width - 40, trial = line(name, 50).measure(in: CGSize(width: 4000, height: 200))
        let points = 50 * min(1.1, room / max(1, trial.width)), whole = line(name, points).measure(in: CGSize(width: 4000, height: 200))
        let middle = CGPoint(x: size.width / 2, y: max(whole.height, anchors.stackPoint.y - anchors.stackSize.height / 2 - whole.height * (epithet.isEmpty ? 0.75 : 1.15)))
        var layer = context
        layer.opacity = gone
        layer.addFilter(.shadow(color: .black.opacity(0.9), radius: 5, y: 2))
        let left = middle.x - whole.width / 2, before = String(name.prefix(standing - 1)), letter = String(name.prefix(standing).suffix(1))
        if newest >= 1 { layer.draw(line(String(name.prefix(standing)), points), at: CGPoint(x: left, y: middle.y), anchor: .leading) } else {
            if !before.isEmpty { layer.draw(line(before, points), at: CGPoint(x: left, y: middle.y), anchor: .leading) }
            // The newest comes down from above the table.
            let set = line(letter, points), wide = set.measure(in: CGSize(width: 400, height: 200)).width
            let place = line(String(name.prefix(standing)), points).measure(in: CGSize(width: 4000, height: 200)).width - wide / 2
            var falling = layer
            falling.opacity = gone * min(1, newest * 3)
            falling.translateBy(x: left + place, y: middle.y)
            let scale = 1 + 1.1 * pow(1 - newest, 2)
            falling.scaleBy(x: scale, y: scale)
            falling.draw(set, at: .zero)
        }
        guard !epithet.isEmpty, standing == count else { return }
        let last = motion ? BoardFXShow.smooth((item.t - 0.1 - Double(count) * min(0.05, 0.75 / Double(max(1, count)))) / 0.2) : 1
        let small = line(epithet, points * 0.42), wide = small.measure(in: CGSize(width: 4000, height: 200)).width
        layer.opacity = gone * last
        let shrink = min(1, room / max(1, wide))
        layer.translateBy(x: middle.x, y: middle.y + whole.height * 0.62)
        layer.scaleBy(x: shrink, y: shrink)
        layer.draw(small, at: .zero)
    }
}

// MARK: Around the board

extension NativeGameView {
    /// A warm phone or one that saves power keeps the usual effects and has no scenes.
    var stagesShows: Bool { boardFXPlaces.staged && !DeviceHeat.shared.isHot && !ProcessInfo.processInfo.isLowPowerModeEnabled }

    func notePlaces(_ bounds: [String: CGRect], seats: [String: CGRect]) {
        boardFXPlaces.bounds.merge(bounds, uniquingKeysWith: { _, new in new })
        if boardFXPlaces.bounds.count > 400 { boardFXPlaces.bounds = bounds }
        boardFXPlaces.seats = seats
    }

    func boardCamera(stays: Bool) -> some ViewModifier { BoardFXCamera(animatableData: boardCameraTime, shot: boardCameraShot, stays: stays).ignoredByLayout() }

    /// You are choosing on the table, carrying a card or reading one.
    func boardHoldsStill(_ snapshot: GameSnapshot) -> Bool {
        if case .draggingCard = interactionState.mode { return true }
        return inspectedCard != nil || isOverPlayerDropZone || arenaLiftedCardID != nil || !GameBoardInteractionState.boardTargetableIds(for: snapshot).isEmpty
    }

    func beginBoardCamera(_ effect: ActiveBoardFX, _ show: BoardFXShow, _ focus: CGPoint) {
        guard show.nearest > 1 else { return }
        Task { @MainActor in
            try? await BoardFXTime.sleep(effect.scheduled.delay)
            guard let snapshot, !boardHoldsStill(snapshot), boardFX.show?.effect.id == effect.id, boardFX.show?.show.cut == nil else { return }
            boardCameraShot = BoardFXCameraShot(move: .show(show), focus: focus, start: boardCameraTime)
            withAnimation(.linear(duration: show.length)) { boardCameraTime += show.length }
        }
    }

    func releaseBoardCamera() {
        guard let shot = boardCameraShot, case .show = shot.move, let (effect, _) = boardFX.show, let t = boardFXClock.elapsed(effect, at: BoardFXTime.now) else { return }
        let near = shot.scale(at: shot.start + t)
        guard near != 1 else { return }
        boardCameraShot = BoardFXCameraShot(move: .back(from: near), focus: shot.focus, start: boardCameraTime)
        withAnimation(.linear(duration: BoardFXCameraShot.release)) { boardCameraTime += BoardFXCameraShot.release }
    }

    func endBoardShow() {
        guard let (effect, show) = boardFX.show, show.cut == nil, let t = boardFXClock.elapsed(effect, at: BoardFXTime.now), t > 0, t < show.length, show.kind != .finale else { return }
        releaseBoardCamera()
        boardFX.cutShow(at: t + effect.scheduled.delay)
    }
}

/// Everything on the table but the cards that matter goes dark. It lies under the stack card, your seat, your hand and the buttons.
struct BoardFXDimmer: View {
    let show: (effect: ActiveBoardFX, show: BoardFXShow)?
    let clock: BoardFXClock
    let places: BoardFXPlaces
    @Environment(\.boardFXSurface) private var surface

    var body: some View {
        if let show, let surface, surface.strength > 0 {
            TimelineView(.animation(minimumInterval: DeviceHeat.shared.effectsFrameInterval)) { timeline in
                let t = clock.elapsed(show.effect, at: timeline.date) ?? -1
                Canvas { context, size in
                    let dark = show.show.dim(at: t)
                    guard dark > 0 else { return }
                    context.drawLayer { layer in
                        layer.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(dark)))
                        layer.blendMode = .destinationOut
                        for mark in show.show.marks {
                            guard let rect = places.rect(mark.target) else { continue }
                            var hole = layer
                            hole.addFilter(.blur(radius: rect.width * 0.1))
                            let wide = rect.insetBy(dx: -rect.width * 0.08, dy: -rect.width * 0.08)
                            hole.fill(mark.target.isPlayer ? surface.portraitOutline(wide) : surface.outline(nil, wide), with: .color(.black))
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// One move of the camera: where it looks, and when on its own clock it began.
struct BoardFXCameraShot: Equatable {
    enum Move: Equatable {
        case show(BoardFXShow)
        /// Called off: back from wherever it had come to.
        case back(from: Double)
    }

    static let release: TimeInterval = 0.15
    let move: Move
    let focus: CGPoint
    let start: Double

    var length: TimeInterval { if case let .show(show) = move { return show.length }; return Self.release }

    func scale(at time: Double) -> Double {
        let t = time - start
        switch move {
        case let .show(show): return show.camera(at: t)
        case let .back(from): return 1 + (from - 1) * (1 - BoardFXShow.smooth(t / Self.release))
        }
    }
}

/// The board comes nearer about a point of it. What is given `stays` is put back where it was, so the hand and the buttons lie still inside it.
/// Nothing is laid out again and no place is measured through it: the effects go along with the board they lie on.
struct BoardFXCamera: GeometryEffect {
    var animatableData: Double
    let shot: BoardFXCameraShot?
    var stays = false

    func effectValue(size: CGSize) -> ProjectionTransform {
        guard let shot else { return ProjectionTransform() }
        let near = shot.scale(at: animatableData)
        guard near != 1 else { return ProjectionTransform() }
        let scale = stays ? 1 / near : near
        return ProjectionTransform(CGAffineTransform(translationX: shot.focus.x * (1 - scale), y: shot.focus.y * (1 - scale)).scaledBy(x: scale, y: scale))
    }
}

/// Over the board, in the screen's own points: a ring that bends it, and the last hit held in two colours. Both are drawn from one still
/// picture of the screen, taken as the blow lands. SwiftUI's own distortion leaves out what UIKit draws, and the rows and the living
/// worlds are UIKit's.
struct BoardFXLens: View {
    let show: (effect: ActiveBoardFX, show: BoardFXShow)?
    let clock: BoardFXClock
    let places: BoardFXPlaces
    let stack: CGPoint
    @Environment(\.boardFXSurface) private var surface
    @State private var picture: (id: Int, image: Image, size: CGSize)?

    var body: some View {
        if let show, let surface, surface.strength > 0, show.effect.scheduled.usesMotion, show.show.bends != nil {
            GeometryReader { geometry in
                let origin = geometry.frame(in: .global).origin
                if let picture, picture.id == show.effect.id {
                    TimelineView(.animation(minimumInterval: DeviceHeat.shared.effectsFrameInterval)) { timeline in
                        let t = clock.elapsed(show.effect, at: timeline.date) ?? -1
                        if show.show.isHeld(at: t) {
                            Rectangle().fill(.white).colorEffect(ShaderLibrary.mmTwoTone(.float2(origin.x, origin.y), .float2(picture.size), .color(surface.shade), .color(surface.flare),
                                                                                        .image(picture.image)))
                        } else if let p = show.show.bend(at: t) {
                            let tile = show.show.marks.first.flatMap { places.rect($0.target) }, middle = tile.map { CGPoint(x: $0.midX, y: $0.midY) } ?? stack
                            let side = tile.map { max($0.width, $0.height) } ?? 90, out = BoardFXPainter.easeOut(p)
                            Rectangle().fill(.white).colorEffect(ShaderLibrary.mmBend(.float2(origin.x, origin.y), .float2(picture.size), .float2(middle.x, middle.y),
                                                                                     .float(side * 0.35 + (geometry.size.width * 0.72 * surface.strength) * out), .float(side * 0.2),
                                                                                     .float(side * 0.2 * surface.strength * pow(1 - p, 1.2)), .color(surface.flare), .image(picture.image)))
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: show.effect.id) { await take(show.effect, show.show) }
        }
    }

    private func take(_ effect: ActiveBoardFX, _ show: BoardFXShow) async {
        // A phone that runs warm leaves the ring out; the last hit is held all the same.
        guard let bends = show.bends, show.kind == .finale || !DeviceHeat.shared.isLight else { return }
        let due = min(show.deed, bends)
        while !Task.isCancelled {
            let t = clock.elapsed(effect, at: BoardFXTime.now)
            if let t, t >= due - 0.004 { break }
            try? await BoardFXTime.sleep(t.map { max(0.004, due - $0) } ?? 0.02)
        }
        guard !Task.isCancelled, let taken = Self.still() else { return }
        picture = (effect.id, taken.image, taken.size)
        try? await BoardFXTime.sleep(show.length)
        if picture?.id == effect.id { picture = nil }
    }

    /// The screen as it is now. Two pixels a point are enough for what moves, and a third of the memory.
    static func still() -> (image: Image, size: CGSize)? {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(2, window.screen.scale)
        format.opaque = true
        format.preferredRange = .standard
        var drawn = false
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in drawn = window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
        return drawn ? (Image(uiImage: image), window.bounds.size) : nil
    }
}

extension BoardFXClock {
    /// Seconds since an effect began on the frame clock. Nil before its batch has been drawn.
    func elapsed(_ effect: ActiveBoardFX, at date: Date) -> TimeInterval? {
        guard let origin = origin(for: effect.start) else { return nil }
        return (BoardFXTime.slowdown == 1 ? date : BoardFXTime.now).timeIntervalSince(origin) - effect.scheduled.delay
    }
}
