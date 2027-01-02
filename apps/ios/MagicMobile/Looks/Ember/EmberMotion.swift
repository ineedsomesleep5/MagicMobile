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
        // A warm phone draws it at half the rate.
        TimelineView(.animation(minimumInterval: DeviceHeat.shared.isLight ? 1 / 30 : nil, paused: over || reduceMotion)) { _ in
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

/// Slanted stripes run across: magenta, cyan, then a broad violet one with a print's dots and a bright hem. Half way they cover everything, and
/// there the new page stands. However long that page takes to be built, what one sees meanwhile is the stripe. A game's opening begins with
/// the same ones.
struct EmberSweep: View {
    let p: CGFloat
    let heading: CGFloat
    /// How much longer the last stripe is, so that the page before is gone under it.
    var tail: CGFloat = 250

    var body: some View {
        if p > 0, p < 1 {
            Canvas { context, size in
                let u = size.width / 780
                if heading < 0 { context.translateBy(x: size.width, y: 0); context.scaleBy(x: -1, y: 1) }
                /// From `from` to `to` along the page's head; every edge leans alike.
                func band(_ x: CGFloat, _ from: CGFloat, _ to: CGFloat) -> Path {
                    var path = Path()
                    path.addLines([CGPoint(x: x + from * u, y: -10), CGPoint(x: x + to * u, y: -10), CGPoint(x: x + (to - 360) * u, y: size.height + 10), CGPoint(x: x + (from - 360) * u, y: size.height + 10)]); path.closeSubpath()
                    return path
                }
                func way(_ late: CGFloat, _ tail: CGFloat) -> CGFloat { let q = min(1, max(0, (p - late) / 0.9)); return (-1500 + (3200 + tail) * q * q * (3 - 2 * q)) * u }
                context.fill(band(way(0, 0), -400, 1060), with: .color(Color(hex: EmberStyle.magenta)))
                context.fill(band(way(0.05, 0), -400, 1060), with: .color(Color(hex: EmberStyle.cyan)))
                let x = way(0.1, tail), foot = -400 - tail, broad = band(x, foot, 1060)
                context.fill(broad, with: .linearGradient(Gradient(colors: [Color(hex: 0x7A1FC0), Color(hex: 0x4A1390), Color(hex: 0x2C0B63)]), startPoint: CGPoint(x: x + 1060 * u, y: 0), endPoint: CGPoint(x: x + foot * u, y: size.height)))
                context.fill(band(x, 820, 880), with: .color(Color(hex: EmberStyle.magenta, opacity: 0.85)))
                context.fill(band(x, 300, 620), with: .color(Color(hex: 0x9A35E0, opacity: 0.4)))
                // The dots go with the stripe and shrink towards its head.
                let step = 34 * u
                var dots = Path(), row = 0
                for y in stride(from: 0, through: size.height, by: step * 0.86) {
                    let lean = -360 * u * y / max(size.height, 1) + (row.isMultiple(of: 2) ? 0 : step / 2); row += 1
                    for column in 0..<16 {
                        let at = x + foot * u + 50 * u + lean + CGFloat(column) * step, r = step * 0.42 * (1 - CGFloat(column) / 16)
                        if at > -step, at < size.width + step { dots.addEllipse(in: CGRect(x: at - r, y: y - r, width: 2 * r, height: 2 * r)) }
                    }
                }
                context.fill(dots, with: .color(Color(hex: EmberStyle.magenta, opacity: 0.5)))
                context.fill(band(x, foot - 26, foot + 8), with: .color(Color(hex: EmberStyle.yellow)))
                context.fill(band(x, foot + 8, foot + 40), with: .color(Color(hex: EmberStyle.ink)))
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

/// Rays from behind something, light there and deep at the page's edge, with a print's dots growing towards it: the ground a comic gives a hero.
struct EmberBurst {
    let at: CGPoint
    /// Where the deepest tone is reached.
    let near: CGFloat
    /// From the middle out, five of them.
    let tones: [UInt32]
    let ray: UInt32
    /// From one dot to the next.
    let step: CGFloat
    let seed: Int
    var light = 0.16

    func paint(_ cg: CGContext, _ size: CGSize) {
        let far = hypot(size.width, size.height)
        if let fill = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: tones.map { EmberStyle.cg($0) } as CFArray, locations: [0, 0.22, 0.5, 0.78, 1]) {
            cg.drawRadialGradient(fill, startCenter: at, startRadius: 0, endCenter: at, endRadius: near, options: .drawsAfterEndLocation)
        }
        // No two rays as wide as each other.
        var turn = 0.13, index = seed
        while turn < 2 * .pi {
            let gap = 0.09 + 0.1 * EmberTime.chance(index), wide = 0.05 + 0.1 * EmberTime.chance(index + 7)
            cg.move(to: at)
            for a in [turn, turn + wide] { cg.addLine(to: CGPoint(x: at.x + cos(a) * far, y: at.y + sin(a) * far)) }
            cg.closePath(); cg.setFillColor(index.isMultiple(of: 3) ? UIColor.white.withAlphaComponent(light).cgColor : EmberStyle.cg(ray, 0.34)); cg.fillPath()
            turn += wide + gap; index += 1
        }
        cg.setFillColor(EmberStyle.cg(tones[4], 0.75))
        for row in 0...Int(size.height / (step * 0.86)) {
            let y = CGFloat(row) * step * 0.86
            for column in 0...Int(size.width / step) {
                let x = (CGFloat(column) + (row.isMultiple(of: 2) ? 0 : 0.5)) * step, r = step * 0.5 * min(1, max(0, (hypot(x - at.x, y - at.y) / near - 0.42) / 0.5))
                if r > 0.4 { cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
            }
        }
    }
}

/// The jagged star a blow leaves, longer along one line if `long` says so. A point that would reach into one of `clear` stays short;
/// stars laid over each other are all judged by the largest, `judged` times this one.
enum EmberStar {
    static func path(_ at: CGPoint, _ size: CGFloat, long: CGFloat = 0, along: CGFloat = 0, points: Int = 18, seed: Int, clear: [CGRect] = [], judged: CGFloat = 1) -> Path {
        Path { path in
            path.addLines((0..<points * 2).map { i in
                let a = CGFloat(i) / CGFloat(points) * .pi, flat = abs(cos(a)), far = i.isMultiple(of: 2) ? size * (1 + 0.27 * CGFloat(EmberTime.chance(i * 3 + seed))) + long * pow(flat, 5) : size * (long > 0 ? 0.8 + 0.25 * flat : 0.76)
                func tip(_ far: CGFloat) -> CGPoint { CGPoint(x: at.x + cos(a + along) * far, y: at.y + sin(a + along) * far) }
                return i.isMultiple(of: 2) && [0.4, 0.55, 0.7, 0.85, 1].contains { share in clear.contains { $0.contains(tip(far * judged * share)) } } ? tip(size * 0.6) : tip(far)
            })
            path.closeSubpath()
        }
    }
}

/// The page a prize comes down on: rays in its own colour that go over into magenta, two long slabs that shoot across behind it, a star where it
/// lands, sparks; the words stand in the dark at the foot. A rank lost is the same page gone cold: the rays sunk, the slabs and the star dull,
/// rain across it, nothing that flies.
struct EmberMomentGround: View {
    let model: LookMomentModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    private var rise: Bool { model.kind == .rise }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, middle = model.spot(in: size), here = model.landed || reduceMotion, wide = LookMomentModel.unit(size), side = hypot(size.width, size.height) * 2
            ZStack(alignment: .topLeading) {
                Color(hex: EmberStyle.ink)
                Image(uiImage: ground(size, middle, wide)).resizable().frame(width: size.width, height: size.height).opacity(here ? 1 : 0.45)
                if rise {
                    EmberRays(middle: CGPoint(x: side / 2, y: side / 2), color: .white, strength: 0.16, count: 18, fill: 0.3)
                        .frame(width: side, height: side)
                        .mask { RadialGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0), location: 1)], center: .center, startRadius: wide * 0.2, endRadius: wide * 0.95) }
                        .rotationEffect(.degrees(here ? 16 : 0)).position(middle).opacity(here ? 1 : 0)
                        .animation(reduceMotion ? nil : .easeOut(duration: 2.4), value: model.landed)
                }
                slab(rise ? EmberStyle.cyan : 0x2C5A86, size, wide, lift: -0.17).offset(x: here ? 0 : -size.width * 2.4).position(middle)
                slab(rise ? EmberStyle.magenta : 0x5A2A6C, size, wide, lift: 0.17).offset(x: here ? 0 : size.width * 2.4).position(middle)
                star(wide).scaleEffect(here ? 1 : 0.3).position(middle).opacity(here ? 1 : 0)
                    .animation(reduceMotion ? nil : rise ? .spring(response: 0.3, dampingFraction: 0.5) : .easeOut(duration: 0.3), value: model.landed)
                foot(size, middle, wide)
                if rise, model.landed, !reduceMotion {
                    EmberMoment(length: 1.3) { t in
                        if t < 1.3 {
                            Canvas { context, _ in
                                let gone = EmberTime.part(t, 0, 0.4)
                                context.emberRing(middle, wide * EmberTime.mix(0.3, 1.1, EmberTime.out(gone)), 12 * (1 - gone) + 1, 1 - gone, EmberStyle.yellow)
                                context.emberSparks(t, at: middle, count: 80, seed: 41, colors: [0xFFFFFF, EmberStyle.gold, EmberStyle.cyan, EmberStyle.yellow], speed: 620, life: 1.2, fall: 220)
                                let flash = 0.6 * (1 - EmberTime.part(t, 0, 0.2))
                                if flash > 0 { context.opacity = flash; context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: EmberStyle.yellow))) }
                            }
                        }
                    }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
            .animation(reduceMotion ? nil : .timingCurve(0.2, 0.9, 0.3, 1, duration: rise ? 0.24 : 0.5), value: model.landed)
        }
    }

    /// Painted once for each page and colour.
    private func ground(_ size: CGSize, _ at: CGPoint, _ wide: CGFloat) -> UIImage {
        let tint = UIColor(model.tint), lamp = EmberStyle.hex(tint), key = "moment|\(rise)|\(size)|\(Int(at.x)),\(Int(at.y))|\(lamp)"
        return EmberPictures.kept(key) {
            EmberPictures.draw(size, scale: 2) { cg in
                EmberBurst(at: at, near: max(wide * 1.25, hypot(size.width, size.height) * 0.62), tones: rise ? [EmberStyle.blend(lamp, 0xFFFFFF, 0.5), EmberStyle.blend(lamp, 0xFF5A1E, 0.25), 0xC8186E, 0x5E0C56, 0x1C0630] : [0x7686C8, 0x46529C, 0x272A66, 0x14113C, EmberStyle.ink],
                           ray: rise ? 0x3A0636 : 0x0A0A2A, step: wide * 0.024, seed: rise ? 12 : 64, light: rise ? 0.16 : 0.07).paint(cg, size)
                guard !rise else { return }
                // Rain, along the plates' own slant.
                for i in 0..<120 {
                    let x = EmberTime.chance(i * 3) * size.width * 1.2, y = EmberTime.chance(i * 7 + 2) * size.height, long = wide * (0.05 + 0.13 * EmberTime.chance(i * 11))
                    cg.setStrokeColor(EmberStyle.cg(0xB9C8FF, 0.10 + 0.22 * EmberTime.chance(i * 5))); cg.setLineWidth(1 + 1.4 * EmberTime.chance(i * 13))
                    cg.move(to: CGPoint(x: x, y: y)); cg.addLine(to: CGPoint(x: x - long * 0.3, y: y + long)); cg.strokePath()
                }
            }
        }
    }

    private func slab(_ color: UInt32, _ size: CGSize, _ wide: CGFloat, lift: CGFloat) -> some View {
        let shape = EmberPlateShape(slant: wide * 0.05), long = max(size.width, wide) * 2.2, tall = wide * 0.2
        return ZStack {
            shape.fill(Color(hex: EmberStyle.ink)).frame(width: long, height: tall + 12)
            shape.fill(Color(hex: color)).frame(width: long, height: tall)
            shape.fill(.white.opacity(rise ? 0.28 : 0.08)).frame(width: long, height: tall * 0.16).offset(y: -tall * 0.32)
        }
        .rotationEffect(.degrees(-9)).offset(y: wide * lift)
    }

    private func star(_ wide: CGFloat) -> some View {
        let box = wide * 1.1, at = CGPoint(x: box / 2, y: box / 2), size = wide * 0.292
        return ZStack {
            EmberStar.path(at, size * 1.08, points: 15, seed: 5).fill(Color(hex: EmberStyle.ink))
            EmberStar.path(at, size, points: 15, seed: 5).fill(Color(hex: rise ? EmberStyle.yellow : 0x8C97CC))
            EmberStar.path(at, size * 0.85, points: 15, seed: 5).fill(rise ? Color(hex: 0xFF8A1E) : Color(hex: 0x2A2C6A))
        }
        .frame(width: box, height: box)
    }

    /// The dark the words and the button stand on: under the prize, or beside it on a phone on its side.
    @ViewBuilder private func foot(_ size: CGSize, _ at: CGPoint, _ wide: CGFloat) -> some View {
        let ink = Color(hex: rise ? 0x12041F : EmberStyle.ink), dark = Gradient(stops: [.init(color: ink.opacity(0), location: 0), .init(color: ink.opacity(0.9), location: 0.17), .init(color: ink.opacity(0.84), location: 1)])
        if size.width > size.height {
            let from = at.x + wide * 0.34
            LinearGradient(gradient: dark, startPoint: .leading, endPoint: .trailing).frame(width: max(0, size.width - from), height: size.height).offset(x: from)
        } else {
            let from = at.y + wide * 0.33
            LinearGradient(gradient: dark, startPoint: .top, endPoint: .bottom).frame(width: size.width, height: max(0, size.height - from)).offset(y: from)
        }
    }
}

