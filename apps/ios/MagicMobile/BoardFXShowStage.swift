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
    /// The screen before a whirl opened, and which effect it was taken for.
    var still: (id: Int, picture: BoardFXSceneArt.Still)?
    /// A commander's name, set in the look's own letters, for the show that says it.
    var title: (id: Int, sheet: LookLetterSheet)?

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

    private var light: BoardFXSceneArt.Light { .init(bright: surface.brightTable, bursts: LookSkin.look.manner.bursts, night: ArenaDim.color) }
    /// The look's own light. A pale look's is paper, which is no light on a pale table.
    private var warm: Color { surface.brightTable ? BoardFXPainter.gold : surface.flare }

    /// What a scene is drawn from: the tiles it happens to, how long ago, and how much of it there is.
    private struct Scene {
        let id: Int
        let show: BoardFXShow
        let spots: [BoardFXSceneArt.Spot]
        /// Since its deed, in the scene's own time: the short form is the same picture, run faster.
        let t: TimeInterval
        let life: Double
        let size: CGFloat
    }

    private func scene(_ running: [Running]) -> Scene? {
        guard surface.strength > 0, let (item, show) = show(running), item.fx.usesMotion else { return nil }
        let life = show.colour(at: item.t), pace = show.short && show.kind != .wipe && show.kind != .extraTurn ? 1.7 : 1.0, t = item.t - show.deed
        guard life > 0 else { return nil }
        let spots = show.marks.prefix(show.kind.isColour ? BoardFXShowReader.pictures : 40).enumerated().compactMap { index, mark in
            tile(mark.target).map { BoardFXSceneArt.Spot(rect: $0, t: (t - mark.at) * pace, seed: Double((item.id &* 7 &+ index &* 13) % 89) + 0.5, color: mark.color.map(BoardFXMoteView.light)) }
        }
        // One thing alone gets the larger picture.
        return Scene(id: item.id, show: show, spots: spots, t: t * pace, life: life, size: surface.strength * (spots.count == 1 && show.kind.isColour ? 1.35 : 1))
    }

    /// The scenes' pictures. Water, the dark and a planeswalker's way lie under the cards that fly; light, fire and dust stand over them.
    func scene(_ running: [Running], under: Bool) -> [Burst] {
        guard let scene = scene(running) else { return [] }
        let show = scene.show, life = scene.life, size = scene.size, seed = Double(scene.id % 89) + 0.5
        func burst(_ id: String, _ piece: BoardFXSceneArt.Piece) -> Burst { Burst(id: "\(scene.id)-\(id)", frame: piece.frame, shader: piece.shader) }
        func each(_ id: String, _ piece: (BoardFXSceneArt.Spot) -> BoardFXSceneArt.Piece) -> [Burst] { scene.spots.enumerated().map { burst("\(id)\($0.offset)", piece($0.element)) } }

        switch (show.kind, under) {
        case (.white, false): return each("pillar") { BoardFXSceneArt.pillar($0, size: size, life: life, light: light) }
        case (.blue, true):
            let t = scene.t / (show.short ? 1.7 : 1) + show.deed
            return each("whirl") { BoardFXSceneArt.whirl($0, size: size, life: life, dark: show.dim(at: t), still: still, light: light) }
        case (.black, true):
            let t = scene.t / (show.short ? 1.7 : 1) + show.deed, frame = CGRect(origin: .zero, size: anchors.screen), middle = focus(show)
            // It closes until the cards are lost in it, and opens again.
            let shut = show.short ? 0.62 : 0.84, left = show.length - t
            let close = (0.26 + (shut - 0.26) * BoardFXShow.smooth(t / (show.short ? 0.22 : 0.42))) * BoardFXShow.smooth(t / 0.08)
                * BoardFXShow.smooth(left / (show.short ? 0.25 : 0.36)) * show.presence(at: t)
            return [Burst(id: "\(scene.id)-smoke", frame: frame, shader: ShaderLibrary.mmSmoke(.float2(middle.x, middle.y), .float(frame.height * 0.46), .float(t * (show.short ? 1.7 : 1)), .float(close), .float(anchors.viewerHandPoint.y - 20), .color(BoardFXSceneArt.violet), .float(seed)))]
        case (.red, false):
            return scene.spots.enumerated().flatMap { index, spot -> [Burst] in
                let w = spot.rect.width * size, h = spot.rect.height * size
                let frame = CGRect(x: spot.rect.midX - w * 1.25, y: spot.rect.midY - h * 2, width: w * 2.5, height: h * 3.1)
                let fire = Burst(id: "\(scene.id)-fire\(index)", frame: frame, shader: ShaderLibrary.mmBlaze(.float2(frame.width / 2, spot.rect.midY - frame.minY), .float2(w, h), .float(spot.t), .float(life),
                                                                                                          .float(spot.seed), .float(light.solid), .float(index == 0 && !show.short ? 1 : 0)))
                // The blow itself: cracks, sparks and the ring of a heavy hit.
                return impact("\(scene.id)-blow\(index)", at: spot.middle, force: scene.spots.count == 1 ? .crushing : .heavy, height: h, light: BoardFXSceneArt.flame,
                              angle: -.pi / 2, t: spot.t, seed: scene.id + index, flash: false) + [fire]
            }
        // Dust is dust in every look; only the flash is the look's own.
        case (.giant, false): return each("quake") { BoardFXSceneArt.quake($0, size: size, life: life, tint: BoardFXPainter.gold, light: light) }
        case (.walker, true): return each("gate") { BoardFXSceneArt.gate($0, size: size, life: life, tint: show.tint?.color ?? warm, light: light) }
        case (.wipe, false):
            guard let tall = scene.spots.map(\.rect.height).max() else { return [] }
            // From the side of whoever did it.
            let way: CGFloat = show.controllerID == anchors.viewerID ? -1 : 1, stops = scene.spots.map { (y: $0.rect.midY, at: scene.t - $0.t) }
            return [burst("wave", BoardFXSceneArt.wave(front: BoardFXSceneArt.front(stops, way: way, tile: tall, t: scene.t), way: way, tile: tall, screen: anchors.screen, t: scene.t + 1, life: life,
                                                       tint: show.tint?.color ?? warm, seed: seed, light: light))]
        case (.extraTurn, false):
            let yours = show.controllerID == anchors.viewerID
            return [burst("dial", BoardFXSceneArt.dial(at: dial(yours), radius: anchors.screen.width * 0.27 * size, t: scene.t, life: life, tint: yours ? surface.yours : surface.theirs, light: light))]
        default: return []
        }
    }

    /// Where the turn's own sign comes up (BoardTurnBanner), on the side of whose it is.
    private func dial(_ yours: Bool) -> CGPoint { CGPoint(x: anchors.screen.width / 2, y: anchors.screen.height * (yours ? 0.63 : 0.33)) }

    /// What of a scene is drawn with lines and not with light alone.
    func drawScene(_ running: [Running], under: Bool, size screen: CGSize, in context: inout GraphicsContext) {
        guard let scene = scene(running) else { return }
        let show = scene.show, life = scene.life, size = scene.size
        switch (show.kind, under) {
        case (.green, true):
            let home = show.controllerID.flatMap { tile(.player($0)) } ?? CGRect(origin: anchors.stackPoint, size: .zero), below = home.midY > screen.height / 2
            BoardFXSceneArt.roots(scene.spots, ground: below ? max(home.maxY, anchors.viewerHandPoint.y - 20) : home.minY, seat: home, size: size, lead: max(0.1, show.deed) * (show.short ? 1.7 : 1), life: life,
                                  light: light, in: &context)
        case (.swarm, false):
            let from = point(.card(show.source)) ?? anchors.stackPoint
            BoardFXSceneArt.swarm(scene.spots, from: scene.spots.contains { $0.middle == from } ? anchors.stackPoint : from, size: size, life: life, tint: show.tint?.color ?? warm, light: light, in: &context)
        case (.ramp, false):
            guard let player = show.controllerID else { return }
            BoardFXSceneArt.ramp(scene.spots, to: anchors.playerPoint(player), size: size, life: life, tint: warm, light: light, in: &context)
        case (.arrival, false):
            guard !show.short else { break }
            for spot in scene.spots { BoardFXSceneArt.stands(spot, after: 0, size: size, life: life, tint: show.tint?.color ?? warm, light: light, in: &context) }
        case (.walker, false):
            for spot in scene.spots { BoardFXSceneArt.stands(spot, after: 0.3, size: size, life: life, tint: show.tint?.color ?? warm, light: light, in: &context) }
        default: break
        }
        guard !under else { return }
        let t = scene.t + show.deed, from = show.kind == .extraTurn ? dial(show.controllerID == anchors.viewerID) : focus(show)
        // Half as strong where nothing else bursts.
        BoardFXSceneArt.flash(show.flash(at: t) * min(1, surface.strength) * (light.bursts ? 1 : 0.5), from: from, tint: show.tint?.color ?? warm, screen: screen, light: light, in: &context)
    }

    /// How long after it goes a card comes out of the whirl again, if one takes it.
    func swallowed(_ id: String, _ item: Running, _ running: [Running]) -> TimeInterval? {
        guard still != nil, scene(of: item.effect.start, running) == .blue, let (_, show) = show(running), show.marks.prefix(BoardFXShowReader.pictures).contains(where: { $0.target.id == id }) else { return nil }
        return BoardFXSceneArt.swallowed / (show.short ? 1.7 : 1)
    }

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

    /// Both stand in the light of the blow while they stand still: brightest where they meet, and nothing at their far edges, so neither
    /// turns into a pale slab.
    func drawWash(_ running: [Running], in context: inout GraphicsContext) {
        for item in running where item.fx.usesMotion {
            guard let strike = item.fx.strike, case let .combatStrike(id, target, _, _) = item.fx.event, stop(strike) > 0, let (path, hit, from) = path(item.fx),
                  item.t >= path.impact, item.t < path.impact + stop(strike) + 0.07, let place = path.place(at: item.t) else { continue }
            let p = (item.t - path.impact) / stop(strike)
            var layer = context
            layer.opacity = p < 1 ? 0.9 : 0.9 * (1 - (p - 1) * stop(strike) / 0.07)
            layer.blendMode = .plusLighter
            let light = Color(red: 1, green: 0.9, blue: 0.7), reach = from.height * place.pose.scale * 0.95
            func warm(_ from: CGPoint) -> GraphicsContext.Shading {
                .radialGradient(Gradient(stops: [.init(color: light.opacity(0.85), location: 0), .init(color: light.opacity(0.35), location: 0.4), .init(color: light.opacity(0), location: 1)]),
                                center: from, startRadius: 0, endRadius: reach)
            }
            switch target {
            case let .card(other): if let rect = rect(other) { layer.fill(surface.outline(subject(other), moved(other, rect)), with: warm(hit)) }
            case let .player(player): layer.fill(surface.portraitOutline(anchors.seats[player] ?? CGRect(x: hit.x - 28, y: hit.y - 28, width: 56, height: 56)), with: warm(hit))
            case .library: break
            }
            let w = from.width * place.pose.scale, h = from.height * place.pose.scale
            layer.translateBy(x: place.center.x, y: place.center.y)
            layer.rotate(by: .degrees(place.pose.turn))
            let met = CGPoint(x: hit.x - place.center.x, y: hit.y - place.center.y).applying(CGAffineTransform(rotationAngle: -place.pose.turn * .pi / 180))
            layer.fill(surface.outline(subject(id), CGRect(x: -w / 2, y: -h / 2, width: w, height: h)), with: warm(met))
        }
    }

    // MARK: The name

    /// A commander's name over the table, arriving as big words do in this look (LookLetterStage).
    func drawName(_ running: [Running], size: CGSize, in context: inout GraphicsContext) {
        guard surface.strength > 0, let (item, show) = show(running), case let .commander(full) = show.kind else { return }
        let (name, epithet) = BoardFXShow.title(full), motion = item.fx.usesMotion && !show.short
        let gone = BoardFXShow.smooth((show.length - item.t) / 0.25) * show.presence(at: item.t) * (motion ? 1 : BoardFXShow.smooth(item.t / 0.15))
        // Never over the card it belongs to.
        let plain = context.resolve(Self.named(name, surface)), tall = title?.size.height ?? plain.measure(in: CGSize(width: size.width - 40, height: 400)).height
        let near = item.fx.usesMotion ? CGFloat(show.nearest) : 1, across = title?.size.width ?? size.width - 40
        // Under the camera's cut-out, where the portraits begin, and off both edges, also while the board is near.
        let eye = focus(show), card = anchors.stackPoint.y - anchors.stackSize.height / 2, roof = min(anchors.seats.values.map(\.minY).min() ?? 20, size.height * 0.14)
        let middle = CGPoint(x: BoardFXShow.steady(size.width / 2, wide: across, width: size.width, focus: eye.x, nearest: near),
                             y: max(card - tall * (epithet.isEmpty ? 0.75 : 1.15), eye.y + (roof - eye.y) / near + tall / 2))
        var stood = 0.0
        context.drawLayer { layer in
            layer.opacity = gone
            if let title {
                let pace = BoardFXShow.pace(title.timing.stands)
                stood = BoardFXShow.nameLead + title.timing.stands / pace
                layer.translateBy(x: middle.x - title.size.width / 2 - LookLetterStage.room, y: middle.y - title.size.height / 2 - LookLetterStage.room)
                LookLetterStage.draw(title, at: motion ? max(0, item.t - BoardFXShow.nameLead) * pace : title.timing.total + 1, colors: .of(LookSkin.look, tint: .many), in: &layer)
            } else if !motion {
                layer.draw(plain, in: CGRect(x: 20, y: middle.y - tall / 2, width: size.width - 40, height: tall))
            }
        }
        guard !epithet.isEmpty else { return }
        var layer = context
        layer.opacity = gone * (motion ? BoardFXShow.smooth((item.t - stood) / 0.2) : 1)
        layer.addFilter(.shadow(color: .black.opacity(0.95), radius: 4, y: 2))
        let small = context.resolve(Text(epithet).font(surface.title(Self.namePoints * 0.4)).foregroundStyle(Self.nameFace)), wide = small.measure(in: CGSize(width: 4000, height: 200)).width, shrink = min(1, (size.width - 40) / near / max(1, wide))
        // No room between the name and the card in the middle: the card says it itself.
        let foot = middle.y + tall * 0.58 + Self.namePoints * 0.24, over = show.controllerID != anchors.viewerID || abs(anchors.stackPoint.x - middle.x) < (anchors.stackSize.width + wide * shrink) / 2
        guard foot <= card || !over else { return }
        layer.translateBy(x: middle.x, y: middle.y + tall * 0.58)
        layer.scaleBy(x: shrink, y: shrink)
        layer.draw(small, at: .zero)
    }

    static let namePoints: CGFloat = 58, nameFace = Color(red: 1, green: 0.98, blue: 0.93)
    /// Light metal on the table's own dark, whatever the table: a pale look's flare is paper, which reads as metal too.
    static func named(_ name: String, _ surface: BoardFXSurface) -> Text {
        Text(name).font(surface.title(namePoints)).foregroundStyle(LinearGradient(colors: [nameFace, surface.flare], startPoint: .top, endPoint: .bottom))
    }

    /// The name as a picture cut into letters, as large as it fits. Made as the show begins.
    @MainActor static func sheet(_ name: String, _ surface: BoardFXSurface, width: CGFloat, scale: CGFloat) -> LookLetterSheet? {
        let whole = UIHostingController(rootView: named(name, surface).lineLimit(1).fixedSize()).sizeThatFits(in: CGSize(width: 4000, height: 400))
        guard whole.width > 1 else { return nil }
        let fit = min(1, width / whole.width), size = CGSize(width: whole.width * fit, height: whole.height * fit)
        let word = named(name, surface).lineLimit(1).fixedSize().scaleEffect(fit).frame(width: size.width, height: size.height)
            // Close to the letter: a wide soft shadow is cut with it and flies along as a grey slab.
            .shadow(color: .black.opacity(0.95), radius: size.height * 0.025, y: size.height * 0.02)
        return LookLetterSheet(word, size: size, timing: LookWordTiming(LookSkin.look.manner, letters: name.filter { !$0.isWhitespace }.count), scale: scale)
    }
}

