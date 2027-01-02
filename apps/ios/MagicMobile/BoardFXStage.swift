import SwiftUI

/// The Arena board's effects at one moment, shared by every look (docs/MOTION.md). Everything is a function of the time
/// since its effect began (BoardFXClock), so nothing is kept between frames and a board at rest has no stage at all.
///
/// From the table up: light that lies under the cards, the cards that move (each the look's own view, BoardFXSurface), the
/// hits and bolts (BoardFXShaders.metal), then the numbers, which nothing covers.
struct BoardFXStage: View {
    let effects: [ActiveBoardFX]
    let subjects: [String: ZoneCard]
    let motion: BoardFXCardMotion
    let anchors: BoardFXAnchors
    let clock: BoardFXClock
    let surface: BoardFXSurface
    let now: Date
    /// No spell waits on the stack: one the board never saw there may show at its place.
    let stackEmpty: Bool
    let pullOrigins: [Int: CGRect]
    /// The board as it was when a scene that bends it began.
    var still: BoardFXSceneArt.Still? = nil
    /// The commander's name of this show (BoardFXPlaces).
    var title: LookLetterSheet? = nil
    let rect: (String) -> CGRect?

    var body: some View {
        let running = effects.compactMap { Running(clock: clock, now: now, effect: $0) }
        ZStack {
            Canvas { context, size in
                for fx in running { drawUnder(fx, among: running, size: size, in: &context) }
                drawScene(running, under: true, size: size, in: &context)
            }
            ForEach(scene(running, under: true)) { picture($0) }
            // In a stack of their own: their order among themselves never lifts them over the hits.
            ZStack {
                ForEach(cards(running)) { flying in
                    BoardFXFlyingCard(card: flying.card, size: flying.size, face: flying.face, surface: surface)
                        .equatable()
                        .modifier(BoardFXShading(shading: flying.shading, size: flying.size))
                        .background { shadow(of: flying) }
                        .modifier(BoardFXHalf(side: flying.cut))
                        .modifier(BoardFXPoseEffect(pose: flying.pose))
                        .opacity(flying.pose.opacity)
                        .position(flying.center)
                        .zIndex(flying.lift)
                }
            }
            ForEach(scene(running, under: false) + bursts(running)) { picture($0) }
            ForEach(motes(running)) { mote in
                BoardFXMoteView(color: mote.color, size: mote.size).position(mote.center).opacity(mote.opacity)
            }
            Canvas { context, size in
                drawScene(running, under: false, size: size, in: &context)
                drawWash(running, in: &context)
                for fx in running { drawNumbers(fx, among: running, size: size, in: &context) }
                drawName(running, size: size, in: &context)
            }
            if LookSkin.look != .today, running.contains(where: { if case .moment = $0.fx.event { true } else { $0.fx.event == .firstStrikeBeat } }) {
                GeometryReader { proxy in
                    ForEach(notices(running, size: proxy.size)) { BoardFXNotice(notice: $0) }
                }
            }
        }
    }

    private func picture(_ burst: Burst) -> some View {
        Rectangle().fill(.white)
            .frame(width: burst.frame.width, height: burst.frame.height)
            .colorEffect(burst.shader)
            .position(x: burst.frame.midX, y: burst.frame.midY)
    }

    /// Building a shader's program takes a tenth of a second, and it would fall on the first hit of a game. The board does it as it opens.
    static func warmUp(scenes: Bool = false) async {
        guard #available(iOS 18, *) else { return }
        let two = Shader.Argument.float2(CGSize(width: 8, height: 8)), one = Shader.Argument.float(0), color = Shader.Argument.color(.white)
        try? await ShaderLibrary.mmBolt(two, two, one, one, color, one, one, one, one).compile(as: .colorEffect)
        try? await ShaderLibrary.mmImpact(two, one, one, one, color, one, one, one).compile(as: .colorEffect)
        try? await ShaderLibrary.mmDissolve(two, one, color).compile(as: .colorEffect)
        guard scenes else { return }
        try? await ShaderLibrary.mmPillar(two, one, one, one, color, one, one).compile(as: .colorEffect)
        let picture = Shader.Argument.image(BoardFXSceneArt.blank)
        try? await ShaderLibrary.mmWhirl(two, two, two, one, one, one, color, color, color, one, one, picture).compile(as: .colorEffect)
        try? await ShaderLibrary.mmSmoke(two, one, one, one, one, color, one).compile(as: .colorEffect)
        try? await ShaderLibrary.mmBlaze(two, two, one, one, one, one, one).compile(as: .colorEffect)
        try? await ShaderLibrary.mmBark(.floatArray([0, 0, 1, 0, 1, 1, 1, 1]), one, one, color, one).compile(as: .shapeStyle)
        try? await ShaderLibrary.mmQuake(two, one, one, one, color, one, one).compile(as: .colorEffect)
        try? await ShaderLibrary.mmWave(two, one, one, one, one, one, color, one, one).compile(as: .colorEffect)
        try? await ShaderLibrary.mmGate(two, two, one, one, one, one, one, one, color, one, one).compile(as: .colorEffect)
        try? await ShaderLibrary.mmDial(two, one, one, one, one, color, one, one).compile(as: .colorEffect)
    }

    // MARK: Time

    struct Running: Identifiable {
        let effect: ActiveBoardFX
        /// Seconds since the batch began, and since this effect did (negative while it waits its turn).
        let batch: TimeInterval
        let t: TimeInterval
        var id: Int { effect.id }
        var fx: ScheduledBoardFX { effect.scheduled }
        /// 0...1 while it plays, nil before and after.
        var progress: Double? { t >= 0 && t <= fx.duration ? t / fx.duration : nil }

