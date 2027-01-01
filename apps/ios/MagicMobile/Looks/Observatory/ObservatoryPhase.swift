import SwiftUI

/// Where the turn is: a glass planet on a brass orbit, gold on your turn and ice on theirs, with the phase's name under it. The
/// orbit runs on to the main button.
///
/// It is drawn past its own frame on both sides: the frame is where the words stand. Put it under the buttons and don't clip it.
struct ObservatoryPhase: View {
    let model: LookPhaseModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    /// The drawing's own size: a screen 390 wide, with the words' frame at 10...116.
    private static let frame: CGFloat = 106, start: CGFloat = 10
    private var scale: CGFloat { model.width / Self.frame }

    var body: some View {
        Color.clear
            .frame(width: model.width, height: 44 * scale)
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    // A new turn is another planet: it fades in at the start instead of running back.
                    ObservatoryOrbit(x: ObservatoryOrbit.station(model.progress), yours: model.yours)
                        .animation(reduceMotion ? nil : ObservatoryStyle.travel, value: model.progress)
                        .id("\(model.turn)\(model.yours)")
                        .transition(.opacity)
                    Text(model.title)
                        .font(ObservatoryStyle.font(.title, size: 18))
                        .foregroundStyle(ObservatoryStyle.title)
                        .lineLimit(1).minimumScaleFactor(0.68)
                        .shadow(color: Color(hex: 0x020516, opacity: 0.9), radius: 1.5, y: 1)
                        .frame(width: Self.frame, height: 22, alignment: .leading)
                        // Close under the wire: a raised blocker reaches into the foot of this row, a raised attacker into its head.
                        .offset(x: Self.start, y: 14.5)
                }
                .animation(.easeOut(duration: 0.2), value: model.yours)
                .frame(width: ObservatoryOrbit.length, height: 44, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
                .offset(x: -Self.start * scale)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The wire, its six stations and the traveller at `x`. It is redrawn only while the traveller runs.
private struct ObservatoryOrbit: View, Animatable {
    var x: CGFloat
    let yours: Bool

    nonisolated var animatableData: CGFloat {
        get { x }
        set { x = newValue }
    }

    /// The wire ends under the main button.
    static let length: CGFloat = 236
    private static let stations = (0..<6).map { 13 + 19 * CGFloat($0) }
    private static func y(_ x: CGFloat) -> CGFloat { 9 + pow(max(0, x - 46), 2) / 2300 }

    /// Where the traveller stands: the turn's start, main, combat, blockers, main 2, end; damage lies on the way between two.
    static func station(_ progress: Double) -> CGFloat {
        let stops: [(Double, CGFloat)] = [(0.18, 0), (0.36, 1), (0.52, 2), (0.6, 3), (0.86, 4), (1, 5)]
        guard let next = stops.firstIndex(where: { progress <= $0.0 }) else { return stations[5] }
        guard next > 0 else { return stations[0] }
        let (from, to) = (stops[next - 1], stops[next])
        return 13 + 19 * (from.1 + (to.1 - from.1) * CGFloat((progress - from.0) / (to.0 - from.0)))
    }

    var body: some View {
        let lit = Color(hex: yours ? 0xFFD98A : 0xA9CCFF), brass = Color(hex: yours ? 0xC49A58 : 0x8FA9DD), casing = Color(hex: yours ? 0x3A2A12 : 0x111B40)
        let end = x
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                var wire = Path()
                wire.move(to: CGPoint(x: -4, y: Self.y(0)))
                for step in stride(from: CGFloat(0), through: Self.length, by: 4) { wire.addLine(to: CGPoint(x: step, y: Self.y(step))) }
                context.stroke(wire, with: .color(casing), lineWidth: 3)
                context.stroke(wire, with: .color(brass), lineWidth: 1.7)
                // What is behind the traveller is lit, and swells toward it.
                let steps = 12, points = (0...steps).map { end * CGFloat($0) / CGFloat(steps) }
                var tail = Path()
                tail.move(to: CGPoint(x: 0, y: Self.y(0) - 0.5))
                for point in points { tail.addLine(to: CGPoint(x: point, y: Self.y(point) - 0.5 - 1.5 * point / max(end, 1))) }
                for point in points.reversed() { tail.addLine(to: CGPoint(x: point, y: Self.y(point) + 0.5 + 1.5 * point / max(end, 1))) }
                tail.closeSubpath()
                context.fill(tail, with: .color(lit))
                for station in Self.stations {
                    let dot = Path(ellipseIn: CGRect(x: station - 2.8, y: Self.y(station) - 2.8, width: 5.6, height: 5.6))
                    context.fill(dot, with: .color(station < end ? lit : Color(hex: 0x101B48)))
                    context.stroke(dot, with: .color(station < end ? casing : brass), lineWidth: 1.2)
                }
            }
            .frame(width: Self.length, height: 44)
            Circle().fill(RadialGradient(stops: [.init(color: lit.opacity(0.75), location: 0), .init(color: lit.opacity(0.22), location: 0.6), .init(color: lit.opacity(0), location: 1)],
                                         center: .center, startRadius: 0, endRadius: 15))
                .frame(width: 30, height: 30)
                .overlay { Image(yours ? "observatory-planet-gold" : "observatory-planet-ice").resizable().frame(width: 17, height: 17) }
                .offset(x: end - 15, y: Self.y(end) - 15)
        }
    }
}
