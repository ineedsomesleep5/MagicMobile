import SwiftUI

/// The opening of a game: three stripes wipe the page away, both sides slam together along the cut, lightning runs through it, VS lands with a
/// blow that holds everything for five frames, then the names. Each side is filled to its edges by its commander's art
/// (`EmberLikeness`, `EmberVersusPlan`). The app says when it is over (`LookVersusModel.phase`).
struct EmberVersus: View {
    let model: LookVersusModel
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var known: [String: EmberLikeness] = [:]

    /// When nothing of it moves any more.
    static let length = 2.9

    var body: some View {
        let gone = model.phase >= 3, plan = Self.plan(model, known), known = known
        EmberMoment(length: Self.length) { EmberVersusScene(model: model, plan: plan, known: known, clock: $0) }
            .background(Color(hex: EmberStyle.ink))
            .background {
                ForEach([model.you] + model.opponents) { seat in
                    if !seat.commander.isEmpty { EmberLikenessReader(name: seat.commander, night: seat.mine ? .teal : .plum) { made in withAnimation(.easeOut(duration: 0.12)) { self.known[seat.id] = made } } }
                }
            }
            .scaleEffect(gone && !reduceMotion ? 1.05 : 1).opacity(gone || reduceMotion && model.phase < 1 ? 0 : 1)
    }

    static func plan(_ model: LookVersusModel, _ known: [String: EmberLikeness]) -> EmberVersusPlan {
        func sitter(_ seat: LookVersusModel.Seat) -> EmberSitter {
            var sitter = known[seat.id]?.sitter ?? .unknown
            sitter.words = words(seat).map { EmberLetters.width($0) }
            return sitter
        }
        return EmberVersusPlan(size: model.size, above: model.insets.top, below: model.insets.bottom, left: model.insets.leading, right: model.insets.trailing, you: sitter(model.you), them: model.opponents.map(sitter))
    }
    static func words(_ seat: LookVersusModel.Seat) -> [String] { EmberStyle.loud(seat.title).split(separator: " ").map(String.init) }
}

/// Fetches a commander's art unseen and hands over what becomes of it.
private struct EmberLikenessReader: View {
    let name: String
    let night: EmberLikeness.Night
    let ready: (EmberLikeness) -> Void
    @State private var arrived: UIImage?

    var body: some View {
        NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fill, artOnly: true, settled: { arrived = $0 }) { _, _ in Color.clear }
            .frame(width: 1, height: 1).clipped().opacity(0).allowsHitTesting(false).accessibilityHidden(true)
            .task(id: arrived.map(ObjectIdentifier.init)) {
                guard let arrived, let made = await EmberLikeness.of(arrived, name: name, night: night), !Task.isCancelled else { return }
                ready(made)
            }
    }
}

/// One moment of it.
struct EmberVersusScene: View {
    let model: LookVersusModel
    let plan: EmberVersusPlan
    let known: [String: EmberLikeness]
    /// Seconds since the page changed.
    let clock: Double

    /// The sides set out under the stripes, so that the last one opens on them, and meet (`LookManner.meets`).
    static let wipe = 0.24, meet = 0.3
    /// VS has landed, and nothing moves for five frames.
    static let blow = 0.68, hold = 5.0 / 60

    private var size: CGSize { model.size }
    /// The scene's own time, which stands still for those five frames.
    private var t: Double {
        let t = clock - Self.wipe
        return t < Self.blow ? t : max(Self.blow, t - Self.hold)
    }

