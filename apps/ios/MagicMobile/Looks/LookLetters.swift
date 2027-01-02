import SwiftUI

// A big word arriving the way its look says it (LookManner): Victory, a new rank, whose turn it is, a commander's name. The word itself
// is the look's own view; it is drawn once to a picture, cut into letters, and the letters are moved on one canvas. When they have
// landed the picture is gone and the view stands there.

private struct LookSnapshotKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// This copy of a view is only being photographed: nothing in it may report where it stands.
    var lookSnapshot: Bool {
        get { self[LookSnapshotKey.self] }
        set { self[LookSnapshotKey.self] = newValue }
    }
}

/// What flies off a word and glows on it.
struct LookWordColors {
    var hot = Color.white
    var spark = ArenaMenuStyle.gold
    var deep = Color.black

    static func of(_ look: AppLook, tint: LookTint) -> LookWordColors {
        switch look {
        case .ink: LookWordColors(spark: Color(hex: InkStyle.accent(tint)), deep: Color(hex: InkStyle.ink))
        case .ember: LookWordColors(hot: Color(hex: 0xFFF3C0), spark: Color(hex: EmberStyle.yellow), deep: Color(hex: EmberStyle.ink))
        case .arcana: LookWordColors(hot: Color(hex: 0xFFF1C2), spark: Color(hex: 0xD9A441), deep: ArcanaStyle.inkColor)
        case .tavern: LookWordColors(hot: Color(hex: 0xFFE3A6), spark: Color(hex: 0xFF9A3D), deep: InnStyle.night)
        case .observatory: LookWordColors(hot: Color(hex: 0xFFF6DC), spark: ObservatoryStyle.wireLit, deep: ObservatoryStyle.shade)
        case .gate: LookWordColors(hot: .white, spark: Color(hex: 0xFFD978), deep: Color(hex: 0xC9B49A))
        case .modern, .today: LookWordColors()
        }
    }
}