        init?(clock: BoardFXClock, now: Date, effect: ActiveBoardFX) {
            guard let origin = clock.origin(for: effect.start) else { return nil }
            var since = now.timeIntervalSince(origin)
            #if DEBUG
            if let freeze = BoardFXPreviewFreeze.seconds { since = min(since, freeze) }
            #endif
            guard since <= effect.scheduled.end + effect.scheduled.aftermath else { return nil }
            self.effect = effect
            batch = since
            t = since - effect.scheduled.delay
        }
    }

    // MARK: Places

    func middle(_ rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY) }

    func point(_ target: BoardFXStrikeTarget) -> CGPoint? {
        switch target {
        case let .card(id): return rect(id).map(middle)
        case let .player(id): return anchors.playerPoint(id)
        case let .library(id): return anchors.libraryPoint(id)
        }
    }

    /// The way of a strike's attacker, from its tile until its edge meets what it hits.
    func path(_ fx: ScheduledBoardFX) -> (path: BoardFXStrikePath, hit: CGPoint, from: CGRect)? {
        guard case let .combatStrike(id, target, _, _) = fx.event, let from = rect(id), let hit = point(target) else { return nil }
        let strike = fx.strike ?? BoardFXStrike(damage: 1)
        func short(_ to: CGPoint, from start: CGPoint, half: CGFloat) -> CGPoint {
            let distance = max(1, hypot(to.x - start.x, to.y - start.y)), reach = max(0, distance - half - from.height * 0.36)
            return CGPoint(x: start.x + (to.x - start.x) / distance * reach, y: start.y + (to.y - start.y) / distance * reach)
        }
        var half: CGFloat = 26
        if case let .card(other) = target, let tile = rect(other) { half = tile.height * 0.34 }
        let start = middle(from), contact = short(hit, from: start, half: half)
        let through = strike.carriesInto.map { short(anchors.playerPoint($0), from: contact, half: 26) }
        return (BoardFXStrikePath(from: start, hit: contact, through: through, height: from.height, force: strike.force,
                                  flying: strike.keywords.contains(.flying), duration: fx.duration), hit, from)
    }

    /// Where a card is now: out on its strike, or on its place.
    func place(of id: String, _ running: [Running]) -> CGPoint? {
        for item in running where item.fx.usesMotion {
            if case .combatStrike(id, _, _, _) = item.fx.event, let place = path(item.fx)?.path.place(at: item.t) { return place.center }
        }
        return rect(id).map(middle)
    }

    /// A tile's rectangle as its own moves put it now, so light on its edge stays on its edge.
    func moved(_ id: String, _ rect: CGRect) -> CGRect {
        guard let moves = motion.moves[id] else { return rect }
        let pose = BoardFXTileMove.pose(moves, now: now, origin: clock.origin(for:))
        let w = rect.width * pose.scale, h = rect.height * pose.scale
        return CGRect(x: rect.midX + pose.x * rect.width - w / 2, y: rect.midY + pose.y * rect.height - h / 2, width: w, height: h)
    }

    /// Hits are drawn to the size of the cards: a full board's are smaller.
    func reach(_ force: BoardFXForce, height: CGFloat) -> CGFloat { force.reach * scale(height) }

    /// What a tile this tall makes of a size that was chosen on one of 84 points. Today's board keeps the limit it had.
    func scale(_ height: CGFloat) -> CGFloat { min(surface.strength > 0 ? 2.4 : 1.25, max(0.62, height / 84)) }

    /// The same for numbers and lines, which stay readable on a small tile and don't shout on a large one.
    func written(_ height: CGFloat?) -> CGFloat { guard surface.strength > 0, let height else { return 1 }; return min(1.7, max(0.9, height / 84)) }

    // MARK: Cards that move

    struct Flying: Identifiable {
        let id: String
        let card: ZoneCard
        var face: BoardFXFlyingCard.Face
        let size: CGSize
        var center: CGPoint
        var pose: BoardFXPose
        let lift: Double
        var shading = BoardFXFlight.Shading.none
        /// Half of a card that was cut in two: -1 its upper left, 1 its lower right.
        var cut = 0
    }

    func cards(_ running: [Running]) -> [Flying] {
        running.flatMap { item -> [Flying] in
            if case let .moment(moment) = item.fx.event { return item.fx.usesMotion ? flying(moment, item) : [] }
            return card(item, running).map { [$0] } ?? []
        }
    }

    private func card(_ item: Running, _ running: [Running]) -> Flying? {
            let fx = item.fx
            guard fx.usesMotion else { return nil }
            if case let .cardsDrawn(player, count) = fx.event { return drawn(item, player: player, count: count) }
            guard let card = subjects[fx.event.subjectID] else { return nil }
            switch fx.event {
            case let .combatStrike(id, _, _, _):
                // One that burns in the same update is taken over by its burning.
                guard !running.contains(where: { $0.effect.start == item.effect.start && $0.t >= 0 && $0.fx.event.leaves(id) }),
                      let (path, _, from) = path(fx), let place = path.place(at: item.t) else { return nil }
                return Flying(id: "\(fx.id)", card: card, face: .permanent, size: from.size, center: place.center, pose: place.pose, lift: 1 + place.lift)
            case let .leftBattlefield(id, player, destination, _):
                guard let from = rect(id) else { return nil }
                // The whirl has its picture until it throws it out again.
                let taken = swallowed(id, item, running)
                if let taken, item.t > -0.12, item.t < taken { return nil }
                if item.t < 0 {
                    // It stands where it was, and takes the hit, until its turn to go.
                    guard !running.contains(where: { other in
                        if case .combatStrike(id, _, _, _) = other.fx.event { return other.t >= 0 && other.batch < BoardFXStrikePath.length(of: other.fx.strike ?? .init(damage: 1), duration: other.fx.duration) + other.fx.delay }
                        return false
                    }) else { return nil }
                    let pose = BoardFXTileMove.pose(motion.moves[id] ?? [], now: now, origin: clock.origin(for:))
                    return Flying(id: "\(fx.id)", card: card, face: .permanent, size: from.size, center: middle(from), pose: pose, lift: 0)
                }
                guard var p = item.progress else { return nil }
                if let taken { p = 0.1 + 0.9 * (item.t - taken) / max(0.05, item.fx.duration - taken) }
                let to = destination == .hand ? anchors.handPoint(player) : destination == .library ? anchors.libraryPoint(player) : anchors.playerPoint(player)
                var leaving = flight(item, card: card, kind: .depart(from: from, to: to, destination: destination), progress: p)
                if case let .dissolve(burnt, _) = leaving?.shading {
                    switch scene(of: item.effect.start, running) {
                    case .black: leaving?.shading = .dissolve(progress: burnt, edge: BoardFXSceneArt.violet)
                    // Taken up in the column as it goes.
                    case .white:
                        leaving?.shading = .dissolve(progress: burnt, edge: BoardFXSceneArt.holy)
                        leaving?.center.y -= from.height * 1.5 * p * p
                    default: break
                    }
                }
                return leaving
            case let .enteredBattlefield(id, player, source, _, _):
                guard let to = rect(id), let p = item.progress else { return nil }
                let arriving = flight(item, card: card, kind: .arrive(from: source == .stack ? anchors.stackPoint : anchors.handPoint(player), to: to), progress: p)
                // Out of an opponent's hand it comes face down and turns over on the way.
                guard player != anchors.viewerID, source != .stack, card.card.isToken != true, var turning = arriving else { return arriving }
                let turn = BoardFXTurnOver(p / BoardFXScheduler.landingFraction(.plain) * 1.5)
                if turn.showsBack { turning.face = .back }
                turning.pose.flip = turn.angle
                return turning
            case let .spellCast(_, _, _, _, weight):
                guard weight != .ability, stackEmpty, let p = item.progress else { return nil }
                return flight(item, card: card, kind: .cast(from: anchors.stackPoint, to: anchors.stackPoint, weight: weight), progress: p)
            case let .controlChanged(id, _, _):
                guard let to = rect(id), let p = item.progress else { return nil }
                return flight(item, card: card, kind: .pulled(from: pullOrigins[fx.id] ?? to, to: to), progress: p)
            default: return nil
            }
    }

    /// The flights both boards share (BoardFXFlight), drawn with this look's cards.
    func flight(_ item: Running, card: ZoneCard, kind: BoardFXFlight.Kind, progress p: Double) -> Flying? {
        let flight = BoardFXFlight(effect: item.effect, card: card, kind: kind, tavern: true)
        guard let place = flight.placement(progress: p) else { return nil }
        return Flying(id: "\(item.id)", card: card, face: place.fullCard ? .card : .permanent, size: place.size, center: place.center,
                      pose: BoardFXPose(scale: place.scale, turn: place.rotation, opacity: place.opacity), lift: place.lift, shading: flight.shading(progress: p))
    }

    /// A card from an opponent's library to their hand, face down. Yours comes in with your own hand (ArenaHandFan).
    func drawn(_ item: Running, player: String, count: Int) -> Flying? {
        guard player != anchors.viewerID, let p = item.progress, let card = Self.hidden else { return nil }
        let from = anchors.libraryPoint(player), to = anchors.handPoint(player)
        let t = BoardFXPainter.easeOut(p), size = CGSize(width: 46, height: 64)
        return Flying(id: "\(item.id)", card: card, face: .back, size: size, center: BoardFXFlight.arc(from, to, lift: 40, t: t),
                      pose: BoardFXPose(scale: 0.8 + 0.5 * sin(.pi * t), turn: 14 * sin(.pi * t), opacity: min(1, p * 8, (1 - p) * 5)), lift: 0.5)
    }

    static let hidden: ZoneCard? = ZoneCard(
        instanceId: "fx-hidden", card: CardIdentity(name: "Hidden card", typeLine: "", oracleText: nil), tapped: nil, summoningSickness: nil, cardIcons: nil,
        counters: nil, power: nil, toughness: nil, isCreaturePermanent: nil, damage: nil, isAttacking: nil, blocking: nil, attachedToInstanceId: nil)

    /// The higher a card is, the further its shadow falls and the softer it is.
    func shadow(of flying: Flying) -> some View {
        let lift = min(1, max(0, flying.lift > 1 ? flying.lift - 1 : flying.lift))
        return RoundedRectangle(cornerRadius: flying.size.width * 0.08)
            .fill(.black.opacity((surface.brightTable ? 0.42 : 0.6) - 0.18 * lift))
            .blur(radius: 5 + 9 * lift)
            .offset(x: 4 * lift, y: 5 + flying.size.height * 0.34 * lift)
            .opacity(flying.shading == .none ? 1 : 0.35)
    }

    // MARK: Hits and bolts

    struct Burst: Identifiable {
        let id: String
        let frame: CGRect
        let shader: Shader
    }

    static let burstLimit = 12
    static let venom = Color(red: 0.55, green: 0.95, blue: 0.32)
    static let grace = Color(red: 1, green: 0.86, blue: 0.5)

    func bursts(_ running: [Running]) -> [Burst] {
        var out: [Burst] = []
        for item in running where item.fx.usesMotion && item.t >= 0 {
            let fx = item.fx
            switch fx.event {
            case let .combatStrike(_, target, tint, _):
                guard let (path, hit, from) = path(fx) else { continue }
                let strike = fx.strike ?? BoardFXStrike(damage: 1)
                let light = strike.keywords.contains(.deathtouch) ? Self.venom : tint.color
                let angle = atan2(hit.y - path.from.y, hit.x - path.from.x)
                // The hit is where the two edges meet, not in the middle of the card.
                let contact = CGPoint(x: (path.hit.x + hit.x) / 2, y: (path.hit.y + hit.y) / 2)
                out.append(contentsOf: impact("\(fx.id)-hit", at: target.isPlayer ? hit : contact, force: strike.force, height: from.height, light: light,
                                              angle: angle, t: item.t - path.impact - stop(strike), seed: fx.id, flash: strike.flashes))
                if let player = strike.carriesInto {
                    let far = anchors.playerPoint(player)
                    out.append(contentsOf: impact("\(fx.id)-through", at: far, force: strike.force, height: from.height, light: light,
                                                  angle: atan2(far.y - hit.y, far.x - hit.x), t: item.t - BoardFXStrikeBeat.carry(fx.duration), seed: fx.id + 1, flash: false))
                }
                if let healed = strike.heals {
                    out.append(contentsOf: bolt("\(fx.id)-home", from: hit, to: anchors.playerPoint(healed), light: Self.grace, t: item.t - path.impact - 0.04,
                                                travel: 0.26, gentle: true, weight: 3.4, seed: fx.id, yours: healed == anchors.viewerID))
                }
            case let .abilityLine(source, target, tint, boon):
                guard let to = point(target) else { continue }
                let from = source.flatMap(rect).map(middle) ?? anchors.stackPoint
                out.append(contentsOf: bolt("\(fx.id)-line", from: from, to: to, light: tint.color, t: item.t, travel: BoardFXScheduler.lineTravel,
                                            gentle: boon, weight: (boon ? 3 : 3.8) * Double(written(rect(target.id)?.height)), seed: fx.id, yours: to.y > anchors.stackPoint.y))
                // Destroyed, tapped down or drained without a damage number: the line itself lands.
                if !boon, let force = force(landing: target, running, batch: item.effect.start) {
                    let height = rect(target.id)?.height ?? 70
                    out.append(contentsOf: impact("\(fx.id)-lands", at: to, force: force, height: height, light: tint.color,
                                                  angle: atan2(to.y - from.y, to.x - from.x), t: item.t - BoardFXScheduler.lineTravel, seed: fx.id + 3))
                }
            case let .spellCast(_, _, _, tint, .ability):
                // The permanent answers, and its ability goes up to the stack.
                guard let source = fx.answers.flatMap(rect) else { continue }
                out.append(contentsOf: bolt("\(fx.id)-up", from: middle(source), to: anchors.stackPoint, light: tint.color, t: item.t - 0.05,
                                            travel: 0.2, gentle: true, weight: 2.8 * Double(written(source.height)), seed: fx.id, yours: source.midY > anchors.stackPoint.y))
            case let .leftBattlefield(id, player, destination?, _) where destination != .hand && destination != .library:
                // What is left of it goes where it went: to its pile, a commander home to its player.
                guard let from = rect(id), let to = anchors.spot(player, destination)?.center else { continue }
                let light = destination == .command ? BoardFXPainter.gold : destination == .exile ? BoardFXPainter.exileCyan : Color(red: 1, green: 0.52, blue: 0.16)
                out.append(contentsOf: bolt("\(fx.id)-goes", from: middle(from), to: to, light: light, t: item.t - fx.duration * (destination == .command ? 0.1 : 0.5), travel: 0.22,
                                            gentle: true, weight: (destination == .command ? 3.4 : 2.2) * Double(written(from.height)), seed: fx.id, yours: to.y > anchors.stackPoint.y))
            case let .moment(moment): out.append(contentsOf: bursts(moment, item))
            default: continue
            }
        }
        return Array(out.suffix(Self.burstLimit))
    }

    /// How hard an ability's line lands, by what it did.
    func force(landing target: BoardFXStrikeTarget, _ running: [Running], batch: Date) -> BoardFXForce? {
        var force: BoardFXForce?
        for item in running where item.effect.start == batch && item.fx.event.subjectID == target.id {
            switch item.fx.event {
            case let .damageMarked(_, amount): force = max(force ?? .tap, BoardFXForce(damage: amount))
            case .leftBattlefield: force = max(force ?? .tap, .hit)
            case let .lifeChanged(_, delta) where delta < 0: force = max(force ?? .tap, BoardFXForce(damage: -delta))
            case .tappedDown, .countersChanged, .statsChanged, .phased: force = force ?? .tap
            default: break
            }
        }
        return force
    }

    func impact(_ id: String, at point: CGPoint, force: BoardFXForce, height: CGFloat, light: Color, angle: Double, t: TimeInterval, seed: Int,
                        flash: Bool = true) -> [Burst] {
        guard t >= 0, t < 0.75 else { return [] }
        let side = reach(force, height: height) * 2
        let frame = CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side)
        return [Burst(id: id, frame: frame, shader: ShaderLibrary.mmImpact(
            .float2(frame.size), .float(t), .float(Double(force.rawValue)), .float(angle), .color(light), .float(Double(seed % 97) + 0.5),
            .float(surface.brightTable ? 1 : 0), .float(flash ? 1 : 0)))]
    }

    func bolt(_ id: String, from: CGPoint, to: CGPoint, light: Color, t: TimeInterval, travel: TimeInterval, gentle: Bool, weight: Double, seed: Int,
                      yours: Bool) -> [Burst] {
        let head = t / travel
        guard t >= 0, head < 1.75 else { return [] }
        let length = hypot(to.x - from.x, to.y - from.y)
        guard length > 8 else { return [] }
        // It bows toward the side of the table it is for, so it never crosses the other player's cards. A gift bows more than a blow.
        let bow = min(length * (gentle ? 0.2 : 0.1), 70) * (to.x >= from.x ? 1 : -1) * (yours ? 1 : -1)
        let pad = abs(bow) + 34
        let frame = CGRect(x: min(from.x, to.x) - pad, y: min(from.y, to.y) - pad, width: abs(to.x - from.x) + pad * 2, height: abs(to.y - from.y) + pad * 2)
        return [Burst(id: id, frame: frame, shader: ShaderLibrary.mmBolt(
            .float2(from.x - frame.minX, from.y - frame.minY), .float2(to.x - frame.minX, to.y - frame.minY), .float(bow), .float(head),
            .color(light), .float(Double(seed % 97) + 0.5), .float(surface.brightTable ? 1 : 0), .float(gentle ? 1 : 0), .float(weight)))]
    }

    // MARK: Light under and around the cards

    func drawUnder(_ item: Running, among running: [Running], size: CGSize, in context: inout GraphicsContext) {
        let fx = item.fx, motion = fx.usesMotion
        if case let .combatStrike(_, target, tint, _) = fx.event {
            guard item.t >= 0, let (path, hit, from) = path(fx) else { return }
            if motion { sweep(path, width: from.width, color: tint.color, t: item.t, seed: fx.id, in: &context) }
            else if let p = item.progress {
                // Still, the same facts: who hit whom.
                still(from: path.from, to: hit, color: tint.color, fade: 1 - p, in: &context)
                glow(target.isPlayer ? nil : rect(target.id), target.isPlayer ? hit : nil, color: BoardFXPainter.attackRed, fade: 1 - p, in: &context)
            }
            return
        }
        if case let .moment(moment) = fx.event { return drawUnder(moment, item, size: size, in: &context) }
        guard let p = item.progress else { return }
        switch fx.event {
        case let .abilityLine(source, target, tint, _):
            guard let to = point(target) else { return }
            let from = source.flatMap(rect)
            if !motion { still(from: from.map(middle) ?? anchors.stackPoint, to: to, color: tint.color, fade: BoardFXPainter.window(p, fadeIn: 0.1, fadeOut: 0.6), in: &context) }
            if let from, let source { edge(subject(source), moved(source, from), color: tint.color, progress: min(1, p * 1.4), in: &context) }
        case let .spellCast(_, _, _, tint, .ability):
            guard let source = fx.answers, let rect = rect(source) else { return }
            edge(subject(source), moved(source, rect), color: tint.color, progress: p, in: &context)
        case .spellCast: return
        case let .enteredBattlefield(id, _, _, tint, entrance):
            guard let rect = rect(id) else { return }
            let flying = motion && subjects[id] != nil, landing = flying ? BoardFXScheduler.landingFraction(.plain) : 0
            guard p >= landing else { return }
            let q = (p - landing) / (1 - landing), color = entrance == .commander ? BoardFXPainter.gold : tint.color
            BoardFXPainter.arrivalGlow(rect, color: color, progress: q, motion: motion, tavern: true, in: &context)
            guard motion else { return }
            if subjects[id]?.card.isToken == true { BoardFXPainter.gather(into: rect, color: color, count: 20, progress: q, seed: fx.id &+ 3, in: &context) }
            BoardFXPainter.sparks(from: rect, color: color, count: entrance == .commander ? 34 : 16, progress: q, seed: fx.id, style: .rise, in: &context)
            if entrance == .commander { BoardFXPainter.shockwave(at: middle(rect), color: color, maxRadius: 150, progress: q, in: &context) }
        case let .leftBattlefield(id, _, destination, tint):
            guard let rect = rect(id) else { return }
            if destination == .exile { BoardFXPainter.exileMoment(on: rect, progress: p, motion: motion, elapsed: item.t, seed: fx.id, in: &context) }
            if !(motion && subjects[id] != nil) {
                BoardFXPainter.departure(rect, color: tint.color, destination: destination, progress: p, motion: motion, tavern: true, in: &context)
            }
            if motion {
                BoardFXPainter.sparks(from: rect, color: destination == .exile ? BoardFXPainter.exileCyan : Color(red: 1, green: 0.45, blue: 0.16), count: 22,
                                      progress: p, seed: fx.id, style: destination == .exile ? .rise : .fall, in: &context)
            }
        case let .attackDeclared(id, _):
            guard let rect = rect(id) else { return }
            edge(subject(id), moved(id, rect), color: BoardFXPainter.attackRed, progress: p, in: &context)
        case let .blockDeclared(id, attackerID):
            guard let blocker = rect(id) else { return }
            edge(subject(id), moved(id, blocker), color: BoardFXPainter.blockSteel, progress: p, in: &context)
            if let attacker = rect(attackerID) { BoardFXPainter.link(from: blocker, to: attacker, color: BoardFXPainter.blockSteel, progress: p, in: &context) }
        case let .phased(id, out):
            guard let rect = rect(id) else { return }
            BoardFXPainter.phaseMoment(out: out, on: rect, progress: p, motion: motion, seed: fx.id, in: &context)
        case let .transformed(id, _):
            guard let rect = rect(id) else { return }
            BoardFXPainter.transformMoment(on: rect, color: BoardFXPainter.gold, progress: p, motion: motion, seed: fx.id, in: &context)
        case let .controlChanged(id, _, taker):
            guard let rect = rect(id) else { return }
            BoardFXPainter.chainMoment(from: anchors.playerPoint(taker), grab: motion ? pullOrigins[fx.id] ?? rect : rect, to: rect, progress: p, motion: motion,
                                       seed: fx.id, in: &context)
        default: return
        }
    }

    func subject(_ id: String) -> ZoneCard? { subjects[id] }

    /// Light that jumps off a card's own edge and fades.
    func edge(_ card: ZoneCard?, _ rect: CGRect, color: Color, progress p: Double, in context: inout GraphicsContext) {
        let grow = rect.width * 0.1 * BoardFXPainter.easeOut(p), path = surface.outline(card, rect.insetBy(dx: -grow, dy: -grow))
        if surface.brightTable {
            var dark = context
            dark.opacity = 0.5 * (1 - p)
            dark.stroke(path, with: .color(.black), lineWidth: 5)
        }
        var layer = context
        if !surface.brightTable { layer.blendMode = .plusLighter }
        layer.opacity = 1 - p
        layer.stroke(path, with: .color(color), lineWidth: 1.5 + 3 * (1 - p))
        layer.addFilter(.blur(radius: 7))
        layer.stroke(path, with: .color(color), lineWidth: 9)
    }

    /// Reduced effects: a line that is simply there.
    func still(from: CGPoint, to: CGPoint, color: Color, fade: Double, in context: inout GraphicsContext) {
        var line = Path()
        line.move(to: from); line.addLine(to: to)
        var layer = context
        layer.opacity = max(0, fade)
        layer.stroke(line, with: .color(.black.opacity(0.55)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
        layer.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
    }

    func glow(_ rect: CGRect?, _ point: CGPoint?, color: Color, fade: Double, in context: inout GraphicsContext) {
        let path = rect.map { surface.outline(nil, $0) } ?? point.map { surface.portraitOutline(CGRect(x: $0.x - 28, y: $0.y - 28, width: 56, height: 56)) }
        guard let path else { return }
        var layer = context
        layer.opacity = max(0, fade)
        layer.stroke(path, with: .color(color), lineWidth: 4)
    }

    /// The air an attacker cuts: thin streaks behind the card, as long as it is fast.
    func sweep(_ path: BoardFXStrikePath, width: CGFloat, color: Color, t: TimeInterval, seed: Int, in context: inout GraphicsContext) {
        let start = BoardFXStrikeBeat.windup(path.duration), impact = path.impact
        guard t > start, t < impact + 0.12, let head = path.place(at: min(t, impact - 0.001)), let tail = path.place(at: max(start, min(t, impact) - 0.045)) else { return }
        let dx = head.center.x - tail.center.x, dy = head.center.y - tail.center.y, length = min(hypot(dx, dy), path.height * 2.4)
        guard length > 6 else { return }
        let u = CGPoint(x: dx / hypot(dx, dy), y: dy / hypot(dx, dy)), n = CGPoint(x: -u.y, y: u.x), wide = width * 0.5 * CGFloat(head.pose.scale)
        var layer = context
        layer.opacity = t < impact ? 1 : max(0, 1 - (t - impact) / 0.12)
        for index in 0..<7 {
            let side = CGFloat(index) / 6 * 2 - 1, long = length * CGFloat(0.45 + 0.75 * BoardFXPainter.noise(seed, index, 5)) * (1 - 0.35 * abs(side))
            let from = CGPoint(x: head.center.x + n.x * side * wide, y: head.center.y + n.y * side * wide)
            let to = CGPoint(x: from.x - u.x * long, y: from.y - u.y * long)
            // Thick at the card, a point where it ends.
            let half = CGFloat(1.1 + 1.6 * BoardFXPainter.noise(seed, index, 9))
            var streak = Path()
            streak.move(to: CGPoint(x: from.x + n.x * half, y: from.y + n.y * half)); streak.addLine(to: to)
            streak.addLine(to: CGPoint(x: from.x - n.x * half, y: from.y - n.y * half)); streak.closeSubpath()
            if surface.brightTable { layer.stroke(streak, with: .color(.black.opacity(0.35)), lineWidth: 1.5) }
            layer.fill(streak, with: .linearGradient(Gradient(colors: [color.opacity(0.95), color.opacity(0)]), startPoint: from, endPoint: to))
        }
    }

    // MARK: Numbers

    func drawNumbers(_ item: Running, among running: [Running], size: CGSize, in context: inout GraphicsContext) {
        if case let .moment(moment) = item.fx.event { return drawNumbers(moment, item, size: size, in: &context) }
        guard let p = item.progress else {
            // A number outlives its effect's time a little, so it can be read.
            if case let .damageMarked(id, amount) = item.fx.event, item.t > 0, item.fx.usesMotion, let place = place(of: id, running) {
                number("-\(amount)", at: place, size: numberSize(amount) * written(rect(id)?.height), color: Self.red, t: item.t - stop(for: id, item, running), length: item.fx.duration + item.fx.aftermath, motion: true, in: &context)
            }
            return
        }
        let fx = item.fx, motion = fx.usesMotion
        switch fx.event {
        case let .damageMarked(id, amount):
            guard let place = place(of: id, running) else { return }
            number("-\(amount)", at: place, size: numberSize(amount) * written(rect(id)?.height), color: Self.red, t: item.t - stop(for: id, item, running), length: fx.duration + fx.aftermath, motion: motion, in: &context)
        case let .lifeChanged(player, delta):
            // Beside the portrait on the board's side, never over the life it counts.
            let seat = anchors.playerPoint(player)
            let beside = CGPoint(x: seat.x + (seat.x > size.width - 110 ? -50 : 50), y: seat.y + (seat.y < size.height / 2 ? 36 : -40))
            number(delta < 0 ? "\(delta)" : "+\(delta)", at: beside, size: min(52, 28 + CGFloat(abs(delta)) * 1.8),
                   color: delta < 0 ? Self.red : Color(red: 0.45, green: 1, blue: 0.55), t: item.t - stop(for: player, item, running), length: fx.duration, motion: motion, in: &context)
        case let .countersChanged(id, kind, delta):
            guard let rect = rect(id) else { return }
            let good = kind == .minusOne ? delta < 0 : delta > 0
            change(kind.label(delta: delta), color: BoardFXPainter.counterColor(kind), good: good, on: rect, card: subject(id), item: item, in: &context)
            counter(kind, arrives: delta > 0, on: rect, progress: p, motion: motion, in: &context)
        case let .statsChanged(id, power, toughness):
            guard let rect = rect(id) else { return }
            let total = power + toughness
            let color = total > 0 ? Color(red: 0.45, green: 1, blue: 0.55) : total < 0 ? Color(red: 0.78, green: 0.5, blue: 1) : BoardFXPainter.gold
            change([power, toughness].map { $0 < 0 ? "\($0)" : "+\($0)" }.joined(separator: "/"), color: color, good: total >= 0, on: rect, card: subject(id),
                   item: item, in: &context)
        case .firstStrikeBeat where !Self.saysFirstStrike:
            BoardFXPainter.banner("First strike", at: anchors.stackPoint, color: BoardFXPainter.attackRed, progress: p, in: &context)
        default: return
        }
    }

    /// A card grows or withers: its edge lights, chevrons run up it (or down), and the change stands on it, no wider than the card.
    func change(_ label: String, color: Color, good: Bool, on rect: CGRect, card: ZoneCard?, item: Running, in context: inout GraphicsContext) {
        let t = item.t, motion = item.fx.usesMotion
        edge(card, rect, color: color, progress: min(1, t / 0.4), in: &context)
        if motion, t < 0.45 {
            var layer = context
            layer.clip(to: surface.outline(card, rect))
            for index in 0..<3 {
                let q = (t - Double(index) * 0.07) / 0.3
                guard q > 0, q < 1 else { continue }
                let rise = good ? rect.maxY - rect.height * 1.1 * q : rect.minY + rect.height * 1.1 * q
                let half = rect.width * 0.3, tip = rect.height * 0.16 * (good ? -1 : 1)
                var chevron = Path()
                chevron.move(to: CGPoint(x: rect.midX - half, y: rise)); chevron.addLine(to: CGPoint(x: rect.midX, y: rise + tip))
                chevron.addLine(to: CGPoint(x: rect.midX + half, y: rise))
                layer.opacity = sin(.pi * q)
                layer.stroke(chevron, with: .color(.black.opacity(0.5)), style: StrokeStyle(lineWidth: rect.height * 0.13, lineCap: .round, lineJoin: .round))
                layer.stroke(chevron, with: .color(color), style: StrokeStyle(lineWidth: rect.height * 0.075, lineCap: .round, lineJoin: .round))
            }
        }
        let size = min(24 * written(rect.height), rect.width * 1.5 / CGFloat(max(4, label.count)))
        number(label, at: CGPoint(x: rect.midX, y: rect.midY), size: size, color: color, t: t, length: item.fx.duration, motion: motion, in: &context)
    }

    /// The counter itself drops onto the card's corner, or lifts off it.
    func counter(_ kind: BoardFXCounterKind, arrives: Bool, on rect: CGRect, progress p: Double, motion: Bool, in context: inout GraphicsContext) {
        let side = min(rect.width * 0.4, 40), fall = motion ? BoardFXPainter.bounce(p / 0.35) : 1, away = motion ? BoardFXPainter.easeOut(p) : 0
        let center = CGPoint(x: rect.maxX - side * 0.4, y: rect.minY + side * 0.4 - (arrives ? (1 - fall) * rect.height * 0.9 : away * rect.height * 0.6))
        BoardFXPainter.sprite(BoardFXPainter.spriteName(kind), frame: motion ? Int((arrives ? min(1, p / 0.35) : p) * Double(BoardFXPainter.spriteFrames)) : 0,
                              in: CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side),
                              opacity: arrives ? min(1, (1 - p) * 5) : 1 - p, in: &context)
    }

    static let red = Color(red: 1, green: 0.32, blue: 0.26)
    func numberSize(_ damage: Int) -> CGFloat { [24, 30, 38, 46][BoardFXForce(damage: damage).rawValue] }

    /// A number that lands: it slams in over three frames, holds, then rises away. A dark edge keeps it readable on any table.
    func number(_ text: String, at point: CGPoint, size: CGFloat, color: Color, t: TimeInterval, length: TimeInterval, motion: Bool,
                        in context: inout GraphicsContext) {
        let p = t / length
        guard t >= 0, p < 1 else { return }
        let slam = motion ? 1 + 0.9 * pow(max(0, 1 - t / 0.07), 2) : 1, leaving = max(0, (p - 0.6) / 0.4)
        var layer = context
        layer.opacity = (1 - leaving) * (motion ? min(1, t / 0.03) : 1)
        layer.translateBy(x: point.x, y: point.y - (motion ? 26 * leaving * leaving : 0))
        layer.scaleBy(x: slam, y: slam)
        let font = Font.board(size, .black, design: .rounded)
        let dark = layer.resolve(Text(text).font(font).foregroundStyle(.black.opacity(0.85)))
        let edge = max(1.4, size * 0.055)
        for step in 0..<8 {
            let angle = Double(step) / 8 * 2 * .pi
            layer.draw(dark, at: CGPoint(x: cos(angle) * edge, y: sin(angle) * edge + edge * 0.4))
        }
        layer.draw(layer.resolve(Text(text).font(font).foregroundStyle(color)), at: .zero)
    }
}

