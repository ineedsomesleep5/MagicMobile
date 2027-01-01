import SwiftUI
import UIKit

// How Ember moves (docs/MOTION.md, `LookManner.neon`): a comic at night. Three slanted stripes cross the page when it changes, plates fly
// along their own slant, letters come down white hot between a cyan and a magenta shadow, over a yellow flash. Every moment has an end, and
// after it nothing runs: a page at rest is a still picture. With Reduce Motion everything stands where it belongs.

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

/// Redraws its content while a moment lasts, then leaves the last frame. `content` gets the seconds since it began, on the effects' clock.
/// It stays one view throughout, so what lands inside it lands once.
struct EmberMoment<Content: View>: View {
    let length: Double
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var start: Date?
    @State private var over = false

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: over || reduceMotion)) { _ in
            content(over || reduceMotion ? length : start.map { min(length, BoardFXTime.now.timeIntervalSince($0)) } ?? 0)
        }
        .task {
            guard start == nil else { return }
            start = BoardFXTime.now
            try? await BoardFXTime.sleep(length)
            over = true
        }
    }
}

/// Inside a list that scrolls nothing flies in.
private struct EmberStillKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var emberStill: Bool { get { self[EmberStillKey.self] } set { self[EmberStillKey.self] = newValue } } }

/// One of Ember's own parts on its way to its place, by the layer's arrival: from so far off, `at` seconds after the page, both at the
/// page's pace.
private struct EmberFly: ViewModifier {
    let from: LookArrival
    @Environment(\.emberStill) private var still

    func body(content: Content) -> some View { if still { content } else { content.lookArrive(from) } }
}
extension View {
    func emberFly(x: CGFloat = 0, y: CGFloat = 0, at start: Double = 0, for length: Double = 0.3, springs: Bool = true, pace: Double = EmberTime.quick) -> some View {
        modifier(EmberFly(from: LookArrival(x: x, y: y, response: max(0.2, length * pace * 1.3), damping: springs ? 0.7 : 1, delay: start * pace)))
    }
}

/// One band of light over the slab, once.
struct EmberSlabLight: View {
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

// MARK: What flies off a word

/// Round the letters of `LookLetterStage`: slabs and shards with straight slanted edges, where Ink has brush and blots.
enum EmberSplash {
    private static let shards = [EmberStyle.cyan, EmberStyle.magenta, EmberStyle.yellow, 0xFFFFFF]

    /// A bar leaning as every plate does.
    private static func slab(_ rect: CGRect, _ slant: CGFloat) -> Path {
        Path { path in
            path.addLines([CGPoint(x: rect.minX + slant, y: rect.minY), CGPoint(x: rect.maxX + slant, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)])
            path.closeSubpath()
        }
    }

    /// The letter twice more, cyan to one side and magenta to the other, closing in on it as it cools.
    static func shadows(_ image: GraphicsContext.ResolvedImage, _ pose: LookLetterPose, tall: CGFloat, at centre: CGPoint, shake: CGSize, piece: Path, in full: CGRect, _ context: GraphicsContext) {
        guard pose.heat > 0.04 else { return }
        let off = min(13, tall * 0.2) * pose.heat
        for (color, side) in [(EmberStyle.cyan, -1), (EmberStyle.magenta, 1)] as [(UInt32, CGFloat)] {
            context.drawLayer { layer in
                layer.translateBy(x: centre.x + pose.x * tall + shake.width + side * off, y: centre.y + pose.y * tall + shake.height + side * off * 0.35)
                layer.scaleBy(x: pose.scale, y: pose.scale); layer.translateBy(x: -centre.x, y: -centre.y)
                layer.opacity = pose.opacity * 0.9
                layer.clip(to: piece)
                layer.clipToLayer { $0.draw(image, in: full) }
                layer.fill(Path(full), with: .color(Color(hex: color)))
            }
        }
    }