private extension LookWordTiming {
    /// When every letter is where it belongs.
    var stands: Double { (0..<letters).map(lands).max() ?? 0 }
}

// MARK: Around the board

extension NativeGameView {
    /// A warm phone or one that saves power keeps the usual effects and has no scenes.
    var stagesShows: Bool { boardFXPlaces.staged && !DeviceHeat.shared.isHot && !ProcessInfo.processInfo.isLowPowerModeEnabled && !BoardFXLevel.loopRuns }

    func notePlaces(_ bounds: [String: CGRect], seats: [String: CGRect]) {
        boardFXPlaces.bounds.merge(bounds, uniquingKeysWith: { _, new in new })
        if boardFXPlaces.bounds.count > 400 { boardFXPlaces.bounds = bounds }
        boardFXPlaces.seats = seats
    }

    /// A heavy thing landed: the cards nearest to it hop, the near ones first and most.
    func rockBoard(_ motion: inout BoardFXCardMotion) {
        guard let (effect, show) = boardFX.show, show.kind == .giant, effect.scheduled.usesMotion, let mark = show.marks.first, let from = boardFXPlaces.rect(mark.target) else { return }
        let others = boardFXPlaces.bounds.filter { boardFX.previous?.cards[$0.key]?.zone == .battlefield && $0.key != mark.target.id }
            .map { (id: $0.key, dx: $0.value.midX - from.midX, far: hypot($0.value.midX - from.midX, $0.value.midY - from.midY)) }.filter { $0.far > 1 }.sorted { ($0.far, $0.id) < ($1.far, $1.id) }
        // Each that moves is a tile drawn every frame.
        for other in others.prefix(14) {
            let weight = max(0.25, 1 - other.far / (from.height * 5)) * (show.short ? 0.6 : 1)
            motion.moves[other.id, default: []].append(BoardFXTileMove(batch: effect.start, from: effect.scheduled.delay + show.deed + other.far / 1500, kind: .rock(weight: weight, way: other.dx < 0 ? -1 : 1)))
        }
    }