/// The card that flies. Equatable, so its face is laid out once and only its place changes from frame to frame.
struct BoardFXFlyingCard: View, Equatable {
    enum Face { case permanent, card, back }
    let card: ZoneCard
    let size: CGSize
    let face: Face
    let surface: BoardFXSurface

    nonisolated static func == (a: Self, b: Self) -> Bool { a.card == b.card && a.size == b.size && a.face == b.face }

    var body: some View {
        switch face {
        case .permanent: surface.permanent(card, size)
        case .card: surface.card(card, size)
        // A back is always a whole card, as wide as the face it turns into.
        case .back: surface.cardBack(CGSize(width: size.width, height: size.width * 88 / 63)).frame(width: size.width, height: size.height)
        }
    }
}

/// Puts a tile, a flying card or a portrait into a pose, about its middle and in the sizes of the thing itself.
struct BoardFXPoseEffect: GeometryEffect {
    let pose: BoardFXPose

    func effectValue(size: CGSize) -> ProjectionTransform {
        guard pose != .rest else { return ProjectionTransform() }
        let w = size.width / 2, h = size.height / 2
        var lean = CATransform3DIdentity
        lean.m34 = -1 / (max(size.width, size.height) * 5)
        lean = CATransform3DRotate(lean, pose.lean * .pi / 180, 1, 0, 0)
        lean = CATransform3DRotate(lean, pose.turn * .pi / 180, 0, 0, 1)
        lean = CATransform3DRotate(lean, pose.flip * .pi / 180, 0, 1, 0)
        lean = CATransform3DScale(lean, pose.scale, pose.scale, 1)
        return ProjectionTransform(CGAffineTransform(translationX: -w, y: -h)).concatenating(ProjectionTransform(lean))
            .concatenating(ProjectionTransform(CGAffineTransform(translationX: w + pose.x * size.width, y: h + pose.y * size.height)))
    }
}