// MARK: A gold card turns over

extension EmberSplash {
    /// Seen edge-on it flares like a star, two rings run out from it and sparks fly.
    static func gold(card: CGRect, t: Double, edge: Double, in context: GraphicsContext) {
        let middle = CGPoint(x: card.midX, y: card.midY), flare = sin(EmberTime.part(t, edge - 0.12, 0.3) * .pi)
        context.emberGlow(middle, card.width * 1.3, EmberStyle.gold, 0.5 * (1 - EmberTime.part(t, 0.4, 0.8)) * EmberTime.part(t, 0, 0.1) + 0.5 * flare)
        if flare > 0 {
            var star = context
            star.blendMode = .plusLighter; star.opacity = flare
            star.addFilter(.shadow(color: Color(hex: EmberStyle.gold), radius: 14))
            let thin = card.width * 0.02 * (1 + flare)
            star.fill(Path(ellipseIn: CGRect(x: middle.x - thin, y: middle.y - card.height, width: 2 * thin, height: 2 * card.height)), with: .color(.white))
            star.fill(Path(ellipseIn: CGRect(x: middle.x - card.width * 1.5, y: middle.y - 2, width: card.width * 3, height: 4)), with: .color(.white))
        }
        for (start, long) in [(edge + 0.1, 0.6), (edge + 0.24, 0.75)] {
            let k = EmberTime.part(t, start, long)
            if k > 0 { context.emberRing(middle, card.width * EmberTime.mix(0.28, 1.5, EmberTime.out(k)), 7 * (1 - k) + 1.5, 1 - k, EmberStyle.gold) }
        }
        context.emberSparks(t - edge - 0.1, at: middle, count: 60, seed: 77, colors: [EmberStyle.gold, 0xFFFFFF, EmberStyle.cyan, 0xFF9BE0], speed: card.width * 3.4, life: 1.05, fall: 210)
    }
}