    /// The yellow slab that runs along under the letters as they land and is gone with the last, and the shards each throws.
    static func under(at time: Double, lands: (Int) -> Double, count: Int, word: CGRect, tall: CGFloat, middle: (Int) -> CGPoint, in context: GraphicsContext) {
        let first = lands(0), last = lands(count - 1), run = EmberTime.part(time, first - 0.05, max(0.08, last - first + 0.05)), gone = EmberTime.part(time, last + 0.03, 0.2)
        if run > 0, gone < 1 {
            let high = word.height * (0.9 - 0.75 * gone), slant = high * 0.34, left = word.minX - word.height * 0.35
            let bar = CGRect(x: left - slant / 2, y: word.midY - high / 2, width: (word.width + word.height * 0.7) * EmberTime.out(run), height: high)
            var flash = context
            flash.opacity = 1 - gone * gone
            flash.fill(slab(bar.offsetBy(dx: 7, dy: 8), slant), with: .color(Color(hex: EmberStyle.magenta)))
            flash.fill(slab(bar, slant), with: .color(Color(hex: EmberStyle.yellow)))
        }
        for index in 0..<count {
            let age = (time - lands(index)) / 0.36
            guard age > 0, age < 1 else { continue }
            let centre = middle(index), out = EmberTime.out(age)
            for shard in 0..<5 {
                // Up to the right and down to the left, as the plates lean, never straight into the next letter.
                let up = shard.isMultiple(of: 2) ? 1.0 : -1.0, angle = -1.15 + (EmberTime.chance(index * 9 + shard) - 0.5) * 0.9
                let far = up * tall * (0.5 + 0.9 * EmberTime.chance(index + shard * 13)) * out, long = tall * (0.16 + 0.3 * EmberTime.chance(index * 5 + shard)) * (1 - age), thick = 1.5 + 4 * (1 - age)
                var piece = context
                piece.translateBy(x: centre.x + cos(angle) * far, y: centre.y + sin(angle) * far); piece.rotate(by: .radians(angle))
                piece.fill(slab(CGRect(x: -long / 2, y: -thick / 2, width: long, height: thick), thick), with: .color(Color(hex: shards[(index + shard) % shards.count])))
            }
        }
    }

