import SwiftUI

/// The opening of a game: three stripes wipe the page away, both halves slide in along the cut, lightning runs through it, VS lands with a
/// blow that holds everything for five frames, then the names. The app says when it is over (`LookVersusModel.phase`). Upright and on its
/// side it is the same scene, by two plans (`EmberVersusPlan`).
struct EmberVersus: View {
    let model: LookVersusModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    /// When nothing of it moves any more.
    static let length = 2.6

    var body: some View {
        let gone = model.phase >= 3
        EmberMoment(length: Self.length) { EmberVersusScene(model: model, clock: $0) }
            .background(Color(hex: EmberStyle.ink))
            .scaleEffect(gone && !reduceMotion ? 1.05 : 1).opacity(gone || reduceMotion && model.phase < 1 ? 0 : 1)
    }
}

/// One moment of it.
struct EmberVersusScene: View {
    let model: LookVersusModel
    /// Seconds since the page changed.
    let clock: Double

    /// The halves set out under the stripes, and meet (`LookManner.meets`).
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
        let t = t, plan = EmberVersusPlan(size: size, above: model.insets.top, below: model.insets.bottom, left: model.insets.leading, right: model.insets.trailing)
        // Along the cut, a little more than the whole of it.
        let gone = 1.15 * (1 - EmberTime.out(EmberTime.part(t, 0, Self.meet))), along = CGSize(width: (plan.high.x - plan.low.x) * gone, height: (plan.high.y - plan.low.y) * gone)
        let shake = EmberTime.shake(t, [(Self.meet, 13), (0.62, 10), (Self.blow, 10), (0.92, 8), (1.06, 8)])
        ZStack(alignment: .topLeading) {
            // The town every menu stands before, until the stripes have crossed it.
            if clock < Self.wipe { EmberNight(size: size, tall: 1.04) }
            ZStack(alignment: .topLeading) {
                half(plan, over: true, t).offset(along)
                half(plan, over: false, t).offset(x: -along.width, y: -along.height)
                light(plan, t)
                names(plan, t)
            }
            .scaleEffect(1 + 0.03 * EmberTime.out(EmberTime.part(t, Self.meet, 2.1)), anchor: UnitPoint(x: 0.5, y: 0.52)).offset(shake).opacity(clock < Self.wipe ? 0 : 1)
            if t >= 0.28, t < 0.52 { Color(hex: 0xFF7AD0).opacity(0.62 * (1 - EmberTime.part(t, 0.28, 0.24))).blendMode(.plusLighter) }
            EmberSweep(p: clock / 0.5, heading: 1, tail: 0)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
    }

    private func half(_ plan: EmberVersusPlan, over: Bool, _ t: Double) -> some View {
        let drift = EmberTime.mix(over ? -14 : 14, 0, EmberTime.part(t, 0, 2.3))
        return ZStack(alignment: .topLeading) {
            EmberNight(size: size, tall: 1.06, picture: "ember-clash", band: plan.wide ? 0.4 : 0)
            if over, model.opponents.count > 1 { crowd(plan) } else {
                let seat = over ? model.opponents.first : model.you
                EmberHero(commander: seat.flatMap { $0.commander.isEmpty ? nil : $0.commander }, colors: [], scene: over ? plan.theirs : plan.yours, against: over, reach: 8, sinks: false)
                    .offset(x: drift + (over ? plan.theirsAt.x : 0), y: over ? plan.theirsAt.y : 0)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipShape(Side(corners: plan.side(over: over)))
    }

    /// More than one against you: a slanted picture for each, side by side over the cut.
    private func crowd(_ plan: EmberVersusPlan) -> some View {
        ForEach(Array(model.opponents.enumerated()), id: \.element.id) { index, seat in
            let box = plan.place(index, of: model.opponents.count)
            EmberArtPanel(commander: seat.commander, size: box.size, slant: 18, line: 3) { EmberPanelWords(title: seat.title, sub: seat.name, size: 30, room: box.width - 31) }
                .offset(x: box.minX, y: box.minY)
        }
    }

    @ViewBuilder private func names(_ plan: EmberVersusPlan, _ t: Double) -> some View {
        word("VS", size: plan.big, fill: .metal(top: 0xFFFBE0, foot: 0xFFC21A, back: EmberStyle.magenta), at: 0.46, room: plan.vs.width, lean: -6, .leading, in: plan.vs)
        if model.opponents.count == 1, let foe = model.opponents.first {
            word(foe.title, size: plan.letters, fill: .rose, at: 0.8, pace: 1.4, room: plan.theirName.width, lean: -3, .trailing, in: plan.theirName)
            line(foe, plan.theirLine, 0xFFD1E4, .trailing).opacity(EmberTime.part(t, 1.0, 0.15))
        }
        word(model.you.title, size: plan.letters * 1.1, fill: .cool, at: 0.94, pace: 1.4, room: plan.yourName.width, lean: -3, .leading, in: plan.yourName)
        line(model.you, plan.yourLine, EmberStyle.frost, .leading).opacity(EmberTime.part(t, 1.1, 0.15))
    }

    /// A word whose first letter sets out at `start` in the scene's time.
    private func word(_ text: String, size: CGFloat, fill: EmberInk.Fill, at start: Double, pace: Double = 1, room: CGFloat, lean: Double, _ side: Alignment, in box: CGRect) -> some View {
        let words = EmberStyle.loud(text), size = min(size, room / max(EmberLetters.width(words), 0.01))
        return LookBigWord(text: words, delay: Self.wipe + start + (start > Self.blow ? Self.hold : 0), pace: pace) { EmberLine(text: words, size: size, fill: fill, align: side) }
            .rotationEffect(.degrees(lean), anchor: side == .leading ? .bottomLeading : .bottomTrailing)
            .frame(width: box.width, height: box.height, alignment: side == .leading ? .bottomLeading : .bottomTrailing).offset(x: box.minX, y: box.minY)
    }

    /// The player's own name and rank, over their commander's.
    private func line(_ seat: LookVersusModel.Seat, _ box: CGRect, _ color: UInt32, _ side: Alignment) -> some View {
        EmberLine(text: [seat.name, seat.tier?.name].compactMap { $0 }.joined(separator: " · "), size: 20, fill: .plain(color), align: side)
            .frame(width: box.width, height: box.height, alignment: side).offset(x: box.minX, y: box.minY)
    }

    // MARK: Lightning

    private func light(_ plan: EmberVersusPlan, _ t: Double) -> some View {
        let u = plan.unit
        return Canvas { context, _ in
            let strength = EmberTime.part(t, 0.28, 0.05) * (0.82 + 0.18 * sin(t * 40)), middle = plan.cut(0.5)
            if strength > 0 { bolt(context, plan, strength, Int(t * 22), u) }
            context.emberGlow(CGPoint(x: plan.vs.midX, y: plan.vs.midY), 210 * u, 0xFFD24A, 0.55 * (1 - EmberTime.part(t, 0.62, 0.7)) * EmberTime.part(t, 0.46, 0.04) + 0.16 * EmberTime.part(t, 0.6, 0.3))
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
        line.stroke(path, with: .color(Color(hex: 0xFF9BE0)), lineWidth: 10 * u); line.stroke(path, with: .color(.white), lineWidth: 5 * u)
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

    private struct Side: Shape {
        let corners: [CGPoint]
        func path(in rect: CGRect) -> Path { Path { $0.addLines(corners); $0.closeSubpath() } }
    }
}