    func boardCamera(stays: Bool) -> some ViewModifier { BoardFXCamera(animatableData: boardCameraTime, shot: boardCameraShot, stays: stays).ignoredByLayout() }

    /// You are choosing on the table, carrying a card or reading one.
    func boardHoldsStill(_ snapshot: GameSnapshot) -> Bool {
        if case .draggingCard = interactionState.mode { return true }
        return inspectedCard != nil || isOverPlayerDropZone || arenaLiftedCardID != nil || !GameBoardInteractionState.boardTargetableIds(for: snapshot).isEmpty
    }

    /// What a show needs before its first frame.
    func beginBoardShow(_ effect: ActiveBoardFX, _ show: BoardFXShow, _ focus: CGPoint, _ surface: BoardFXSurface, width: CGFloat) {
        if case let .commander(name) = show.kind {
            boardFXPlaces.title = BoardFXStage.sheet(BoardFXShow.title(name).name, surface, width: (width - 40) / CGFloat(show.nearest), scale: UITraitCollection.current.displayScale).map { (effect.id, $0) }
        }
        beginBoardCamera(effect, show, focus)
    }

    private func beginBoardCamera(_ effect: ActiveBoardFX, _ show: BoardFXShow, _ focus: CGPoint) {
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
                        layer.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ArenaDim.color.opacity(dark)))
                        layer.blendMode = .destinationOut
                        for mark in show.show.lights ? show.show.marks : [] {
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
    let camera: BoardFXCameraShot?
    @Environment(\.boardFXSurface) private var surface
    @State private var picture: (id: Int, image: Image, size: CGSize, near: Double)?

    var body: some View {
        if let show, let surface, surface.strength > 0, show.effect.scheduled.usesMotion, show.show.bends != nil || show.show.kind == .blue {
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
                            // The board goes back while the ring runs, and the picture with it: else every name under the ring stands there twice.
                            let back = picture.near / near(show.show, at: t), from = camera?.focus ?? middle
                            let shift = CGPoint(x: origin.x + (from.x + origin.x) * (1 - back) / back, y: origin.y + (from.y + origin.y) * (1 - back) / back)
                            let whole = CGSize(width: picture.size.width / back, height: picture.size.height / back)
                            Rectangle().fill(.white).colorEffect(ShaderLibrary.mmBend(.float2(shift.x, shift.y), .float2(whole), .float2(middle.x, middle.y),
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

    /// How near the board is, if the camera came for this show at all.
    private func near(_ show: BoardFXShow, at t: TimeInterval) -> Double {
        guard let camera, case let .show(shown) = camera.move, shown == show else { return 1 }
        return show.camera(at: t)
    }

    private func take(_ effect: ActiveBoardFX, _ show: BoardFXShow) async {
        // A phone that runs warm leaves the ring out; the last hit is held all the same.
        // A whirl needs the board as it is before it opens.
        let water = show.kind == .blue
        guard let bends = water ? 0 : show.bends, show.kind == .finale || !DeviceHeat.shared.isLight else { return }
        let due = min(show.deed, bends)
        while !Task.isCancelled {
            let t = clock.elapsed(effect, at: BoardFXTime.now)
            if let t, t >= due - 0.004 { break }
            try? await BoardFXTime.sleep(t.map { max(0.004, due - $0) } ?? 0.02)
        }
        guard !Task.isCancelled, let taken = Self.still() else { return }
        if water { places.still = (effect.id, .init(image: taken.image, size: taken.size)) } else { picture = (effect.id, taken.image, taken.size, near(show, at: clock.elapsed(effect, at: BoardFXTime.now) ?? due)) }
        try? await BoardFXTime.sleep(show.length)
        if picture?.id == effect.id { picture = nil }
        if places.still?.id == effect.id { places.still = nil }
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
