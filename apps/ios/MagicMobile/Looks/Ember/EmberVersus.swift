import SwiftUI

/// The opening of a game: three stripes wipe the page away, both halves slide in along the cut, lightning runs through it, VS lands at the
/// left with a blow that holds everything for five frames, then the names. Over in two and a half seconds; a tap ends it. The same seats
/// as `VersusIntroOverlay`, which hands over to this one where Ember is on and the phone stands upright.
struct EmberVersus: View {
    let you: VersusIntroOverlay.Seat
    let opponents: [VersusIntroOverlay.Seat]
    let finished: () -> Void
    @State private var leaving = false

    static let length = 2.6

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets, size = CGSize(width: proxy.size.width, height: proxy.size.height + insets.top + insets.bottom)
            EmberMoment(length: Self.length) { EmberVersusScene(you: you, opponents: opponents, size: size, above: insets.top, below: insets.bottom, clock: $0) }
                .frame(width: size.width, height: size.height).offset(y: -insets.top)
        }
        .background(Color(hex: EmberStyle.ink).ignoresSafeArea())
        .opacity(leaving ? 0 : 1).scaleEffect(leaving ? 1.05 : 1)
        .contentShape(Rectangle()).onTapGesture(perform: leave).allowsHitTesting(!leaving)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(you.name) versus \(opponents.map(\.name).joined(separator: ", "))")
        .task {
            try? await Task.sleep(for: .seconds(EmberVersusScene.wipe + 0.6))
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            try? await Task.sleep(for: .seconds(Self.length - EmberVersusScene.wipe - 0.6 + (opponents.count > 1 ? 0.4 : 0)))
            if !Task.isCancelled { leave() }
        }
    }

    private func leave() {
        guard !leaving else { return }
        withAnimation(.easeIn(duration: 0.3)) { leaving = true }
        Task { try? await Task.sleep(for: .milliseconds(320)); finished() }
    }
}

/// One moment of it.
struct EmberVersusScene: View {
    let you: VersusIntroOverlay.Seat
    let opponents: [VersusIntroOverlay.Seat]
    let size: CGSize
    let above: CGFloat, below: CGFloat
    /// Seconds since the page changed.
    let clock: Double

    /// The halves set out under the stripes.
    static let wipe = 0.24
    /// VS has landed, and nothing moves for five frames.
    static let blow = 0.75, hold = 5.0 / 60

    /// The scene's own time, which stands still for those five frames.
    private var t: Double {
        let t = clock - Self.wipe
        return t < Self.blow ? t : max(Self.blow, t - Self.hold)
    }

