import SwiftUI
import UIKit

// How Ember moves. Every moment has an end, and after it nothing runs: a page at rest is a still picture. With Reduce Motion a page
// only fades in.

enum EmberTime {
    static func part(_ t: Double, _ start: Double, _ length: Double) -> Double { min(1, max(0, (t - start) / length)) }
    static func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
    static func out(_ k: Double) -> Double { 1 - pow(1 - k, 3) }
    /// A little too far and back.
    static func back(_ k: Double) -> Double { 1 + 2.9 * pow(k - 1, 3) + 1.9 * pow(k - 1, 2) }
    /// The same number for the same index, 0 to 1.
    static func chance(_ index: Int) -> Double { let s = sin(Double(index) * 127.1 + 311.7) * 43758.5453; return s - floor(s) }
    /// How far a blow moves the page at `t`: each has its moment and its strength in points.
    static func shake(_ t: Double, _ blows: [(at: Double, force: Double)]) -> CGSize {
        blows.reduce(into: .zero) { sum, blow in
            let k = t - blow.at
            guard k >= 0, k < 0.3 else { return }
            let force = blow.force * pow(1 - k / 0.3, 2)
            sum.width += sin(k * 95) * force; sum.height += cos(k * 81) * force
        }
    }

    /// A page one comes back to is quick: a third of the time, all of it under 0.35 s.
    static let quick = 0.36
    /// Home plays its whole opening once after the app starts and once after each game.
    @MainActor static var opens = true
}

/// Redraws its content while a moment lasts, then leaves the last frame. `content` gets the seconds since it began.
struct EmberMoment<Content: View>: View {
    let length: Double
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var start: Date?
    @State private var over = false

    var body: some View {
        if reduceMotion || over { content(length) } else {
            TimelineView(.animation) { context in content(start.map { min(length, context.date.timeIntervalSince($0)) } ?? 0) }
                .task {
                    start = Date()
                    try? await Task.sleep(for: .seconds(length))
                    if !Task.isCancelled { over = true }
                }
        }
    }
}

/// Inside a list that scrolls nothing flies in.
private struct EmberStillKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var emberStill: Bool { get { self[EmberStillKey.self] } set { self[EmberStillKey.self] = newValue } } }

/// Comes in from `from` after `start` seconds.
struct EmberFly: ViewModifier {
    let from: CGSize
    var start = 0.0
    var length = 0.3
    var springs = true
    var pace = EmberTime.quick
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.emberStill) private var still
    @State private var here = false

    func body(content: Content) -> some View {
        content.offset(here || reduceMotion || still ? .zero : from).opacity(here || still ? 1 : 0)
            .onAppear {
                let long = length * pace, curve: Animation = springs ? .timingCurve(0.34, 1.6, 0.64, 1, duration: long) : .timingCurve(0.215, 0.61, 0.355, 1, duration: long)
                withAnimation(reduceMotion ? .easeOut(duration: 0.2) : curve.delay(start * pace)) { here = true }
            }
            .onDisappear { here = false }
    }
}
extension View {
    func emberFly(x: CGFloat = 0, y: CGFloat = 0, at start: Double = 0, for length: Double = 0.3, springs: Bool = true, pace: Double = EmberTime.quick) -> some View {
        modifier(EmberFly(from: CGSize(width: x, height: y), start: start, length: length, springs: springs, pace: pace))
    }
}

/// One band of light over the slab, once.
struct EmberSweep: View {
    let size: CGSize
    let after: Double
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var gone = false