/// Moves a tile or a portrait through its effects, on the same clock and in the same frame as the cards that fly. Outside
/// an effect its timeline is paused and the pose is none, so a board at rest costs nothing. The pose never changes where
/// arrows and flights find the tile.
struct BoardFXMoves: ViewModifier {
    let moves: [BoardFXTileMove]
    var hidden: [BoardFXCardMotion.Hidden] = []
    @Environment(\.boardFXClock) private var clock
    @ObservedObject private var heat = DeviceHeat.shared

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: heat.effectsFrameInterval, paused: moves.isEmpty && hidden.isEmpty)) { timeline in
            let now = BoardFXTime.slowdown == 1 ? timeline.date : BoardFXTime.now
            content
                .modifier(BoardFXPoseEffect(pose: moves.isEmpty ? .rest : BoardFXTileMove.pose(moves, now: now, origin: clock.origin(for:))).ignoredByLayout())
                .opacity(hidden.contains { covers($0, now: now) } ? 0 : 1)
        }
    }

    private func covers(_ window: BoardFXCardMotion.Hidden, now: Date) -> Bool {
        // Not drawn yet: a window from the start hides at once, a later one not yet.
        guard let origin = clock.origin(for: window.batch) else { return window.from <= 0 }
        let t = now.timeIntervalSince(origin)
        return t >= window.from && t < window.until
    }
}

/// A portrait that takes the hits meant for its player.
struct BoardFXSeatMotionModifier: ViewModifier {
    let playerID: String
    @Environment(\.boardFXCardMotion) private var motion

    func body(content: Content) -> some View { content.modifier(BoardFXMoves(moves: motion.seats[playerID] ?? [])) }
}

/// The life to show now: it falls as the hits land, not when the update arrives.
struct BoardFXLife<Label: View>: View {
    let playerID: String
    let life: Int
    @ViewBuilder let label: (Int) -> Label
    @Environment(\.boardFXCardMotion) private var motion
    @Environment(\.boardFXClock) private var clock

    var body: some View {
        let counts = motion.lives[playerID] ?? []
        TimelineView(.animation(minimumInterval: 1 / 30, paused: counts.isEmpty)) { timeline in
            label(BoardFXLifeCount.shown(counts, total: life, now: BoardFXTime.slowdown == 1 ? timeline.date : BoardFXTime.now, origin: clock.origin(for:)))
        }
    }
}

extension View {
    /// On a look's portrait: it gives way to hits and swells with gifts.
    func boardFXSeat(_ playerID: String) -> some View { modifier(BoardFXSeatMotionModifier(playerID: playerID)) }
}