    var body: some View {
        let t = t
        // Along the cut, a little more than the whole of it.
        let gone = 1.15 * (1 - EmberTime.out(EmberTime.part(clock, 0.1, Self.wipe + Self.meet - 0.1))), along = CGSize(width: (plan.high.x - plan.low.x) * gone, height: (plan.high.y - plan.low.y) * gone)
        let shake = EmberTime.shake(t, [(Self.meet, 13), (0.62, 10), (Self.blow, 10), (0.92, 8), (1.06, 8)])
        ZStack(alignment: .topLeading) {
            // The town every menu stands before, until the stripes have crossed it.
            if clock < Self.wipe { EmberNight(size: size, tall: 1.04) }
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(model.opponents.enumerated()), id: \.element.id) { index, seat in
                        if index < plan.theirs.count { EmberVersusArt(part: plan.theirs[index], likeness: known[seat.id], over: true, plan: plan, t: t) }
                    }
                    if plan.theirs.count > 1 { slices }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading).clipShape(EmberCorners(corners: plan.side(over: true))).offset(along)
                EmberVersusArt(part: plan.yours, likeness: known[model.you.id], over: false, plan: plan, t: t).offset(x: -along.width, y: -along.height)
                Image(uiImage: EmberVersusEdge.corners(plan)).resizable().frame(width: size.width, height: size.height).scaleEffect(1.07).opacity(EmberTime.part(t, Self.meet - 0.05, 0.1))
                seam(t)
                if let figure = known[model.you.id]?.figure { breaking(figure, t).offset(x: -along.width, y: -along.height) }
                light(t)
                names(t)
            }
            .offset(shake).opacity(clock < Self.wipe ? 0 : 1)
            if t >= 0.28, t < 0.52 { Color(hex: 0xFF7AD0).opacity(0.62 * (1 - EmberTime.part(t, 0.28, 0.24))).blendMode(.plusLighter) }
            EmberSweep(p: clock / 0.44, heading: 1, tail: -320)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
    }

    // MARK: The cut

    /// The bright cuts between several opponents.
    private var slices: some View {
        ForEach(1..<plan.theirs.count, id: \.self) { index in
            let shape = plan.theirs[index].shape, line = Path { $0.move(to: shape[0]); $0.addLine(to: shape[3]) }
            line.stroke(Color(hex: EmberStyle.ink), lineWidth: 8)
            line.stroke(Color(hex: EmberStyle.magenta), lineWidth: 4.5)
            line.stroke(.white, lineWidth: 1.8)
        }
    }

    /// The lightning that stays, along the cut. It comes with the blow.
    private func seam(_ t: Double) -> some View {
        Image(uiImage: EmberVersusEdge.lightning(plan)).resizable().frame(width: size.width, height: size.height)
            .scaleEffect(x: plan.wide ? 1 + 0.5 * (1 - EmberTime.out(EmberTime.part(t, 0.24, 0.3))) : 1, y: plan.wide ? 1 : 1 + 0.12 * (1 - EmberTime.out(EmberTime.part(t, 0.24, 0.3))))
            .opacity(EmberTime.part(t, 0.24, 0.06)).allowsHitTesting(false)
    }

    /// Your figure once more where it reaches over the lightning.
    private func breaking(_ figure: (image: UIImage, place: CGRect), _ t: Double) -> some View {
        let box = EmberSitter.on(figure.place, plan.yours.art)
        return Image(uiImage: figure.image).resizable().frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .modifier(EmberArrival(part: plan.yours, size: size, t: t))
            .clipShape(EmberCorners(corners: plan.side(over: false, lift: 46 * plan.unit)))
    }

    // MARK: Words

    @ViewBuilder private func names(_ t: Double) -> some View {
        ForEach(Array(model.opponents.enumerated()), id: \.element.id) { index, seat in
            if index < plan.theirs.count { name(seat, plan.theirs[index], fill: .rose, color: 0xFFD1E4, trailing: plan.theirs.count == 1, at: 0.8 + 0.1 * Double(index), t) }
        }
        name(model.you, plan.yours, fill: .cool, color: EmberStyle.frost, trailing: false, at: plan.theirs.count > 1 ? 1.1 : 0.94, t)
        LookBigWord(text: "VS", delay: Self.wipe + 0.46) { EmberLine(text: "VS", size: plan.big, fill: .metal(top: 0xFFFBE0, foot: 0xFFC21A, back: EmberStyle.magenta), align: .center) }
            .rotationEffect(.degrees(-6)).frame(width: plan.vs.width, height: plan.vs.height).offset(x: plan.vs.minX, y: plan.vs.minY)
    }

    /// The player's own name and rank, and under it the commander's, landing from `start` in the scene's time. They lean together.
    private func name(_ seat: LookVersusModel.Seat, _ part: EmberVersusPlan.Part, fill: EmberInk.Fill, color: UInt32, trailing: Bool, at start: Double, _ t: Double) -> some View {
        let words = EmberVersus.words(seat), lines = part.split.map { [words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")] } ?? [words.joined(separator: " ")]
        let side: Alignment = trailing ? .bottomTrailing : .bottomLeading, all = part.name.union(part.line), small = plan.theirs.count > 1 && !seat.mine
        let top = part.name.maxY < part.line.minY
        let player = EmberLine(text: [seat.name, seat.tier?.name].compactMap { $0 }.joined(separator: " · "), size: small ? 17 : max(19, 25 * plan.unit), fill: .plain(color), align: trailing ? .trailing : .leading)
            .frame(height: part.line.height).opacity(EmberTime.part(t, start + 0.18, 0.15))
        return VStack(alignment: trailing ? .trailing : .leading, spacing: 0) {
            if !top { player; Spacer(minLength: 0) }
            VStack(alignment: trailing ? .trailing : .leading, spacing: part.letters * 0.2) {
                ForEach(lines.indices, id: \.self) { index in
                    LookBigWord(text: lines[index], delay: Self.wipe + Self.hold + start + 0.12 * Double(index), pace: 1.4) { EmberLine(text: lines[index], size: part.letters, fill: fill, align: trailing ? .trailing : .leading) }
                }
            }
            if top { Spacer(minLength: 0); player }
        }
        .frame(width: all.width, height: all.height, alignment: side)
        .rotationEffect(.degrees(-EmberVersusPlan.lean), anchor: top ? .topTrailing : .bottomLeading)
        .offset(x: all.minX, y: all.minY)
    }

    // MARK: Lightning

    private func light(_ t: Double) -> some View {
        let u = plan.unit
        return Canvas { context, _ in
            let strength = EmberTime.part(t, 0.28, 0.05) * (0.82 + 0.18 * sin(t * 40)) * (1 - EmberTime.part(t, 1.1, 0.9)), middle = plan.cut(0.5)
            if strength > 0 { bolt(context, plan, strength, Int(t * 22), u) }
            context.emberGlow(CGPoint(x: plan.vs.midX, y: plan.vs.midY), 210 * u, 0xFFD24A, 0.55 * (1 - EmberTime.part(t, 0.62, 0.7)) * EmberTime.part(t, 0.46, 0.04) + 0.14 * EmberTime.part(t, 0.6, 0.3))
            context.emberSparks(t - 0.3, at: middle, count: 90, seed: 5, colors: [0xFFFFFF, EmberStyle.cyan, 0xFF9BE0, EmberStyle.gold], speed: 750, life: 0.9, fall: 150)
            context.emberSparks(t - Self.blow, at: CGPoint(x: plan.vs.midX, y: plan.vs.midY), count: 60, seed: 31, colors: [EmberStyle.yellow, 0xFFFFFF, EmberStyle.gold], speed: 500, life: 0.7, fall: 350)
        }
        .frame(width: size.width, height: size.height).allowsHitTesting(false)
    }

    private func bolt(_ context: GraphicsContext, _ plan: EmberVersusPlan, _ strength: Double, _ frame: Int, _ u: CGFloat) {
        let points = (0...15).map { i -> CGPoint in
            let inner = i % 15 != 0, at = plan.cut(1.025 - 1.05 * CGFloat(i) / 15)
            let along = inner ? (EmberTime.chance(i + frame * 17) - 0.5) * 17 : 0, across = inner ? (EmberTime.chance(i * 5 + frame * 31) - 0.5) * 31 : 0
            return CGPoint(x: at.x + (plan.wide ? across : along), y: at.y + (plan.wide ? along : across))
        }
        var path = Path(); path.addLines(points)
        var glow = context
        glow.opacity = strength * 0.8; glow.addFilter(.blur(radius: 9))
        glow.stroke(path, with: .color(Color(hex: EmberStyle.magenta)), lineWidth: 27 * u)
        var line = context
        line.opacity = strength
        line.stroke(path, with: .color(Color(hex: 0xFF9BE0)), lineWidth: 7 * u); line.stroke(path, with: .color(.white), lineWidth: 3.2 * u)
        for branch in 0..<5 {
            var at = points[2 + Int(EmberTime.chance(frame + branch * 9) * 12)], arm = Path()
            let down: CGFloat = EmberTime.chance(branch + frame) > 0.5 ? 1 : -1
            arm.move(to: at)
            for step in 0..<4 {
                let along = (EmberTime.chance(step + branch * 3 + frame) - 0.4) * 23, away = down * (7 + EmberTime.chance(step * 3 + frame) * 17)
                at.x += plan.wide ? away : along; at.y += plan.wide ? along : away
                arm.addLine(to: at)
            }
            line.stroke(arm, with: .color(Color(hex: 0xFFD3F2)), lineWidth: 2)
        }
    }
}

struct EmberCorners: Shape {
    let corners: [CGPoint]
    func path(in rect: CGRect) -> Path { Path { $0.addLines(corners); $0.closeSubpath() } }
}

/// The art lands a fifth too large, round its head, and goes on coming nearer very slowly.
private struct EmberArrival: ViewModifier {
    let part: EmberVersusPlan.Part
    let size: CGSize
    let t: Double

    func body(content: Content) -> some View {
        let land = 0.2 * (1 - EmberTime.out(EmberTime.part(t, 0.1, 0.45))), drift = 0.035 * EmberTime.part(t, 0.3, 2.3)
        let at = part.head.isEmpty ? CGPoint(x: part.box.midX, y: part.box.midY) : CGPoint(x: part.head.midX, y: part.head.midY)
        content.scaleEffect(1 + land + drift, anchor: UnitPoint(x: at.x / size.width, y: at.y / size.height))
    }
}

/// One commander's side: the art from edge to edge, the lightning's light falling in on it, and dark towards the page's corner and under the
/// name.
private struct EmberVersusArt: View {
    let part: EmberVersusPlan.Part
    let likeness: EmberLikeness?
    let over: Bool
    let plan: EmberVersusPlan
    let t: Double

    var body: some View {
        let size = plan.size, art = part.art, night = Color(hex: over ? 0x1C0426 : 0x031628)
        ZStack(alignment: .topLeading) {
            // Until the art is there, and where there is none: the painting.
            Image(uiImage: EmberVersusEdge.painting(plan)).resizable().frame(width: size.width, height: size.height).overlay(night.opacity(0.35))
            if let likeness {
                ZStack(alignment: .topLeading) {
                    Image(uiImage: likeness.ground).resizable().frame(width: art.width * (1 + 2 * EmberLikeness.reach.width), height: art.height * (1 + 2 * EmberLikeness.reach.height))
                        .offset(x: art.minX - art.width * EmberLikeness.reach.width, y: art.minY - art.height * EmberLikeness.reach.height)
                    Image(uiImage: likeness.art).resizable().interpolation(.high).frame(width: art.width, height: art.height).offset(x: art.minX, y: art.minY)
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .modifier(EmberArrival(part: part, size: size, t: t))
            }
            dusk(night)
            glow
            // A figure that can be told from its ground stands before it.
            if likeness?.figure != nil { night.opacity(0.18).frame(width: size.width * 2, height: size.height * 2).offset(x: -size.width / 2, y: -size.height / 2) }
            if let figure = likeness?.figure {
                let box = EmberSitter.on(figure.place, art)
                Image(uiImage: figure.image).resizable().interpolation(.high).frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .modifier(EmberArrival(part: part, size: size, t: t))
            }
            shade(night)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipShape(EmberCorners(corners: part.shape))
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Darker the further from the head, and there every grey takes the side's colour.
    private func dusk(_ night: Color) -> some View {
        let at = part.head.isEmpty ? CGPoint(x: part.box.midX, y: part.box.midY) : CGPoint(x: part.head.midX, y: part.head.midY), far = max(part.box.width, part.box.height)
        let color = Color(hex: over ? 0xC81E78 : 0x12A8BC)
        return ZStack {
            RadialGradient(stops: [.init(color: color.opacity(0), location: 0.16), .init(color: color.opacity(0.5), location: 0.6)], center: unit(at), startRadius: 0, endRadius: far).blendMode(.color)
            RadialGradient(stops: [.init(color: night.opacity(0), location: 0), .init(color: night.opacity(0), location: 0.38), .init(color: night.opacity(0.6), location: 1)], center: unit(at), startRadius: 0, endRadius: far)
        }
            .frame(width: plan.size.width * 2, height: plan.size.height * 2).offset(x: -plan.size.width / 2, y: -plan.size.height / 2)
    }

    /// Cyan on your side, magenta on theirs, strongest at the cut.
    private var glow: some View {
        let color = Color(hex: over ? EmberStyle.magenta : EmberStyle.cyan), from = plan.cut(0.5), far = (plan.wide ? plan.size.width * 0.2 : plan.size.height * 0.17) * (over ? -1 : 1) * (plan.wide ? -1 : 1)
        // Square to the cut.
        let dx = plan.high.x - plan.low.x, dy = plan.high.y - plan.low.y, long = hypot(dx, dy), to = CGPoint(x: from.x - dy / long * far, y: from.y + dx / long * far)
        return ZStack {
            // What is light there takes the colour; what is dark stays dark.
            LinearGradient(stops: [.init(color: color, location: 0), .init(color: color.opacity(0.4), location: 0.5), .init(color: color.opacity(0), location: 1)], startPoint: unit(from), endPoint: unit(to)).opacity(0.5).blendMode(.overlay)
            LinearGradient(stops: [.init(color: color.opacity(0.42), location: 0), .init(color: color.opacity(0), location: 0.32)], startPoint: unit(from), endPoint: unit(to)).blendMode(.screen)
        }
        .frame(width: plan.size.width * 2, height: plan.size.height * 2).offset(x: -plan.size.width / 2, y: -plan.size.height / 2)
    }

    /// Every light is twice as large as the page, so that nothing ends inside it while the sides come in and shake.
    private func unit(_ p: CGPoint) -> UnitPoint { UnitPoint(x: (p.x + plan.size.width / 2) / (plan.size.width * 2), y: (p.y + plan.size.height / 2) / (plan.size.height * 2)) }

    /// Under the name.
    private func shade(_ night: Color) -> some View {
        let all = part.name.union(part.line), ink = Color(hex: over ? 0x22052C : 0x04121F), top = part.name.maxY < part.line.minY, size = plan.size, soft = 60 * plan.unit, foot = !top && over && !plan.wide
        let from = top ? -size.height / 10 : all.minY - soft, to = top ? plan.words(part)[0].maxY + soft : foot ? all.maxY + 50 * plan.unit : size.height * 1.1
        return LinearGradient(stops: top ? [.init(color: ink.opacity(0.9), location: 0), .init(color: ink.opacity(0.7), location: 0.55), .init(color: ink.opacity(0), location: 1)]
                                  : [.init(color: ink.opacity(0), location: 0), .init(color: ink.opacity(0.6), location: 0.5), .init(color: ink.opacity(foot ? 0 : 0.8), location: 1)], startPoint: .top, endPoint: .bottom)
            .frame(width: size.width * 2, height: to - from).offset(x: -size.width / 2, y: from)
    }
}

/// The page's edges: the lightning along the cut, and the painted clash's shards in the far corners. Each drawn once.
@MainActor enum EmberVersusEdge {
    /// A thick comic bolt along the cut: ink, each side's colour, white. Its zigzag, its width and its forks are always the same.
    static func lightning(_ plan: EmberVersusPlan) -> UIImage {
        let faces = ([plan.yours] + plan.theirs).flatMap { [$0.head] + $0.others }.filter { !$0.isEmpty }
        return EmberPictures.kept("bolt|\(plan.size)|\(plan.theirs.count)|\(faces.map { "\(Int($0.midX)),\(Int($0.midY))" })") {
            EmberPictures.draw(plan.size, scale: 2) { cg in
                let dx = plan.high.x - plan.low.x, dy = plan.high.y - plan.low.y, long = hypot(dx, dy), u = plan.unit, way = CGPoint(x: dx / long, y: dy / long), off = CGPoint(x: -way.y, y: way.x)
                func at(_ along: CGFloat, _ away: CGFloat) -> CGPoint { CGPoint(x: plan.low.x + way.x * along + off.x * away, y: plan.low.y + way.y * along + off.y * away) }
                let count = max(8, Int(long / (36 * u)))
                let knees = (-1...count + 1).map { i in (along: long * CGFloat(i) / CGFloat(count) + (CGFloat(EmberTime.chance(i * 7 + 3)) - 0.5) * 22 * u, away: (i % 2 == 0 ? 1 : -1) * (5 + 11 * CGFloat(EmberTime.chance(i * 13 + 5))) * u) }
                func bolt(_ thick: CGFloat) -> CGPath {
                    let path = CGMutablePath(), half = knees.indices.map { (0.55 + 0.45 * CGFloat(EmberTime.chance($0 * 11 + 2))) * thick / 2 }
                    path.addLines(between: knees.indices.map { at(knees[$0].along, knees[$0].away - half[$0]) } + knees.indices.reversed().map { at(knees[$0].along, knees[$0].away + half[$0]) })
                    path.closeSubpath()
                    for fork in 0..<5 {
                        let knee = knees[1 + Int(EmberTime.chance(fork * 17 + 1) * Double(count - 1))], side: CGFloat = knee.away > 0 ? 1 : -1, reach = (24 + 26 * CGFloat(EmberTime.chance(fork * 5 + 9))) * u, width = thick * 0.2
                        // No fork over a face.
                        let tip = at(knee.along + reach, knee.away + side * reach), root = at(knee.along, knee.away), over = CGRect(x: min(tip.x, root.x), y: min(tip.y, root.y), width: abs(tip.x - root.x), height: abs(tip.y - root.y))
                        if faces.contains(where: { $0.insetBy(dx: -6 * u, dy: -6 * u).intersects(over) }) { continue }
                        path.addLines(between: [at(knee.along - width, knee.away), at(knee.along + reach * 0.45, knee.away + side * reach * 0.34), at(knee.along + reach * 0.4, knee.away + side * reach * 0.52), at(knee.along + reach, knee.away + side * reach),
                                                at(knee.along + reach * 0.62, knee.away + side * reach * 0.44), at(knee.along + reach * 0.7, knee.away + side * reach * 0.3), at(knee.along + width, knee.away)])
                        path.closeSubpath()
                    }
                    return path
                }
                let whole = bolt(25 * u)
                cg.setLineJoin(.miter)
                // Each side's own light on its own side.
                for over in [true, false] {
                    cg.saveGState()
                    let side = CGMutablePath(); side.addLines(between: plan.side(over: over)); side.closeSubpath(); cg.addPath(side); cg.clip()
                    let color = over ? EmberStyle.magenta : EmberStyle.cyan
                    cg.setShadow(offset: .zero, blur: 44 * u, color: EmberStyle.cg(color, 1)); cg.addPath(whole); cg.setFillColor(EmberStyle.cg(color, 1)); cg.fillPath(); cg.addPath(whole); cg.fillPath()
                    cg.setShadow(offset: .zero, blur: 0, color: nil)
                    cg.addPath(whole); cg.setStrokeColor(EmberStyle.cg(color, 1)); cg.setLineWidth(9 * u); cg.strokePath()
                    cg.restoreGState()
                }
                cg.setShadow(offset: .zero, blur: 9 * u, color: UIColor.white.cgColor)
                cg.addPath(whole); cg.setFillColor(UIColor.white.cgColor); cg.fillPath()
            }
        }
    }

    /// The painting turned so that its magenta is theirs and its cyan yours.
    private static func lay(_ cg: CGContext, _ plan: EmberVersusPlan) {
        guard let painting = UIImage(named: "ember-clash") else { return }
        let size = plan.size, tall = plan.wide ? max(size.width, size.height * 16 / 9) : max(size.height, size.width * 16 / 9), wide = tall * 9 / 16
        cg.saveGState()
        cg.translateBy(x: size.width / 2, y: size.height / 2); cg.rotate(by: plan.wide ? -.pi / 2 : .pi)
        painting.draw(in: CGRect(x: -wide / 2, y: -tall / 2, width: wide, height: tall))
        cg.restoreGState()
    }
    static func painting(_ plan: EmberVersusPlan) -> UIImage {
        EmberPictures.kept("clash|all|\(plan.size)") { EmberPictures.draw(plan.size, scale: 1) { lay($0, plan) } }
    }

    /// Only what lies towards the corners, and nothing near a head or a name.
    static func corners(_ plan: EmberVersusPlan) -> UIImage {
        let parts = [plan.yours] + plan.theirs
        return EmberPictures.kept("clash|corners|\(plan.size)|\(parts.map { "\(Int($0.head.midX)),\(Int($0.head.midY))" })") {
            EmberPictures.draw(plan.size, scale: 2) { cg in
                let size = plan.size, middle = CGPoint(x: size.width / 2, y: size.height / 2), space = CGColorSpaceCreateDeviceRGB()
                lay(cg, plan)
                cg.setBlendMode(.destinationIn)
                if let out = CGGradient(colorsSpace: space, colors: [0, 0, 0.55, 0.9].map { UIColor.black.withAlphaComponent($0).cgColor } as CFArray, locations: [0, 0.68, 0.86, 1]) {
                    cg.saveGState(); cg.translateBy(x: middle.x, y: middle.y); cg.scaleBy(x: size.width / 2 * 1.42, y: size.height / 2 * 1.42)
                    cg.drawRadialGradient(out, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: .drawsAfterEndLocation); cg.restoreGState()
                }
                cg.setBlendMode(.destinationOut)
                guard let hole = CGGradient(colorsSpace: space, colors: [1, 1, 0].map { UIColor.black.withAlphaComponent($0).cgColor } as CFArray, locations: [0, 0.6, 1]) else { return }
                for head in parts.flatMap({ [$0.head] + $0.others }) where !head.isEmpty {
                    let at = CGPoint(x: head.midX, y: head.midY)
                    cg.drawRadialGradient(hole, startCenter: at, startRadius: 0, endCenter: at, endRadius: max(head.width, head.height) * 1.25, options: [])
                }
            }
        }
    }
}