    var body: some View {
        EmberPlateShape(slant: size.height * 0.9).fill(.white.opacity(0.6)).frame(width: size.height * 1.5, height: size.height)
            .offset(x: gone ? size.width * 0.5 + size.height * 1.6 : -size.width * 0.5 - size.height * 1.6)
            .opacity(reduceMotion ? 0 : 1)
            .onAppear { withAnimation(.linear(duration: 0.5).delay(after)) { gone = true } }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// When the letters of a headline land: the first at `start`, one each `step`; each comes down white-hot and cools.
struct EmberFall: Equatable {
    var start = 0.0
    var step = 0.03
    var pace = 1.0
    static let land = 0.16, cool = 0.34
    func length(_ letters: Int) -> Double { (start + step * Double(max(0, letters - 1))) * pace + Self.land + Self.cool }
}

/// A line of metal letters on its way, in `EmberLine`'s place and box.
struct EmberFallingLine: View {
    let text: String
    let size: CGFloat
    let fill: EmberInk.Fill
    let fall: EmberFall
    /// How many letters fell before this line's first.
    var before = 0
    let time: Double

    var body: some View {
        let cap = EmberStyle.uiFont(.title, size).capHeight, pad = ceil(size * 1.1)
        Canvas { context, _ in
            context.translateBy(x: pad, y: pad + cap)
            draw(&context, cap)
        }
        .frame(width: EmberLetters.width(text) * size + 2 * pad, height: cap + 2 * pad).padding(-pad)
        .frame(width: EmberLetters.width(text) * size, height: cap.rounded(.up)).allowsHitTesting(false)
    }

    private func draw(_ context: inout GraphicsContext, _ cap: CGFloat) {
        let (top, foot, back): (UInt32, UInt32, UInt32) = if case .metal(let top, let foot, let back) = fill { (top, foot, back) } else { (0xFFFFFF, 0xFFFFFF, EmberStyle.ink) }
        let letters = EmberLetters.letters(text, size: size).enumerated().compactMap { index, letter -> (path: Path, heat: Double, show: Double)? in
            let begin = (fall.start + Double(before + index) * fall.step) * fall.pace, k = EmberTime.part(time, begin, EmberFall.land)
            guard k > 0 else { return nil }
            let settle = k >= 1 ? 1 + 0.07 * sin(EmberTime.part(time, begin + EmberFall.land, 0.16) * .pi) : 1
            let scale = EmberTime.mix(2.3, 1, EmberTime.out(k)) * settle, middle = CGPoint(x: letter.x + letter.width / 2, y: -size * 0.34)
            let place = CGAffineTransform(translationX: middle.x, y: middle.y).scaledBy(x: scale, y: scale).translatedBy(x: -middle.x, y: -middle.y)
            return (Path(letter.path).applying(place), 1 - EmberTime.part(time, begin + EmberFall.land * 0.7, EmberFall.cool), min(1, k * 2.5))
        }
        let edge = StrokeStyle(lineWidth: size * 0.2, lineJoin: .round)
        for letter in letters {
            context.opacity = letter.show
            context.stroke(letter.path.offsetBy(dx: size * 0.05, dy: size * 0.07), with: .color(Color(hex: back)), style: edge)
        }
        for letter in letters { context.opacity = letter.show; context.stroke(letter.path, with: .color(Color(hex: EmberStyle.ink)), style: edge) }
        let metal = GraphicsContext.Shading.linearGradient(Gradient(stops: [.init(color: Color(hex: top), location: 0), .init(color: Color(hex: top), location: 0.55), .init(color: Color(hex: foot), location: 1)]),
                                                           startPoint: CGPoint(x: 0, y: -cap), endPoint: .zero)
        for letter in letters { context.opacity = letter.show; context.fill(letter.path, with: metal) }
        var hot = context
        hot.blendMode = .plusLighter
        hot.addFilter(.shadow(color: Color(hex: EmberStyle.gold), radius: size * 0.2, blendMode: .plusLighter))
        for letter in letters where letter.heat > 0 { hot.opacity = letter.show * letter.heat; hot.fill(letter.path, with: .color(Color(hex: 0xFFF3C0))) }
    }
}

// MARK: Light

extension GraphicsContext {
    /// Sparks thrown from `at`, `t` seconds ago.
    func emberSparks(_ t: Double, at: CGPoint, count: Int, seed: Int, colors: [UInt32], speed: Double = 450, life: Double = 1.1, fall: Double = 250) {
        guard t > 0, t < life else { return }
        var light = self
        light.blendMode = .plusLighter
        for i in 0..<count {
            let long = life * (0.45 + 0.55 * EmberTime.chance(i * 7 + seed))
            guard t < long else { continue }
            let angle = EmberTime.chance(i + seed) * 2 * .pi, far = speed * (0.25 + EmberTime.chance(i * 3 + seed)) * (1 - exp(-3 * t)) / 1.6
            let x = at.x + cos(angle) * far, y = at.y + sin(angle) * far + fall * t * t / 2, z = (1.5 + 3.5 * EmberTime.chance(i * 5 + seed)) * (1 - t / long)
            var path = Path()
            path.addLines([CGPoint(x: x, y: y - z * 1.6), CGPoint(x: x + z * 0.8, y: y), CGPoint(x: x, y: y + z * 1.6), CGPoint(x: x - z * 0.8, y: y)]); path.closeSubpath()
            light.opacity = 1 - t / long
            light.fill(path, with: .color(Color(hex: colors[i % colors.count])))
        }
    }

    func emberGlow(_ at: CGPoint, _ radius: CGFloat, _ color: UInt32, _ strength: Double) {
        guard strength > 0 else { return }
        var light = self
        light.blendMode = .plusLighter; light.opacity = strength
        light.fill(Path(CGRect(x: at.x - radius, y: at.y - radius, width: 2 * radius, height: 2 * radius)),
                   with: .radialGradient(Gradient(colors: [Color(hex: color), Color(hex: color, opacity: 0)]), center: at, startRadius: 0, endRadius: radius))
    }

    func emberRing(_ at: CGPoint, _ radius: CGFloat, _ line: CGFloat, _ strength: Double, _ color: UInt32) {
        guard strength > 0, radius > 0 else { return }
        var light = self
        light.blendMode = .plusLighter
        let path = Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: 2 * radius, height: 2 * radius))
        for (wide, share) in [(3.2, 0.22), (1.5, 0.5), (0.5, 1)] {
            light.opacity = strength * share
            light.stroke(path, with: .color(wide < 1 ? .white : Color(hex: color)), lineWidth: line * wide)
        }
    }
}

