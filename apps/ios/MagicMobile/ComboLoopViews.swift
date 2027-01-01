import SwiftUI

/// The combo loop shortcut on the board (ComboLoop): the offer after three identical rounds (what a round does, a count
/// picker, until I can't, until they lose), the repeating card with its last rounds and Stop (over a scrim that keeps
/// stray taps off the board), and the closing line. Android's ComboLoopOverlay matches it.
struct ComboLoopOverlay: View {
    @ObservedObject var session: OnDeviceSession
    @State private var count = ComboLoop.pickerDefault
    @Environment(\.magicReduceMotion) private var reduceMotion
    /// The Arena board wears its glass here too, and shows a running loop as a slim bar.
    @AppStorage(BoardMode.key) private var boardMode = BoardMode.defaultValue
    private var arena: Bool { BoardMode.resolved(boardMode) == .arena }

    var body: some View {
        content.environment(\.arenaBoard, arena)
    }

    private var content: some View {
        ZStack(alignment: .top) {
            if let run = session.comboRun, let rounds = session.comboFinishing {
                finishing(run, rounds: rounds)
            } else if let run = session.comboRun {
                Color.black.opacity(arena ? 0.001 : 0.35).ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {}
                    .accessibilityHidden(true)
                if arena, LookSkin.look != .today { ComboCounter(rounds: run.done, still: reduceMotion) }
                if arena { runningBar(run).padding(.top, 56) } else { running(run).padding(.top, 70) }
            } else if let round = session.comboOffer {
                offer(round).padding(.top, 70).transition(.move(edge: .top).combined(with: .opacity))
            } else if let result = session.comboResult {
                resultLine(result).padding(.top, 70).transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: result) {
                        try? await Task.sleep(nanoseconds: 9_000_000_000)
                        if session.comboResult == result { withAnimation { session.comboResult = nil } }
                    }
            }
        }
        .padding(.horizontal, 16)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 0.85), value: session.comboOffer)
        .animation(.easeOut(duration: 0.2), value: session.comboRun)
        .animation(.easeOut(duration: 0.2), value: session.comboResult)
    }

    // MARK: Offer

    private func offer(_ round: [ComboStep]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(sign: "arrow.triangle.2.circlepath").font(.system(size: 16, weight: .bold)).foregroundStyle(BrandTheme.brassGradient)
                Text(String(localized: "Loop spotted")).font(ArenaMenuStyle.title(16, .black))
                Spacer(minLength: 4)
                Button { GameAudio.shared.play(.uiBack); session.declineComboLoop() } label: {
                    LookClose { Image(sign: "xmark").font(.system(size: 12, weight: .black)).frame(width: 36, height: 36).contentShape(Rectangle()) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Not now"))
                .accessibilityIdentifier("comboLoop.decline")
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(String(localized: "EACH ROUND")).font(ArenaMenuStyle.title(.plate(10), .heavy)).tracking(1.2).foregroundStyle(BrandTheme.brassGradient)
                ForEach(Array(ComboLoop.preview(round).enumerated()), id: \.offset) { _, line in
                    Label(line, sign: "chevron.right").labelStyle(PreviewLineStyle())
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("comboLoop.preview")
            Text(String(localized: "Every step is still checked by the rules. It waits for your own triggers, keeps the same target until it's gone, and stops if an opponent responds."))
                .font(ArenaMenuStyle.title(.plate(11), .regular)).opacity(0.7).fixedSize(horizontal: false, vertical: true)
            picker
            HStack(spacing: 6) {
                Button(String(localized: "Repeat \(count)×")) { start(.times(count)) }
                    .buttonStyle(TavernButtonStyle(kind: .primary, compact: true))
                    .accessibilityIdentifier("comboLoop.repeat")
                Button(String(localized: "Until I can't")) { start(.untilCant) }
                    .buttonStyle(TavernButtonStyle(kind: .secondary, compact: true))
                    .accessibilityIdentifier("comboLoop.untilCant")
                // Only when the rounds so far show it wins and no opponent can visibly answer; it then finishes at once.
                let forecast = session.comboWinForecast
                Button(forecast?.canFinish == true ? String(localized: "Until they lose · \(forecast!.rounds)") : String(localized: "Until they lose")) {
                    start(.untilWin)
                }
                .buttonStyle(TavernButtonStyle(kind: forecast?.canFinish == true ? .primary : .secondary, compact: true))
                .disabled(forecast?.canFinish != true)
                .shadow(color: forecast?.canFinish == true ? TavernPalette.ember.opacity(0.8) : .clear, radius: 8)
                .accessibilityIdentifier("comboLoop.untilWin")
            }
            if session.comboWinForecast?.canFinish != true {
                Text(session.comboWinForecast == nil
                     ? String(localized: "Until they lose needs a round that takes the same life (or poison) from every opponent.")
                     : String(localized: "Until they lose waits while an opponent holds cards and an untapped land."))
                    .font(ArenaMenuStyle.title(.plate(11), .regular)).opacity(0.65).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("comboLoop.untilWin.reason")
            }
        }
        .foregroundStyle(TavernPalette.parchment)
        .padding(14)
        .frame(maxWidth: 460)
        .modifier(TavernPanelChrome(tavern: true, cornerRadius: 14))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("comboLoop.offer")
    }

    /// − count +, with +5 and +10.
    private var picker: some View {
        HStack(spacing: 8) {
            stepButton("minus", String(localized: "One fewer"), "comboLoop.minus") { count = max(1, count - 1) }
                .disabled(count <= 1)
            Text("\(count)")
                .font(ArenaMenuStyle.title(22, .black)).monospacedDigit()
                .frame(minWidth: 44)
                .contentTransition(.numericText())
                .accessibilityIdentifier("comboLoop.count")
            stepButton("plus", String(localized: "One more"), "comboLoop.plus") { count = min(ComboLoop.maxRepeats, count + 1) }
                .disabled(count >= ComboLoop.maxRepeats)
            Spacer(minLength: 4)
            Button("+5") { bump(5) }.buttonStyle(TavernButtonStyle(kind: .secondary, compact: true)).accessibilityIdentifier("comboLoop.plus5")
            Button("+10") { bump(10) }.buttonStyle(TavernButtonStyle(kind: .secondary, compact: true)).accessibilityIdentifier("comboLoop.plus10")
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue(String(localized: "\(count) rounds"))
    }

    private func stepButton(_ symbol: String, _ label: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button {
            GameAudio.shared.play(.uiTick)
            withAnimation(.snappy) { action() }
        } label: {
            Image(sign: symbol).font(.system(size: 14, weight: .black))
                .frame(width: 40, height: 40)
                .background {
                    if LookSkin.look != .today { LookWell(round: true) } else {
                        Circle().fill(arena ? AnyShapeStyle(ArenaMenuStyle.veil(0.1)) : AnyShapeStyle(TavernPalette.leather))
                            .overlay(Circle().strokeBorder(TavernPalette.brass.opacity(0.7), lineWidth: arena ? 1 : 1.5))
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func bump(_ by: Int) {
        GameAudio.shared.play(.uiTick)
        withAnimation(.snappy) { count = min(ComboLoop.maxRepeats, count + by) }
    }

    // MARK: Running

    private func running(_ run: OnDeviceSession.ComboRun) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(sign: "arrow.triangle.2.circlepath").font(.system(size: 16, weight: .bold)).foregroundStyle(BrandTheme.brassGradient)
                    .rotationEffect(.degrees(reduceMotion ? 0 : Double(run.done) * 90))
                    .animation(.easeInOut(duration: 0.3), value: run.done)
                Text(title(run)).font(ArenaMenuStyle.title(16, .black)).monospacedDigit()
            }
            if let target = run.mode.count {
                ProgressView(value: Double(run.done), total: Double(max(target, 1))).tint(TavernPalette.ember)
            }
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(run.lines.enumerated()), id: \.offset) { index, line in
                    Text(line).font(ArenaMenuStyle.title(.plate(12), .regular)).lineLimit(1)
                        .opacity(index == run.lines.count - 1 ? 0.95 : 0.55)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("comboLoop.rounds")
            Button { GameAudio.shared.play(.uiBack); session.stopComboLoop() } label: {
                Label(String(localized: "Stop"), sign: "stop.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(TavernButtonStyle(kind: .danger, compact: false))
            .accessibilityIdentifier("comboLoop.stop")
        }
        .foregroundStyle(TavernPalette.parchment)
        .padding(16)
        .frame(maxWidth: 400)
        .modifier(TavernPanelChrome(tavern: true, cornerRadius: 14))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("comboLoop.running")
    }

    /// The Arena board's running loop: one glass bar under the top edge (its rounds, progress and Stop), the board
    /// left in view.
    private func runningBar(_ run: OnDeviceSession.ComboRun) -> some View {
        HStack(spacing: 10) {
            Image(sign: "arrow.triangle.2.circlepath").font(.system(size: 15, weight: .bold)).foregroundStyle(BrandTheme.brassGradient)
                .rotationEffect(.degrees(reduceMotion ? 0 : Double(run.done) * 90))
                .animation(.easeInOut(duration: 0.3), value: run.done)
            VStack(alignment: .leading, spacing: 3) {
                Text(title(run)).font(ArenaMenuStyle.title(14)).monospacedDigit().lineLimit(1)
                if let line = run.lines.last {
                    Text(line).font(ArenaMenuStyle.title(.plate(11), .regular)).lineLimit(1).opacity(0.7)
                }
                if let target = run.mode.count {
                    ProgressView(value: Double(run.done), total: Double(max(target, 1))).tint(TavernPalette.ember)
                }
            }
            Spacer(minLength: 6)
            Button(String(localized: "Stop")) { GameAudio.shared.play(.uiBack); session.stopComboLoop() }
                .buttonStyle(ArenaPlaqueButtonStyle(kind: .secondary, fontSize: 14))
                .frame(width: 80, height: 34)
                .accessibilityIdentifier("comboLoop.stop")
        }
        .foregroundStyle(ArenaGlass.text)
        .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 8)
        .frame(maxWidth: 420)
        .modifier(ArenaGlassPanel(cornerRadius: 18))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("comboLoop.running")
    }

    /// A loop that wins: it plays out behind a curtain, as fast as the rules allow, and the game ends.
    private func finishing(_ run: OnDeviceSession.ComboRun, rounds: Int) -> some View {
        ZStack {
            ArenaDim.color.opacity(0.72).ignoresSafeArea().contentShape(Rectangle()).onTapGesture {}.accessibilityHidden(true)
            VStack(spacing: 12) {
                Image(sign: "crown.fill").font(.system(size: 30, weight: .bold)).foregroundStyle(BrandTheme.brassGradient)
                Text(String(localized: "Finishing the loop")).font(ArenaMenuStyle.title(20))
                Text(String(localized: "Round \(min(run.done + 1, max(rounds, 1))) of \(max(rounds, 1))"))
                    .font(ArenaMenuStyle.title(14, .regular)).monospacedDigit().opacity(0.8)
                ProgressView(value: Double(min(run.done, max(rounds, 1))), total: Double(max(rounds, 1))).tint(TavernPalette.ember)
                    .frame(width: 220)
                Button(String(localized: "Stop")) { GameAudio.shared.play(.uiBack); session.stopComboLoop() }
                    .buttonStyle(TavernButtonStyle(kind: .secondary, compact: true))
                    .accessibilityIdentifier("comboLoop.stop")
            }
            .foregroundStyle(arena ? ArenaGlass.text : TavernPalette.parchment)
            .padding(24)
            .frame(maxWidth: 320)
            .modifier(TavernPanelChrome(tavern: true, cornerRadius: 16))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("comboLoop.finishing")
        }
    }

    private func title(_ run: OnDeviceSession.ComboRun) -> String {
        switch run.mode {
        case .times(let target): return String(localized: "Repeating · \(run.done) of \(target)")
        case .untilCant: return String(localized: "Repeating until you can't · \(run.done)")
        case .untilWin: return String(localized: "Repeating until they lose · \(run.done)")
        }
    }

    private func resultLine(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(sign: "checkmark.seal.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(BrandTheme.brassGradient)
            Text(text).font(ArenaMenuStyle.title(13, .semibold)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button { withAnimation { session.comboResult = nil } } label: {
                LookClose { Image(sign: "xmark").font(.system(size: 11, weight: .black)).frame(width: 32, height: 32).contentShape(Rectangle()) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Dismiss"))
        }
        .foregroundStyle(TavernPalette.parchment)
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 8)
        .frame(maxWidth: 460)
        .modifier(TavernPanelChrome(tavern: true, cornerRadius: 14))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("comboLoop.result")
    }

    private func start(_ mode: ComboRepeat) {
        GameAudio.shared.play(.menuPlay)
        session.startComboLoop(mode)
    }
}

private struct PreviewLineStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            configuration.icon.font(ArenaMenuStyle.label(8, .black)).foregroundStyle(TavernPalette.brass)
            configuration.title.font(ArenaMenuStyle.title(13, .regular)).lineLimit(1)
        }
    }
}

/// How often the loop has gone round, over the middle of a look's table: one number that runs up, where every round's own
/// scene would say the same again. It moves for a third of a second after each round and is a picture between them.
private struct ComboCounter: View {
    let rounds: Int
    let still: Bool
    @State private var changed: Date?

    var body: some View {
        let skin = LookSkin.current
        TimelineView(.animation(minimumInterval: 1 / 60, paused: changed == nil)) { timeline in
            Canvas { context, size in
                guard rounds > 0 else { return }
                BoardFXSceneArt.count(rounds, at: CGPoint(x: size.width / 2, y: size.height * 0.46), points: 74, font: { skin.title($0, .bold) }, face: [Color(red: 1, green: 0.98, blue: 0.93), skin.light ? skin.ground : skin.gold],
                                      tint: skin.light ? BoardFXPainter.gold : skin.gold, t: changed.map { max(0, timeline.date.timeIntervalSince($0)) } ?? 9, light: .init(bright: skin.light, bursts: LookSkin.look.manner.bursts), in: &context)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: rounds) {
            guard !still, rounds > 0 else { return }
            changed = .now
            try? await Task.sleep(for: .seconds(0.55))
            if !Task.isCancelled { changed = nil }
        }
    }
}