extension EmberSplash {
    /// A short word about the play ("First strike"): a slanted plate that snaps in, leaning as every headline does.
    static func sign(_ title: String, at point: CGPoint, color: Color, t: Double, in context: GraphicsContext) {
        var layer = context
        let words = layer.resolve(Text(EmberStyle.loud(title)).font(EmberStyle.font(.title, 22)).foregroundStyle(.white)), size = words.measure(in: CGSize(width: 300, height: 60))
        let box = CGRect(x: -size.width / 2 - 16, y: -size.height / 2 - 4, width: size.width + 32, height: size.height + 8), plate = EmberPlateShape(slant: 12).path(in: box)
        // The stack lies by the screen's edge: the sign stays whole.
        let screen = context.clipBoundingRect, room = box.width / 2 + 12
        layer.translateBy(x: screen.width > room * 2 ? min(max(point.x, screen.minX + room), screen.maxX - room) : point.x, y: point.y); layer.rotate(by: .degrees(-3))
        let big = 1 + 0.7 * (1 - EmberTime.out(EmberTime.part(t, 0, 0.1))); layer.scaleBy(x: big, y: big)
        layer.fill(plate.offsetBy(dx: 5, dy: 6), with: .color(color))
        layer.fill(plate, with: .color(Color(hex: EmberStyle.night)))
        layer.stroke(plate, with: .color(color), lineWidth: 2.5)
        layer.draw(words, at: .zero)
    }
}