/// The way into a game: three slanted stripes, magenta, cyan and ink, cross the page in half a second.
struct EmberWipe: View {
    let time: Double

    var body: some View {
        let k = EmberTime.part(time, 0, 0.5)
        if k > 0, k < 1 {
            Canvas { context, size in
                let u = size.width / 780
                for (color, late) in [(EmberStyle.magenta, 0), (EmberStyle.cyan, 0.05), (EmberStyle.ink, 0.1)] as [(UInt32, Double)] {
                    let q = min(1, max(0, (k - late) / 0.9)), x = EmberTime.mix(-1500, 1700, q * q * (3 - 2 * q)) * u
                    var path = Path()
                    path.addLines([CGPoint(x: x - 400 * u, y: -10), CGPoint(x: x + 1060 * u, y: -10), CGPoint(x: x + 700 * u, y: size.height + 10), CGPoint(x: x - 760 * u, y: size.height + 10)]); path.closeSubpath()
                    context.fill(path, with: .color(Color(hex: color)))
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// A draft's gold card as it turns: seen edge-on it flares like a star, two rings run out from it, sparks fly, and its name lands on
/// its foot letter by letter and goes again. `progress` runs 0 to 1 over `length`.
struct EmberCardFlare: View, Animatable {
    static let length = 1.9
    /// When the turning card stands on its edge.
    static let edge = 0.14
    var progress: Double
    let name: String
    var animatableData: Double { get { progress } set { progress = newValue } }

    var body: some View {
        if progress > 0, progress < 1 {
            let t = progress * Self.length
            GeometryReader { proxy in
                let card = proxy.size, pad = card.width * 1.1, middle = CGPoint(x: pad + card.width / 2, y: pad + card.height / 2)
                Canvas { context, _ in
                    let flare = sin(EmberTime.part(t, Self.edge - 0.12, 0.3) * .pi)
                    context.emberGlow(middle, card.width * 1.3, EmberStyle.gold, 0.5 * (1 - EmberTime.part(t, 0.5, 0.9)) * EmberTime.part(t, 0, 0.1) + 0.5 * flare)
                    if flare > 0 {
                        var star = context
                        star.blendMode = .plusLighter; star.opacity = flare
                        star.addFilter(.shadow(color: Color(hex: EmberStyle.gold), radius: 14))
                        let thin = card.width * 0.02 * (1 + flare)
                        star.fill(Path(ellipseIn: CGRect(x: middle.x - thin, y: middle.y - card.height, width: 2 * thin, height: 2 * card.height)), with: .color(.white))
                        star.fill(Path(ellipseIn: CGRect(x: middle.x - card.width * 1.5, y: middle.y - 2, width: card.width * 3, height: 4)), with: .color(.white))
                    }
                    for (start, long) in [(Self.edge + 0.1, 0.6), (Self.edge + 0.24, 0.75)] {
                        let k = EmberTime.part(t, start, long)
                        if k > 0 { context.emberRing(middle, card.width * EmberTime.mix(0.28, 1.5, EmberTime.out(k)), 7 * (1 - k) + 1.5, 1 - k, EmberStyle.gold) }
                    }
                    context.emberSparks(t - Self.edge - 0.1, at: middle, count: 60, seed: 77, colors: [EmberStyle.gold, 0xFFFFFF, EmberStyle.cyan, 0xFF9BE0], speed: card.width * 3.4, life: 1.4, fall: 210)
                }
                .frame(width: card.width + 2 * pad, height: card.height + 2 * pad).offset(x: -pad, y: -pad)
                word(card, t)
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func word(_ card: CGSize, _ t: Double) -> some View {
        let words = EmberStyle.loud(ShowcaseText.short(name)), size = min(card.width * 0.3, card.width * 1.1 / max(EmberLetters.width(words), 0.01))
        return EmberFallingLine(text: words, size: size, fill: .gold, fall: EmberFall(start: Self.edge + 0.3, step: 0.05 * min(1, 9 / Double(max(words.count, 1)))), time: t)
            .rotationEffect(.degrees(-5)).position(x: card.width / 2, y: card.height * 0.86).opacity(1 - EmberTime.part(t, Self.length - 0.25, 0.25))
    }
}
