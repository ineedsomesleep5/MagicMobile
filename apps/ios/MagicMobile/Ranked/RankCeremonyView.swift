import SwiftUI

/// The result screen's rank strip: the badge, then each pip filling or emptying in turn, with the
/// bonuses that earned extra pips.
struct RankProgressPanel: View {
    let change: RankChange
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var shownPoints: Int?

    private var shown: RankPosition { RankPosition(points: shownPoints ?? change.before.points) }

    var body: some View {
        if let left = change.placementLeft, left > 0 { placement(left: left) } else { ladder }
    }

    /// A placement match: how far through, with the climb kept for the end.
    private func placement(left: Int) -> some View {
        let played = RankLadder.placementMatches - left
        return HStack(spacing: 14) {
            RankBadge(position: .start, size: 64, showsPips: false, unplaced: true)
            VStack(alignment: .leading, spacing: 6) {
                Text(String(localized: "Placement \(played) of \(RankLadder.placementMatches)"))
                    .font(ArenaMenuStyle.title(20))
                    .foregroundStyle(ArenaMenuStyle.text)
                HStack(spacing: 5) {
                    ForEach(0..<RankLadder.placementMatches, id: \.self) { game in
                        Circle().fill(game < played ? AnyShapeStyle(ArenaMenuStyle.goldFill) : AnyShapeStyle(ArenaMenuStyle.veil(0.14)))
                            .frame(width: 10, height: 10)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .modifier(ArenaGlassPanel(cornerRadius: 12, opacity: 0.95))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Placement \(played) of \(RankLadder.placementMatches)"))
        .accessibilityIdentifier("rank.placement")
    }

    private var ladder: some View {
        HStack(spacing: 14) {
            RankBadge(position: shown, size: 64, showsPips: false)
                .id(shown.tier.rawValue * 10 + shown.division)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            VStack(alignment: .leading, spacing: 6) {
                Text(shown.title)
                    .font(ArenaMenuStyle.title(20))
                    .foregroundStyle(ArenaMenuStyle.text)
                if shown.tier == .mythic {
                    Label("\(shown.pips)", sign: "flame.fill")
                        .font(ArenaMenuStyle.font(14, .heavy)).foregroundStyle(shown.tier.tint)
                } else {
                    RankPips(filled: shown.pips, tier: shown.tier, size: 13,
                             highlight: shownPoints == nil ? nil : (change.pipDelta >= 0 ? shown.pips - 1 : shown.pips))
                }
                Text(deltaText)
                    .font(ArenaMenuStyle.font(14, .semibold))
                    .foregroundStyle(change.pipDelta > 0 ? ArenaMenuStyle.win : change.pipDelta < 0 ? ArenaMenuStyle.loss : ArenaMenuStyle.dim)
                if !change.bonuses.isEmpty {
                    Text(change.bonuses.map { $0 == .streak ? String(localized: "Win streak +1") : String(localized: "Underdog +1") }.joined(separator: " · "))
                        .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.emberWord)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .modifier(ArenaGlassPanel(cornerRadius: 12, opacity: 0.95))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Ranked: \(change.after.title). \(deltaText)"))
        .accessibilityIdentifier("rank.progress")
        .task { await play() }
    }

    private var deltaText: String {
        switch change.pipDelta {
        case let n where n > 0: return n == 1 ? String(localized: "+1 pip") : String(localized: "+\(n) pips")
        case let n where n < 0: return n == -1 ? String(localized: "−1 pip") : String(localized: "\(n) pips")
        default: return change.outcome == .loss ? String(localized: "No pips to lose") : String(localized: "No change")
        }
    }

    /// One pip at a time, so a crossing into the next division is seen.
    private func play() async {
        let from = change.before.points, to = change.after.points
        guard from != to else { return }
        if reduceMotion { shownPoints = to; return }
        try? await Task.sleep(for: .milliseconds(700))
        let step = to > from ? 1 : -1
        var value = from
        while value != to {
            value += step
            withAnimation(.spring(response: 0.38, dampingFraction: 0.6)) { shownPoints = value }
            GameAudio.shared.play(step > 0 ? .counter : .lifeLoss, volume: 0.7)
            try? await Task.sleep(for: .milliseconds(420))
        }
    }
}

/// A full-screen moment for moving up or down a division or tier. Up: the old badge charges,
/// bursts into embers and the new one slams down under turning light. Down: the badge cracks,
/// falls away and the lower one settles, dimmed.
struct RankCeremonyOverlay: View {
    let change: RankChange
    let done: () -> Void
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var stage = 0
    @State private var burstAt: Date?
    @State private var finished = false
    @State private var spinStart = Date()

    private var placed: Bool { change.kind == .placed }
    private var promoted: Bool { placed || change.after > change.before }
    private var tierChange: Bool { change.after.tier != change.before.tier }

    var body: some View {
        Group {
            if LookSkin.look == .today { classic } else {
                LookMomentStage(kind: promoted ? .rise : .fall, tint: promoted ? change.after.tier.tint : Color(white: 0.55), landed: stage >= 2, open: stage > 0) {
                    badges
                } words: { skin in
                    titleBlock(skin).opacity(stage >= 3 ? 1 : 0)
                } foot: {
                    leave
                }
            }
        }
        // Only Continue closes it, so a stray tap never skips the moment.
        .contentShape(Rectangle())
        .onTapGesture {}
        .accessibilityElement(children: .contain)
        .accessibilityLabel(placed ? String(localized: "Placed in \(change.after.title)") : promoted ? String(localized: "Ranked up to \(change.after.title)") : String(localized: "Ranked down to \(change.after.title)"))
        .accessibilityIdentifier("rank.ceremony")
        .task { await run() }
    }

    private var classic: some View {
        ZStack {
            ArenaGlass.ground.opacity(stage > 0 ? 0.95 : 0).ignoresSafeArea()
            if promoted && stage >= 2 { RankLightRays(tint: change.after.tier.tint).transition(.opacity) }
            if let burstAt { RankEmberBurst(start: burstAt, tint: promoted ? change.after.tier.tint : Color(white: 0.55), upward: promoted) }
            VStack(spacing: 18) {
                Spacer(minLength: 0)
                badges.frame(height: 220)
                titleBlock(.current).opacity(stage >= 3 ? 1 : 0)
                Spacer(minLength: 0)
                leave.frame(maxWidth: 440).frame(height: 56).padding(.bottom, 20)
            }
            .padding(.horizontal, 24)
        }
    }

    private var badges: some View {
        ZStack {
            if stage < 2 { oldBadge }
            if stage >= 2 { newBadge }
        }
    }

    @ViewBuilder private var leave: some View {
        if finished {
            Button(String(localized: "Continue"), action: close).buttonStyle(ArenaPlayButtonStyle(fontSize: 21))
                .accessibilityIdentifier("rank.ceremony.continue")
        } else {
            Color.clear
        }
    }

    private var oldBadge: some View {
        RankBadge(position: placed ? .start : change.before, size: 170, showsPips: false,
                  spin: stage == 1 && promoted ? .init(start: spinStart, turns: 1, duration: 0.9) : nil, unplaced: placed)
            .scaleEffect(stage == 1 ? (promoted ? 1.1 : 0.96) : 1)
            .modifier(RankShake(amount: stage == 1 ? (promoted ? 3 : 7) : 0))
            .overlay { if !promoted && stage >= 1 { RankCracks(progress: stage >= 1 ? 1 : 0).frame(width: 150, height: 150) } }
            .saturation(!promoted && stage >= 1 ? 0.3 : 1)
            .brightness(promoted && stage == 1 ? 0.15 : 0)
            .shadow(color: (promoted ? change.before.tier.tint : .black).opacity(stage == 1 ? 0.9 : 0.4), radius: stage == 1 ? 30 : 8)
            // One picture, and a fade of its own: under the new badge's bouncing spring it stayed a hair above nothing, and its division tag
            // stood there alone at full strength.
            .compositingGroup()
            .transition(promoted ? .scale(scale: 1.8).combined(with: .opacity).animation(.easeOut(duration: 0.22))
                                 : .offset(y: 260).combined(with: .opacity))
    }

    private var newBadge: some View {
        RankBadge(position: change.after, size: 190, showsPips: false,
                  spin: .init(start: burstAt ?? Date(), turns: promoted ? 3 : 1, duration: promoted ? 1.6 : 1.1, reverse: !promoted))
            .shadow(color: promoted ? change.after.tier.tint.opacity(0.85) : .black.opacity(0.5), radius: promoted ? 34 : 10)
            .saturation(promoted ? 1 : 0.75)
            .transition(promoted ? .scale(scale: 2.2).combined(with: .opacity)
                                 : .offset(y: -120).combined(with: .opacity))
    }

    private func titleBlock(_ skin: LookSkin) -> some View {
        VStack(spacing: 4) {
            LookBigWord(text: change.after.title, quiet: !promoted, ready: stage >= 3) {
                Text(change.after.title)
                    .font(ArenaMenuStyle.title(44)).foregroundStyle(skin.text)
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
            .shadow(color: skin.light ? .clear : (promoted ? change.after.tier.tint : .black).opacity(0.7), radius: LookSkin.look == .ink ? 0 : 14)
            Text(placed ? String(localized: "Placed")
                 : promoted ? (tierChange ? String(localized: "New rank") : String(localized: "Ranked up"))
                 : String(localized: "Ranked down"))
                .font(ArenaMenuStyle.font(16, .semibold)).foregroundStyle(promoted ? skin.gold : skin.loss)
        }
        .multilineTextAlignment(.center)
    }

    private func run() async {
        if reduceMotion {
            stage = 3; finished = true
            GameAudio.shared.play(promoted ? .victory : .defeat, volume: 0.6)
            return
        }
        spinStart = Date()
        withAnimation(.easeOut(duration: 0.3)) { stage = 1 }
        GameAudio.shared.play(promoted ? .ability : .lifeLoss)
        try? await BoardFXTime.sleep(promoted ? 0.9 : 1.1)
        burstAt = Date()
        GameAudio.shared.play(promoted ? .commanderCast : .death)
        withAnimation(promoted ? .spring(response: 0.5, dampingFraction: 0.55) : .easeIn(duration: 0.6)) { stage = 2 }
        try? await BoardFXTime.sleep(0.65)
        withAnimation(.easeOut(duration: 0.45)) { stage = 3 }
        if promoted { GameAudio.shared.play(.victory, volume: 0.55) }
        try? await BoardFXTime.sleep(0.7)
        finished = true
    }

    private func close() {
        GameAudio.shared.play(.uiConfirm)
        done()
    }
}

/// Slow turning shafts of light behind a new badge.
private struct RankLightRays: View {
    let tint: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let angle = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 24) / 24 * 360
            Canvas { canvas, size in
                let center = CGPoint(x: size.width / 2, y: size.height * 0.42)
                let radius = max(size.width, size.height)
                for index in 0..<12 {
                    let start = Angle.degrees(angle + Double(index) * 30)
                    var wedge = Path()
                    wedge.move(to: center)
                    wedge.addArc(center: center, radius: radius, startAngle: start, endAngle: start + .degrees(9), clockwise: false)
                    wedge.closeSubpath()
                    canvas.fill(wedge, with: .radialGradient(Gradient(colors: [tint.opacity(0.35), .clear]),
                                                             center: center, startRadius: 0, endRadius: radius * 0.6))
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Embers thrown out from the badge: up and out for a promotion, falling ash for a demotion.
private struct RankEmberBurst: View {
    let start: Date
    let tint: Color
    let upward: Bool
    private static let count = 46

    var body: some View {
        TimelineView(.animation(minimumInterval: DeviceHeat.shared.effectsFrameInterval)) { context in
            let t = context.date.timeIntervalSince(start)
            Canvas { canvas, size in
                guard t < 2.6 else { return }
                let center = CGPoint(x: size.width / 2, y: size.height * 0.42)
                for index in 0..<Self.count {
                    // A fixed spread per ember, so the burst looks the same each frame.
                    let seed = Double(index) * 12.9898
                    let angle = (seed.truncatingRemainder(dividingBy: 6.283))
                    let speed = 120 + (seed * 7).truncatingRemainder(dividingBy: 220)
                    let gravity = upward ? -40.0 : 260.0
                    let x = center.x + cos(angle) * speed * t
                    let y = center.y + sin(angle) * speed * t * (upward ? 1 : 0.4) + 0.5 * gravity * t * t
                    let life = max(0, 1 - t / 2.4)
                    let radius = (2 + (seed * 3).truncatingRemainder(dividingBy: 4)) * life
                    let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    canvas.fill(Path(ellipseIn: rect), with: .color(tint.opacity(life)))
                    canvas.fill(Path(ellipseIn: rect.insetBy(dx: -radius, dy: -radius)), with: .color(tint.opacity(life * 0.25)))
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Cracks spreading across a badge that is about to fall.
private struct RankCracks: View {
    var progress: CGFloat

    var body: some View {
        Canvas { canvas, size in
            let w = size.width, h = size.height
            let lines: [[CGPoint]] = [
                [.init(x: 0.5, y: 0.45), .init(x: 0.38, y: 0.3), .init(x: 0.33, y: 0.12)],
                [.init(x: 0.5, y: 0.45), .init(x: 0.66, y: 0.36), .init(x: 0.82, y: 0.38)],
                [.init(x: 0.5, y: 0.45), .init(x: 0.55, y: 0.62), .init(x: 0.47, y: 0.86)],
                [.init(x: 0.55, y: 0.62), .init(x: 0.72, y: 0.7)],
                [.init(x: 0.38, y: 0.3), .init(x: 0.2, y: 0.4)],
            ]
            for line in lines {
                var path = Path()
                path.addLines(line.map { CGPoint(x: $0.x * w, y: $0.y * h) })
                canvas.stroke(path.trimmedPath(from: 0, to: progress), with: .color(.black.opacity(0.85)), lineWidth: 3)
                canvas.stroke(path.trimmedPath(from: 0, to: progress), with: .color(ArenaMenuStyle.veil(0.35)), lineWidth: 1)
            }
        }
        .animation(.easeOut(duration: 0.6), value: progress)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A quick tremble while a badge charges or cracks.
private struct RankShake: ViewModifier {
    var amount: CGFloat

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: DeviceHeat.shared.effectsFrameInterval, paused: amount == 0)) { context in
            content.offset(x: amount == 0 ? 0 : amount * sin(context.date.timeIntervalSinceReferenceDate * 60))
        }
    }
}