/// Its name lands on its foot letter by letter and goes again.
struct EmberCardName: View {
    let name: String
    let card: CGSize
    @State private var gone = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        let words = EmberStyle.loud(ShowcaseText.short(name)), size = min(card.width * 0.3, card.width * 1.1 / max(EmberLetters.width(words), 0.01))
        if !reduceMotion {
            LookBigWord(text: words, delay: BoardFXSceneArt.edge + 0.3) { EmberLine(text: words, size: size, fill: .gold, align: .center) }
                .rotationEffect(.degrees(-5)).position(x: card.width / 2, y: card.height * 0.86).opacity(gone ? 0 : 1)
                .onAppear { withAnimation(.easeOut(duration: 0.25).delay(1.65)) { gone = true } }
                .accessibilityHidden(true)
        }
    }
}

/// Where the first gold card of an opened pack turned (EmberCardName says so).
struct EmberPullKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// A gold card pulled from a pack: the page behind the cards breaks into gold rays from it and keeps them while the pack lies open, and
/// one word stands over the page's head for a moment. Nothing in any other look.
struct EmberPullStage: ViewModifier {
    /// A new pack starts from the dark again.
    let pack: String

    func body(content: Content) -> some View {
        content
            .backgroundPreferenceValue(EmberPullKey.self) { pulled in
                GeometryReader { proxy in if let pulled { EmberPullRays(at: CGPoint(x: proxy[pulled].midX, y: proxy[pulled].midY)).id(pack) } }.ignoresSafeArea()
            }
            .overlayPreferenceValue(EmberPullKey.self, alignment: .top) { pulled in if pulled != nil { EmberPullWord().id(pack) } }
    }
}