    var body: some View {
        let t = t, plan = EmberVersusPlan(size: size, above: above, below: below), u = size.width / 390
        let gone = 1 - EmberTime.out(EmberTime.part(t, 0, 0.3)), shake = EmberTime.shake(t, [(0.3, 13), (0.5, 10), (0.62, 10), (0.86, 8), (1.02, 8)])
        ZStack(alignment: .topLeading) {
            // The town every menu stands before, until the stripes have crossed it.
            if clock < Self.wipe { EmberNight(size: size, tall: 1.04) }
            ZStack(alignment: .topLeading) {
                half(plan, over: true, t).offset(x: size.width * 1.15 * gone, y: -size.height * 0.29 * gone)
                half(plan, over: false, t).offset(x: -size.width * 1.15 * gone, y: size.height * 0.29 * gone)
                light(plan, t, u)
                names(plan, t, u)
            }
            .scaleEffect(1 + 0.03 * EmberTime.out(EmberTime.part(t, 0.3, 2.1)), anchor: UnitPoint(x: 0.5, y: 0.52)).offset(shake).opacity(clock < Self.wipe ? 0 : 1)
            if t >= 0.28, t < 0.52 { Color(hex: 0xFF7AD0).opacity(0.62 * (1 - EmberTime.part(t, 0.28, 0.24))).blendMode(.plusLighter) }
            EmberWipe(time: clock)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
    }

    private func half(_ plan: EmberVersusPlan, over: Bool, _ t: Double) -> some View {
        let drift = EmberTime.mix(over ? -14 : 14, 0, EmberTime.part(t, 0, 2.3))
        return ZStack(alignment: .topLeading) {
            EmberNight(size: size, tall: 1.06, picture: "ember-clash")
            if over, opponents.count > 1 { crowd(plan) } else {
                let seat = over ? opponents.first : you
                EmberHero(commander: seat?.commander, colors: [], scene: over ? plan.theirs : plan.yours, against: over, reach: 8, sinks: false).offset(x: drift)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipShape(Side(left: plan.left + (over ? -3 : 3), right: plan.right + (over ? -3 : 3), over: over))
    }

    /// More than one against you: a slanted picture for each, side by side over the cut.
    private func crowd(_ plan: EmberVersusPlan) -> some View {
        let count = CGFloat(opponents.count), wide = (size.width - 20) / count, top = max(above, 16) + 8
        return ForEach(Array(opponents.enumerated()), id: \.element.id) { index, seat in
            let x = 10 + CGFloat(index) * wide, room = plan.cut(at: x + wide) - 30 - top
            EmberArtPanel(commander: seat.commander, size: CGSize(width: wide - 9, height: min(room, size.height * 0.36)), slant: 18, line: 3) { EmberPanelWords(title: title(seat), sub: title(seat) == seat.name ? nil : seat.name, size: 30, room: wide - 40) }
                .offset(x: x, y: top)
        }
    }

    @ViewBuilder private func names(_ plan: EmberVersusPlan, _ t: Double, _ u: CGFloat) -> some View {
        let letters = 74 * min(u, size.height / 844)
        word("VS", size: 124 * min(u, size.height / 844), fill: .metal(top: 0xFFFBE0, foot: 0xFFC21A, back: EmberStyle.magenta), fall: EmberFall(start: 0.46, step: 0.13), t, room: plan.vs.width, lean: -6, .leading, in: plan.vs)
        if opponents.count == 1, let foe = opponents.first {
            word(title(foe), size: letters, fill: .rose, fall: EmberFall(start: 0.8, step: 0.035), t, room: plan.theirName.width, lean: -3, .trailing, in: plan.theirName)
            line(foe, plan.theirLine, 0xFFD1E4, .trailing).opacity(EmberTime.part(t, 1.0, 0.15))
        }
        word(title(you), size: letters * 1.1, fill: .cool, fall: EmberFall(start: 0.94, step: 0.035), t, room: plan.yourName.width, lean: -3, .leading, in: plan.yourName)
        line(you, plan.yourLine, EmberStyle.frost, .leading).opacity(EmberTime.part(t, 1.1, 0.15))
    }

    private func word(_ text: String, size: CGFloat, fill: EmberInk.Fill, fall: EmberFall, _ t: Double, room: CGFloat, lean: Double, _ side: Alignment, in box: CGRect) -> some View {
        let words = EmberStyle.loud(text), size = min(size, room / max(EmberLetters.width(words), 0.01))
        return Group {
            if t < fall.length(words.count), EmberLetters.draws(words) { EmberFallingLine(text: words, size: size, fill: fill, fall: fall, time: t) }
            else { EmberLine(text: words, size: size, fill: fill, align: side) }
        }
        .rotationEffect(.degrees(lean), anchor: side == .leading ? .bottomLeading : .bottomTrailing)
        .frame(width: box.width, height: box.height, alignment: side == .leading ? .bottomLeading : .bottomTrailing).offset(x: box.minX, y: box.minY)
    }

    /// The player's own name and rank, under their commander's.
    private func line(_ seat: VersusIntroOverlay.Seat, _ box: CGRect, _ color: UInt32, _ side: Alignment) -> some View {
        let parts = [title(seat) == seat.name ? nil : seat.name, seat.tier?.name].compactMap { $0 }
        return EmberLine(text: parts.joined(separator: " · "), size: 20, fill: .plain(color), align: side).frame(width: box.width, height: box.height, alignment: side).offset(x: box.minX, y: box.minY)
    }
    /// A short form of the commander's name is the large one for everyone.
    private func title(_ seat: VersusIntroOverlay.Seat) -> String { seat.commander.map(ShowcaseText.short) ?? seat.name }

    // MARK: Lightning

    private func light(_ plan: EmberVersusPlan, _ t: Double, _ u: CGFloat) -> some View {
        Canvas { context, _ in
            let strength = EmberTime.part(t, 0.28, 0.05) * (0.82 + 0.18 * sin(t * 40)), middle = CGPoint(x: size.width / 2, y: plan.cut(at: size.width / 2))
            if strength > 0 { bolt(context, plan, strength, Int(t * 22), u) }
            context.emberGlow(CGPoint(x: plan.vs.midX, y: plan.vs.midY), 210 * u, 0xFFD24A, 0.55 * (1 - EmberTime.part(t, 0.62, 0.7)) * EmberTime.part(t, 0.46, 0.04) + 0.16 * EmberTime.part(t, 0.6, 0.3))
            context.emberSparks(t - 0.3, at: middle, count: 90, seed: 5, colors: [0xFFFFFF, EmberStyle.cyan, 0xFF9BE0, EmberStyle.gold], speed: 750, life: 0.9, fall: 150)
            context.emberSparks(t - 0.6, at: CGPoint(x: plan.vs.midX, y: plan.vs.midY), count: 60, seed: 31, colors: [EmberStyle.yellow, 0xFFFFFF, EmberStyle.gold], speed: 500, life: 0.7, fall: 350)
        }
        .frame(width: size.width, height: size.height).allowsHitTesting(false)
    }

    private func bolt(_ context: GraphicsContext, _ plan: EmberVersusPlan, _ strength: Double, _ frame: Int, _ u: CGFloat) {
        let points = (0...15).map { i -> CGPoint in
            let inner = i % 15 != 0, x = size.width * (1.025 - 1.05 * Double(i) / 15)
            return CGPoint(x: x + (inner ? (EmberTime.chance(i + frame * 17) - 0.5) * 17 : 0), y: plan.cut(at: x) + (inner ? (EmberTime.chance(i * 5 + frame * 31) - 0.5) * 31 : 0))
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
            for step in 0..<4 { at.x += (EmberTime.chance(step + branch * 3 + frame) - 0.4) * 23; at.y += down * (7 + EmberTime.chance(step * 3 + frame) * 17); arm.addLine(to: at) }
            line.stroke(arm, with: .color(Color(hex: 0xFFD3F2)), lineWidth: 2)
        }
    }

    private struct Side: Shape {
        let left: CGFloat, right: CGFloat, over: Bool
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.addLines(over ? [CGPoint(x: -40, y: -40), CGPoint(x: rect.width + 40, y: -40), CGPoint(x: rect.width + 40, y: right - 40 * (left - right) / rect.width), CGPoint(x: -40, y: left + 40 * (left - right) / rect.width)]
                                   : [CGPoint(x: -40, y: left + 40 * (left - right) / rect.width), CGPoint(x: rect.width + 40, y: right - 40 * (left - right) / rect.width), CGPoint(x: rect.width + 40, y: rect.height + 40), CGPoint(x: -40, y: rect.height + 40)])
                path.closeSubpath()
            }
        }
    }
}