    /// As the last letter is down a cyan and a magenta line shoot out past the word, over and under it.
    static func over(at since: Double, word: CGRect, in context: GraphicsContext) {
        let age = since / 0.26
        guard age > 0, age < 1 else { return }
        let out = EmberTime.out(age), long = word.width * (0.55 - 0.4 * age), thick = 5 * (1 - age) + 1
        context.fill(slab(CGRect(x: word.midX + word.width * (0.55 * out - 0.1), y: word.minY - word.height * 0.16, width: long, height: thick), thick), with: .color(Color(hex: EmberStyle.cyan)))
        context.fill(slab(CGRect(x: word.midX - word.width * (0.55 * out - 0.1) - long, y: word.maxY + word.height * 0.12, width: long, height: thick), thick), with: .color(Color(hex: EmberStyle.magenta)))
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

// MARK: From page to page

/// Three slanted stripes, magenta, cyan and ink, run across; half way they cover everything, and there the new page stands. A game's
/// opening begins with the same three.
struct EmberSweep: View {
    let p: CGFloat
    let heading: CGFloat

    var body: some View {
        if p > 0, p < 1 {
            Canvas { context, size in
                let u = size.width / 780
                if heading < 0 { context.translateBy(x: size.width, y: 0); context.scaleBy(x: -1, y: 1) }
                for (color, late, tail) in [(EmberStyle.magenta, 0, 0), (EmberStyle.cyan, 0.05, 0), (EmberStyle.ink, 0.1, 250)] as [(UInt32, CGFloat, CGFloat)] {
                    let q = min(1, max(0, (p - late) / 0.9)), x = (-1500 + (3200 + tail) * q * q * (3 - 2 * q)) * u
                    var path = Path()
                    path.addLines([CGPoint(x: x - (400 + tail) * u, y: -10), CGPoint(x: x + 1060 * u, y: -10), CGPoint(x: x + 700 * u, y: size.height + 10), CGPoint(x: x - (760 + tail) * u, y: size.height + 10)]); path.closeSubpath()
                    context.fill(path, with: .color(Color(hex: color)))
                }
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: Whose turn it is

/// A dark plate shot across the table between a cyan and a magenta line, and the words landing on it: gold for yours, rose for theirs.
struct EmberTurnWord: View {
    let title: String
    let mine: Bool
    @State private var here = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        let words = EmberStyle.loud(title), size = min(56, 300 / max(EmberLetters.width(words), 0.01)), come = here || reduceMotion
        LookBigWord(text: title, delay: 0.05, pace: 1.7) { EmberLine(text: words, size: size, fill: mine ? .gold : .rose, align: .center) }
            .frame(width: 360, height: 90)
            .background {
                ZStack {
                    EmberPlateShape(slant: 20).fill(Color(hex: EmberStyle.night, opacity: 0.94)).frame(width: 430, height: 60).offset(x: come ? 0 : -480)
                    bar(mine ? EmberStyle.cyan : EmberStyle.magenta).offset(x: come ? 8 : 520, y: -33)
                    bar(mine ? EmberStyle.magenta : EmberStyle.cyan).offset(x: come ? -8 : -520, y: 33)
                }
            }
            .rotationEffect(.degrees(-3))
            .onAppear { withAnimation(.timingCurve(0.2, 0.9, 0.3, 1, duration: 0.18)) { here = true } }
    }

    private func bar(_ color: UInt32) -> some View { EmberPlateShape(slant: 3).fill(Color(hex: color)).frame(width: 440, height: 4) }
}

// MARK: A new rank, an award, a reward

/// Rays in the prize's own colour and two slabs, cyan and magenta, that cross behind it as it lands, with sparks; then all of it stands. A
/// rank lost is the same page, cold, without rays or sparks.
struct EmberMomentGround: View {
    let model: LookMomentModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    private var rise: Bool { model.kind == .rise }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, middle = CGPoint(x: size.width / 2, y: size.height * model.middle), here = model.landed || reduceMotion
            let side = hypot(size.width, size.height) * 1.4, wide = min(size.width, size.height)
            ZStack(alignment: .topLeading) {
                Color(hex: EmberStyle.ink)
                RadialGradient(stops: [.init(color: rise ? model.tint.opacity(0.85) : Color(hex: 0x3D4788), location: 0), .init(color: Color(hex: rise ? 0x8E1160 : 0x241C52, opacity: 0.8), location: 0.45), .init(color: Color(hex: EmberStyle.ink, opacity: 0), location: 1)],
                               center: .center, startRadius: 0, endRadius: wide * 0.95)
                    .frame(width: wide * 1.9, height: wide * 1.9).position(middle).opacity(here ? 1 : 0.35)
                if rise {
                    EmberRays(middle: CGPoint(x: side / 2, y: side / 2), color: model.tint, strength: 0.4, fill: 0.46, other: Color(hex: EmberStyle.magenta))
                        .frame(width: side, height: side)
                        .mask { RadialGradient(colors: [.black, .black.opacity(0)], center: .center, startRadius: wide * 0.2, endRadius: wide * 0.95) }
                        .rotationEffect(.degrees(here ? 16 : 0)).position(middle).opacity(here ? 1 : 0)
                        .animation(reduceMotion ? nil : .easeOut(duration: 2.4), value: model.landed)
                }
                slab(EmberStyle.cyan, wide, lift: -0.1).offset(x: here ? 0 : -size.width * 1.4).position(middle)
                slab(EmberStyle.magenta, wide, lift: 0.1).offset(x: here ? 0 : size.width * 1.4).position(middle)
                if rise, model.landed, !reduceMotion {
                    EmberMoment(length: 1.3) { t in
                        if t < 1.3 {
                            Canvas { context, _ in
                                context.emberSparks(t, at: middle, count: 80, seed: 41, colors: [0xFFFFFF, EmberStyle.gold, EmberStyle.cyan, EmberStyle.yellow], speed: 620, life: 1.2, fall: 220)
                                let flash = 0.6 * (1 - EmberTime.part(t, 0, 0.2))
                                if flash > 0 { context.opacity = flash; context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: EmberStyle.yellow))) }
                            }
                        }
                    }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
            .animation(reduceMotion ? nil : .timingCurve(0.2, 0.9, 0.3, 1, duration: 0.24), value: model.landed)
        }
    }

    private func slab(_ color: UInt32, _ wide: CGFloat, lift: CGFloat) -> some View {
        EmberPlateShape(slant: wide * 0.12).fill(Color(hex: color, opacity: rise ? 1 : 0.28)).frame(width: wide * 0.86, height: wide * 0.2)
            .rotationEffect(.degrees(-9)).offset(x: wide * lift * 0.7, y: wide * lift)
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
        return LookBigWord(text: words, delay: Self.edge + 0.3) { EmberLine(text: words, size: size, fill: .gold, align: .center) }
            .rotationEffect(.degrees(-5)).position(x: card.width / 2, y: card.height * 0.86).opacity(1 - EmberTime.part(t, Self.length - 0.25, 0.25))
    }
}
