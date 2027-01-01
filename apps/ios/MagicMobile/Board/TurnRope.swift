import SwiftUI
import UIKit

/// What the online turn timer shows, fed by `OnDeviceMultiplayer` (the host's `TurnClock` decides
/// what a timeout does). The board reads it from the environment, so only the ring redraws.
@MainActor
final class TurnClockFeed: ObservableObject {
    @Published private(set) var board = TurnClockBoard()
    @Published private(set) var localSeat: String?
    @Published private(set) var seatNames: [String: String] = [:]

    /// "More time" (TurnClock.moreTime): uses taken this game and the decision the last one was for. The host's clock
    /// decides; these only hide the pill once asking can't help.
    @Published private(set) var moreTimeUsed = 0
    @Published private(set) var moreTimeDecision: String?
    /// Asks the table for more time on this seat's decision; nil where there is no table (solo games, previews).
    var askMoreTime: (() -> Void)?

    func canAskMoreTime(decision: String?) -> Bool {
        askMoreTime != nil && decision != nil && moreTimeUsed < TurnClockRules.online.moreTimeUses && moreTimeDecision != decision
    }

    func takeMoreTime(decision: String?) {
        guard canAskMoreTime(decision: decision) else { return }
        moreTimeUsed += 1
        moreTimeDecision = decision
        askMoreTime?()
    }

    func resetMoreTime() {
        if moreTimeUsed != 0 { moreTimeUsed = 0 }
        if moreTimeDecision != nil { moreTimeDecision = nil }
    }

    func update(board: TurnClockBoard, localSeat: String?, seatNames: [String: String]) {
        if self.board != board { self.board = board }
        if self.localSeat != localSeat { self.localSeat = localSeat }
        if self.seatNames != seatNames { self.seatNames = seatNames }
    }

    /// The seat a board player sits in: seat names are unique and are the engine's player names.
    func seat(named name: String?) -> String? {
        guard let name else { return nil }
        return seatNames.first { $0.value == name }?.key
    }
}

private struct TurnClockFeedKey: EnvironmentKey {
    static let defaultValue: TurnClockFeed? = nil
}

extension EnvironmentValues {
    /// The online table's turn clocks; nil in solo games, which have no clock.
    var turnClockFeed: TurnClockFeed? {
        get { self[TurnClockFeedKey.self] }
        set { self[TurnClockFeedKey.self] = newValue }
    }
}

/// The online turn timer (it replaced the burning rope, 2026-10-13): for the last
/// `TurnClockRules.rope` seconds of a seat's decision an ember runs clockwise round a brass ring,
/// eating the glowing arc behind it; the arc turns ember red for the last 5 seconds. Your own clock
/// rings the pass button and an opponent's rings their medallion, so whose time it is needs no
/// words. Timeouts show as studs at three o'clock. Android: `TurnRope.kt`.
struct TurnClockRing: View {
    @ObservedObject var feed: TurnClockFeed
    /// Whose clock this ring shows, by table name; nil is this phone's own seat. Resolved here,
    /// where the feed is observed, so a ring drawn before the seat names arrive still lights.
    var playerName: String? = nil
    let diameter: CGFloat
    @State private var burning = false