struct LookBigWord<Word: View>: View {
    let text: String
    /// A defeat: no heat, no splash.
    var quiet = false
    var delay = 0.0
    /// How much faster than a victory: a turn's word is over the play.
    var pace = 1.0
    /// False while something else has the page; the word waits unseen.
    var ready = true
    /// Off for a page's own headline: its letters land, and nothing flies off them.
    var splash = true
    @ViewBuilder let word: () -> Word
    @State private var sheet: LookLetterSheet?
    @State private var began: Date?
    @State private var landed = false
    @Environment(\.self) private var environment
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.lookTint) private var tint
    @Environment(\.wordLook) private var own

    private var look: AppLook { own ?? LookSkin.look }
    private var moves: Bool { !reduceMotion && look != .today }

    var body: some View {
        word()
            .opacity(!moves || landed ? 1 : 0)
            .background {
                if moves, !landed, ready {
                    GeometryReader { proxy in Color.clear.task { await play(proxy.size) } }
                }
            }
            .overlay {
                if !landed, let sheet, let began {
                    TimelineView(.animation) { _ in
                        Canvas { context, _ in
                            LookLetterStage.draw(sheet, at: BoardFXTime.now.timeIntervalSince(began) * pace, colors: .of(look, tint: tint), splash: splash, in: &context)
                        }
                    }
                    .frame(width: sheet.size.width + 2 * LookLetterStage.room, height: sheet.size.height + 2 * LookLetterStage.room)
                    .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }

    private func play(_ size: CGSize) async {
        guard sheet == nil, size.width > 1, size.height > 1 else { return }
        let letters = text.filter { !$0.isWhitespace }.count
        guard let made = LookLetterSheet(word().environment(\.self, environment).environment(\.lookSnapshot, true), size: size,
                                         timing: LookWordTiming(look.manner, letters: letters, quiet: quiet), scale: scale,
                                         hot: LookWordColors.of(look, tint: tint).hot) else { landed = true; return }
        if delay > 0 { try? await BoardFXTime.sleep(delay) }
        sheet = made
        began = BoardFXTime.now
        // What flew off it falls for a moment longer than the letters move.
        try? await BoardFXTime.sleep((made.timing.total + 0.12) / pace)
        landed = true
        sheet = nil
    }
}

/// A finished word as a picture, and where its letters are in it.
struct LookLetterSheet {
    let image: CGImage
    /// The same letters in white heat: a second picture to lay over the first, as a mask made on every frame would cost two layers a letter.
    let heat: CGImage
    let scale: CGFloat
    /// The word's own size; the picture has `bleed` more on every side for its shadows.
    let size: CGSize
    /// The letters' edges in the picture, in points; one more than there are letters.
    let cuts: [CGFloat]
    let timing: LookWordTiming
    static let bleed: CGFloat = 22

    @MainActor init?(_ word: some View, size: CGSize, timing: LookWordTiming, scale: CGFloat, hot: Color = .white) {
        let renderer = ImageRenderer(content: word.frame(width: size.width, height: size.height).padding(Self.bleed))
        renderer.scale = min(scale, 3)
        guard let image = renderer.cgImage, let heat = Self.filled(image, with: UIColor(hot).cgColor, faces: timing.manner == .neon) else { return nil }
        let columns = Self.columns(image, size: size, lean: timing.manner.lean)
        let cuts = LookLetterCuts.cuts(columns, letters: timing.letters)
        self.image = image; self.heat = heat; self.size = size; self.scale = renderer.scale
        self.cuts = cuts.map(CGFloat.init)
        self.timing = LookWordTiming(timing.manner, letters: cuts.count - 1, quiet: timing.quiet)
    }

    /// Everything that is drawn in the picture, in one colour. Ember's letters have a dark rim, which stays dark: only their faces glow.
    private static func filled(_ image: CGImage, with color: CGColor, faces: Bool) -> CGImage? {
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let all = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.draw(image, in: all)
        if faces {
            context.setBlendMode(.overlay)
            for light in [UIColor.white.cgColor, color] { context.setFillColor(light); context.fill(all) }
            context.setBlendMode(.destinationIn)
            context.draw(image, in: all)
        } else {
            context.setBlendMode(.sourceIn)
            context.setFillColor(color)
            context.fill(all)
        }
        return context.makeImage()
    }

    /// How much solid ink stands in every point of its width; shadows are not ink. Leaning letters are counted upright, and by their
    /// bright faces, because their dark edges run into each other.
    private static func columns(_ image: CGImage, size: CGSize, lean: CGFloat) -> [Int] {
        let width = Int(size.width + 2 * bleed), height = 40, high = size.height + 2 * bleed
        var pixels = [UInt8](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: (lean == 0 ? CGImageAlphaInfo.alphaOnly : .none).rawValue) else { return }
            context.interpolationQuality = .medium
            if lean != 0 { context.concatenate(CGAffineTransform(a: 1, b: 0, c: -lean * high / CGFloat(height), d: 1, tx: lean * high / 2, ty: 0)) }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return (0..<width).map { x in (0..<height).reduce(0) { $0 + (pixels[$1 * width + x] > (lean == 0 ? 205 : 110) ? 1 : 0) } }
    }

    /// Where letter `index` is in the picture, its shadow included at the word's two ends.
    func slice(_ index: Int) -> CGRect {
        let full = size.width + 2 * Self.bleed
        let left = index == 0 ? 0 : cuts[index], right = index == cuts.count - 2 ? full : cuts[index + 1]
        return CGRect(x: left, y: 0, width: right - left, height: size.height + 2 * Self.bleed)
    }

    /// The same letter's piece of the picture, cut along its lean; whole at the word's two ends.
    func piece(_ index: Int) -> Path {
        let slice = slice(index), over = timing.manner.lean * slice.height / 2
        guard over != 0 else { return Path(slice) }
        let left = index == 0 ? slice.minX - over : slice.minX, right = index == cuts.count - 2 ? slice.maxX + over : slice.maxX
        return Path { path in
            path.addLines([CGPoint(x: left + over, y: slice.minY), CGPoint(x: right + over, y: slice.minY), CGPoint(x: right - over, y: slice.maxY), CGPoint(x: left - over, y: slice.maxY)])
            path.closeSubpath()
        }
    }
}

/// Draws the letters and what flies off them. Static, so the board's own canvas can use it too (docs/MOTION.md).
/// Plain fills and pictures only: four names arrive at once over a table, and layers, masks and blurs made that stand still.
enum LookLetterStage {
    /// Free canvas round the word, for splashes and falling letters.
    static let room: CGFloat = 130

    static func draw(_ sheet: LookLetterSheet, at time: Double, colors: LookWordColors, splash: Bool = true, in context: inout GraphicsContext) {
        let bleed = LookLetterSheet.bleed, timing = sheet.timing, count = sheet.cuts.count - 1
        let full = CGRect(x: room - bleed, y: room - bleed, width: sheet.size.width + 2 * bleed, height: sheet.size.height + 2 * bleed)
        let word = CGRect(x: full.minX + (sheet.cuts.first ?? 0), y: room, width: (sheet.cuts.last ?? 0) - (sheet.cuts.first ?? 0), height: sheet.size.height)
        let image = context.resolve(Image(decorative: sheet.image, scale: sheet.scale)), heat = context.resolve(Image(decorative: sheet.heat, scale: sheet.scale))
        let tall = sheet.size.height * 0.72
        let foot = word.maxY - word.height * 0.12, shake = timing.shake(at: time)
        func middle(_ index: Int) -> CGPoint { let slice = sheet.slice(index); return CGPoint(x: full.minX + slice.midX, y: full.midY) }

        if splash { under(timing, at: time, word: word, foot: foot, tall: tall, count: count, middle: middle, colors: colors, in: &context) }
        if timing.manner == .neon {
            // All of them first: a letter's shadow never lies over the letter before it.
            for index in 0..<count {
                let piece = sheet.piece(index).offsetBy(dx: full.minX, dy: full.minY)
                EmberSplash.shadows(image, timing.pose(index, at: time), tall: tall, at: CGPoint(x: middle(index).x, y: full.midY), shake: shake, piece: piece, in: full, context)
            }
        }
        for index in 0..<count {
            let pose = timing.pose(index, at: time)
            guard pose.opacity > 0, pose.reveal > 0 else { continue }
            let slice = sheet.slice(index).offsetBy(dx: full.minX, dy: full.minY), centre = CGPoint(x: slice.midX, y: slice.midY)
            var letter = context
            // Modern's words stay behind the line they rise from.
            if timing.manner == .slide { letter.clip(to: Path(CGRect(x: full.minX, y: full.minY, width: full.width, height: foot + 5 - full.minY))) }
            letter.translateBy(x: centre.x + pose.x * tall + shake.width, y: centre.y + pose.y * tall + shake.height)
            letter.rotate(by: .degrees(pose.angle))
            letter.scaleBy(x: pose.scale, y: pose.scale)
            letter.translateBy(x: -centre.x, y: -centre.y)
            var open = slice
            if timing.manner == .gild { open.size.width *= pose.reveal }
            if timing.manner == .stone { open = CGRect(x: slice.minX, y: slice.midY - slice.height / 2 * pose.reveal, width: slice.width, height: slice.height * pose.reveal) }
            letter.clip(to: timing.manner.lean == 0 ? Path(open) : sheet.piece(index).offsetBy(dx: full.minX, dy: full.minY))
            letter.opacity = pose.opacity
            letter.draw(image, in: full)
            guard pose.heat > 0.01 else { continue }
            letter.opacity = pose.opacity * pose.heat
            letter.draw(heat, in: full)
        }
        if splash { over(timing, at: time, word: word, foot: foot, tall: tall, count: count, middle: middle, colors: colors, in: &context) }
    }

    // MARK: Round the letters

    /// A number between 0 and 1 that is always the same for the same place.
    static func chance(_ a: Int, _ b: Int) -> CGFloat {
        let wave = sin(Double(a) * 127.1 + Double(b) * 311.7) * 43758.5453
        return CGFloat(wave - wave.rounded(.down))
    }

    static func star(_ centre: CGPoint, _ radius: CGFloat, waist: CGFloat = 0.14) -> Path {
        Path { path in
            for point in 0..<8 {
                let angle = CGFloat(point) * .pi / 4 - .pi / 2, far = point.isMultiple(of: 2) ? radius : radius * waist
                let place = CGPoint(x: centre.x + cos(angle) * far, y: centre.y + sin(angle) * far)
                if point == 0 { path.move(to: place) } else { path.addLine(to: place) }
            }
            path.closeSubpath()
        }
    }

    private static func under(_ timing: LookWordTiming, at time: Double, word: CGRect, foot: CGFloat, tall: CGFloat, count: Int,
                              middle: (Int) -> CGPoint, colors: LookWordColors, in context: inout GraphicsContext) {
        switch timing.manner {
        case .neon where !timing.quiet: EmberSplash.under(at: time, lands: timing.lands, count: count, word: word, tall: tall, middle: middle, in: context)
        case .slam where !timing.quiet:
            // Ink flung out from under every letter as it hits.
            for index in 0..<count {
                let age = CGFloat((time - timing.lands(index)) / 0.42)
                guard age > 0, age < 1 else { continue }
                let centre = middle(index), out = 1 - pow(1 - age, 3)
                for drop in 0..<7 {
                    let angle = (chance(index, drop) * 2 - 0.5) * .pi, far = (0.45 + 0.9 * chance(drop, index + 7)) * tall * out
                    let size = (2.5 + 8 * chance(index + 3, drop)) * (1 - age * age)
                    let place = CGPoint(x: centre.x + cos(angle) * far, y: centre.y + sin(angle) * far * 0.8 + 26 * age * age)
                    var blot = context
                    blot.translateBy(x: place.x, y: place.y); blot.rotate(by: .radians(angle))
                    blot.fill(Path(ellipseIn: CGRect(x: -size * (1.5 - age * 0.5), y: -size / 2, width: size * (3 - age), height: size)),
                              with: .color(drop.isMultiple(of: 3) ? colors.spark : colors.deep))
                }
            }
        case .stone where !timing.quiet:
            // The crack the light comes from.
            let p = CGFloat(min(1, time / 0.22)), left = CGFloat(max(0, 1 - max(0, time - 0.3) / 0.5))
            guard left > 0 else { return }
            let beam = CGRect(x: word.midX - word.width * 0.62 * p, y: word.midY - 2.5 * left, width: word.width * 1.24 * p, height: 5 * left)
            var light = context
            light.translateBy(x: beam.midX, y: beam.midY); light.scaleBy(x: 1, y: 27 / max(beam.width / 2, 1))
            light.fill(Path(ellipseIn: CGRect(x: -beam.width / 2, y: -beam.width / 2, width: beam.width, height: beam.width)),
                       with: .radialGradient(Gradient(colors: [colors.spark.opacity(0.9 * left), colors.spark.opacity(0.5 * left), .clear]), center: .zero, startRadius: 0, endRadius: beam.width / 2))
            context.fill(Path(ellipseIn: beam), with: .color(colors.hot))
        case .stars:
            // The line that joined the stars, and the stars themselves.
            let fade = CGFloat(max(0, 1 - max(0, time - timing.lands(0)) / 0.5))
            guard fade > 0, count > 0 else { return }
            func place(_ index: Int) -> CGPoint {
                let pose = timing.pose(index, at: max(time, timing.start(index) + 0.001)), centre = middle(index)
                return CGPoint(x: centre.x + pose.x * tall, y: centre.y + pose.y * tall)
            }
            var line = Path()
            for index in 0..<count where time >= timing.start(index) {
                if index == 0 { line.move(to: place(0)) } else { line.addLine(to: place(index)) }
            }
            context.stroke(line, with: .color(colors.spark.opacity(0.6 * fade)), lineWidth: 1)
            guard !timing.quiet else { return }
            for index in 0..<count where time >= timing.start(index) {
                let p = CGFloat(min(1, (time - timing.start(index)) / timing.flight))
                context.fill(star(place(index), 11 * (1 - p * p) + 2), with: .color(colors.hot.opacity(1 - p * 0.9)))
            }
        default: break
        }
    }

    private static func over(_ timing: LookWordTiming, at time: Double, word: CGRect, foot: CGFloat, tall: CGFloat, count: Int,
                             middle: (Int) -> CGPoint, colors: LookWordColors, in context: inout GraphicsContext) {
        switch timing.manner {
        case .slide:
            let p = 1 - pow(1 - CGFloat(min(1, time / 0.30)), 3), away = CGFloat(min(1, max(0, time - timing.total + 0.26) / 0.26))
            let left = word.minX + word.width * away * away
            context.fill(Path(CGRect(x: left, y: foot + 5, width: max(0, word.minX + word.width * p - left), height: 2)), with: .color(colors.spark))
        case .neon where !timing.quiet: EmberSplash.over(at: time - timing.lands(count - 1), word: word, in: context)
        case .slam where !timing.quiet:
            // One burst of short strokes when the last letter is down.
            let age = CGFloat((time - timing.lands(count - 1)) / 0.24)
            guard age > 0, age < 1 else { return }
            let out = 1 - pow(1 - age, 2)
            for ray in 0..<16 {
                let angle = CGFloat(ray) / 16 * 2 * .pi + chance(ray, 1) * 0.25, c = cos(angle), s = sin(angle)
                let near = CGPoint(x: word.midX + c * word.width * 0.53, y: word.midY + s * word.height * 0.62), long = (16 + 34 * chance(ray, 5)) * (1 - age)
                let from = CGPoint(x: near.x + c * 42 * out, y: near.y + s * 42 * out)
                context.stroke(Path { $0.move(to: from); $0.addLine(to: CGPoint(x: from.x + c * long, y: from.y + s * long)) },
                               with: .color(ray.isMultiple(of: 2) ? colors.hot : colors.spark), style: StrokeStyle(lineWidth: 5 * (1 - age) + 1, lineCap: .butt))
            }
        case .gild:
            // The gilder's edge, and the glints it leaves.
            guard !timing.quiet else { return }
            for index in 0..<count {
                let pose = timing.pose(index, at: time), slice = middle(index)
                if pose.reveal > 0, pose.reveal < 1 {
                    let half = word.width / CGFloat(count) / 2, x = slice.x - half + 2 * half * pose.reveal
                    context.fill(Path(CGRect(x: x - 9, y: word.minY + word.height * 0.06, width: 18, height: word.height * 0.88)),
                                 with: .linearGradient(Gradient(colors: [.clear, colors.hot, .clear]), startPoint: CGPoint(x: x - 9, y: 0), endPoint: CGPoint(x: x + 9, y: 0)))
                }
                let age = CGFloat((time - timing.lands(index)) / 0.4)
                if age > 0, age < 1 {
                    let place = CGPoint(x: slice.x + (chance(index, 2) - 0.5) * tall * 0.5, y: word.minY + word.height * (0.15 + 0.6 * chance(index, 9)))
                    context.fill(star(place, 12 * sin(age * .pi)), with: .color(colors.hot))
                }
            }
        case .drop where !timing.quiet:
            // Dust from under each letter and a few sparks.
            for index in 0..<count {
                let age = CGFloat((time - timing.lands(index)) / 0.40)
                guard age > 0, age < 1 else { continue }
                let centre = CGPoint(x: middle(index).x, y: foot)
                for side: CGFloat in [-1, 1] {
                    let wide = 10 + 20 * age
                    context.fill(Path(ellipseIn: CGRect(x: centre.x + side * (8 + 20 * age) - wide / 2, y: centre.y - 3 - 5 * age, width: wide, height: 7 + 5 * age)),
                                 with: .color(colors.hot.opacity(0.20 * (1 - age))))
                    let spark = CGPoint(x: centre.x + side * (6 + 30 * age * chance(index, Int(side) + 4)), y: centre.y - 46 * age * (1 - age * 0.55) * (0.6 + chance(index, Int(side) + 9)))
                    context.fill(Path(ellipseIn: CGRect(x: spark.x - 1.5, y: spark.y - 1.5, width: 3, height: 3)), with: .color(colors.spark.opacity(1 - age)))
                }
            }
        case .stone where !timing.quiet:
            // Grit out of the cut.
            for grain in 0..<18 {
                let age = CGFloat((time - 0.12 - Double(chance(grain, 3)) * 0.45) / 0.6)
                guard age > 0, age < 1 else { continue }
                let x = word.minX + word.width * chance(grain, 1), y = word.midY + word.height * 0.2 + 64 * age * age, size = 1.5 + 2 * chance(grain, 8)
                context.fill(Path(CGRect(x: x, y: y, width: size, height: size)), with: .color(colors.deep.opacity(0.8 * (1 - age))))
            }
        default: break
        }
    }
}