private struct EmberPullRays: View {
    let at: CGPoint
    @State private var here = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                context.withCGContext { EmberBurst(at: at, near: hypot(size.width, size.height) * 0.72, tones: [0xFFD96B, 0xFF9F2E, 0xB8324F, 0x4A1560, EmberStyle.night], ray: 0xFFE38A, step: 9, seed: 31, light: 0.12).paint($0, size) }
            }
            .mask {
                // They run out from the card, they don't fade in.
                Circle().frame(width: 2 * hypot(proxy.size.width, proxy.size.height), height: 2 * hypot(proxy.size.width, proxy.size.height))
                    .scaleEffect(here || reduceMotion ? 1 : 0.02).position(at)
            }
            .opacity(0.9)
        }
        .onAppear { withAnimation(reduceMotion ? nil : .timingCurve(0.15, 0.8, 0.3, 1, duration: 0.5).delay(BoardFXSceneArt.edge)) { here = true } }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct EmberPullWord: View {
    @State private var gone = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion {
            let words = EmberStyle.loud(String(localized: "Gold") + "!")
            LookBigWord(text: words, delay: BoardFXSceneArt.edge + 0.1) { EmberLine(text: words, size: 58, fill: .gold, align: .center) }
                // As high as the page's own head, so it neither leaves the screen nor lies on a card.
                .rotationEffect(.degrees(-3)).padding(.top, 2).scaleEffect(gone ? 1.08 : 1).opacity(gone ? 0 : 1)
                .onAppear { withAnimation(.easeIn(duration: 0.22).delay(1.9)) { gone = true } }
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