    var body: some View {
        let seat = playerName.map { feed.seat(named: $0) } ?? feed.localSeat
        // Only this seat's clock; the board's own pick prefers yours and then the soonest.
        let board = TurnClockBoard(paused: feed.board.paused, clocks: feed.board.clocks.filter { $0.seat == seat })
        let isLocal = seat != nil && seat == feed.localSeat
        ZStack {
            if burning, let seat {
                // Redrawn at 30 Hz only while the ring burns, on the breathing glows' grid; nothing ticks before that.
                TimelineView(AmbientTimelineSchedule(interval: 1.0 / 30)) { context in
                    if let rope = board.rope(localSeat: seat, now: ProcessInfo.processInfo.systemUptime) {
                        TurnClockRingFace(rope: rope, isLocal: isLocal, name: feed.seatNames[seat], diameter: diameter,
                                          time: context.date.timeIntervalSinceReferenceDate)
                            .transition(.opacity)
                    }
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
        .task(id: RingWatch(board: board, seat: seat)) { await watch(board, seat: seat, isLocal: isLocal) }
    }

    private struct RingWatch: Equatable { let board: TurnClockBoard; let seat: String? }

    /// Sleeps until the ring should light, then until it burns out.
    private func watch(_ board: TurnClockBoard, seat: String?, isLocal: Bool) async {
        while !Task.isCancelled {
            let now = ProcessInfo.processInfo.systemUptime
            guard let seat, let wait = board.secondsUntilRope(localSeat: seat, now: now) else { burning = false; return }
            if wait > 0 {
                burning = false
                try? await Task.sleep(for: .seconds(wait))
            } else {
                if !burning, isLocal { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
                burning = true
                try? await Task.sleep(for: .seconds((board.rope(localSeat: seat, now: now)?.remaining ?? 0) + 0.25))
            }
        }
    }
}

/// The ring itself: a dark groove, the arc of time left from the ember back to twelve o'clock,
/// the ember, and one stud per timeout in a row.
private struct TurnClockRingFace: View {
    let rope: TurnClockBoard.Rope
    let isLocal: Bool
    let name: String?
    let diameter: CGFloat
    let time: TimeInterval
    @Environment(\.magicReduceMotion) private var reduceMotion
    private static let frost = Color(red: 0.45, green: 0.72, blue: 1)

    private var label: String {
        var text = isLocal ? String(localized: "Your time") : String(localized: "\(name ?? String(localized: "Opponent"))’s time")
        if rope.strikes > 0 { text += ", " + String(localized: "timeout \(rope.strikes) of \(TurnClockRules.online.strikesToForfeit)") }
        return text
    }

    var body: some View {
        let urgent = rope.remaining <= 5
        let lineWidth = max(4, diameter * 0.055)
        let radius = diameter / 2 - lineWidth / 2
        let flicker = reduceMotion ? 1 : 1 + 0.18 * sin(time * 23) * cos(time * 7)
        let pulse = urgent && !reduceMotion ? 0.5 + 0.5 * sin(time * 9) : 0
        // The ember leads clockwise from twelve o'clock; the arc behind it is the time left.
        let angle = Angle.degrees(-90 + (1 - rope.fraction) * 360)
        // Hottest next to the ember, cooling toward twelve o'clock. An opponent's burns cold blue
        // until the last 5 seconds, so it stands off their brass frame (and off your own ring).
        let arcColors = urgent ? [Color(red: 1, green: 0.78, blue: 0.55), TavernPalette.ember, TavernPalette.enamel]
            : isLocal ? [TavernPalette.parchment, TavernPalette.brass, TavernPalette.brassDark]
            : [Color(red: 0.88, green: 0.95, blue: 1), Self.frost, Color(red: 0.12, green: 0.26, blue: 0.52)]
        let spark = urgent || isLocal ? TavernPalette.ember : Self.frost
        ZStack {
            Circle()
                .stroke(Color.black.opacity(0.55), lineWidth: lineWidth + 2)
                .padding(lineWidth / 2)
            Circle()
                .trim(from: 1 - rope.fraction, to: 1)
                // Drawn before the quarter turn, so the gradient's angles are the trim's own.
                .stroke(AngularGradient(colors: arcColors, center: .center,
                                        startAngle: .degrees((1 - rope.fraction) * 360), endAngle: .degrees(360)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(lineWidth / 2)
                .shadow(color: (urgent ? TavernPalette.ember : isLocal ? TavernPalette.brass : Self.frost).opacity(0.55 + 0.35 * pulse), radius: 4 + 4 * pulse)
            // Timeouts in a row: studs on the groove at three o'clock (twelve sits under the camera
            // on the opponent's medallion), lit for each one.
            if rope.strikes > 0 {
                ForEach(0..<TurnClockRules.online.strikesToForfeit, id: \.self) { index in
                    let stud = Angle.degrees(Double(index - 1) * 11)
                    Circle()
                        .fill(index < rope.strikes ? TavernPalette.ember : TavernPalette.brassDark)
                        .overlay(Circle().strokeBorder(TavernPalette.brass, lineWidth: 1))
                        .frame(width: lineWidth * 1.5, height: lineWidth * 1.5)
                        .shadow(color: index < rope.strikes ? TavernPalette.ember : .clear, radius: 3)
                        .offset(x: radius * cos(stud.radians), y: radius * sin(stud.radians))
                }
            }
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.95), spark, spark.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: lineWidth * 1.4))
                .frame(width: lineWidth * 2.8, height: lineWidth * 2.8)
                .scaleEffect(flicker)
                .shadow(color: spark.opacity(0.9), radius: 8)
                .offset(x: radius * cos(angle.radians), y: radius * sin(angle.radians))
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(String(localized: "\(Int(rope.remaining.rounded(.up))) seconds left"))
    }
}

/// "More time" under your own medallion while your rope burns: 30 more seconds, once a decision and three times a game
/// (TurnClock.moreTime; the web's `.amoretime`). Hidden once asking can't help.
struct MoreTimePill: View {
    @ObservedObject var feed: TurnClockFeed
    /// The decision on screen (the prompt envelope's id).
    let decision: String?
    @State private var burning = false

    var body: some View {
        let seat = feed.localSeat
        let board = TurnClockBoard(paused: feed.board.paused, clocks: feed.board.clocks.filter { $0.seat == seat })
        ZStack {
            if burning, feed.canAskMoreTime(decision: decision) {
                Button {
                    GameAudio.shared.play(.uiConfirm)
                    feed.takeMoreTime(decision: decision)
                } label: { MoreTimePillFace() }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("board.moreTime")
                    .transition(.opacity)
            }
        }
        .fixedSize()
        .animation(.easeOut(duration: 0.2), value: burning)
        .task(id: Watch(board: board, seat: seat)) { await watch(board, seat: seat) }
    }

    private struct Watch: Equatable { let board: TurnClockBoard; let seat: String? }

    /// Sleeps until your rope lights, then until it burns out (the ring's own watch).
    private func watch(_ board: TurnClockBoard, seat: String?) async {
        while !Task.isCancelled {
            let now = ProcessInfo.processInfo.systemUptime
            guard let seat, let wait = board.secondsUntilRope(localSeat: seat, now: now) else { burning = false; return }
            if wait > 0 {
                burning = false
                try? await Task.sleep(for: .seconds(wait))
            } else {
                burning = true
                try? await Task.sleep(for: .seconds((board.rope(localSeat: seat, now: now)?.remaining ?? 0) + 0.25))
            }
        }
    }
}

/// The gold pill: dark text on a gold gradient in a pale rim, with a warm glow (no animation, so the board stays still).
private struct MoreTimePillFace: View {
    var body: some View {
        if LookSkin.look == .today { gold } else {
            Text("More time").font(ArenaMenuStyle.label(14, .bold)).foregroundStyle(LookChip.words(on: true))
                .padding(.horizontal, 14).padding(.vertical, 7).background { LookChip(on: true) }
        }
    }

    private var gold: some View {
        Text("More time")
            .font(ArenaMenuStyle.label(12, .bold))
            .foregroundStyle(Color(red: 0.14, green: 0.09, blue: 0.04))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.56), Color(red: 0.88, green: 0.64, blue: 0.28)],
                                                      startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 1))
            .shadow(color: Color(red: 1, green: 0.7, blue: 0.42).opacity(0.6), radius: 7)
            .shadow(color: .black.opacity(0.55), radius: 5, y: 2)
            .contentShape(Capsule())
    }
}
