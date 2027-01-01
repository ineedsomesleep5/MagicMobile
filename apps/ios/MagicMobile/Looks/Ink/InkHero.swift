import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// A commander's art made ready for a whole page: twice as large and sharpened (a card's picture is only a few hundred pixels
/// wide), the figure alone in a thick line of ink, and the picture as a print in ink and one colour. Made once, off the main thread.
struct InkHeroArt {
    let sharp: UIImage
    /// Nil when the phone finds no figure.
    let figure: UIImage?
    /// The picture itself doesn't cut the figure off at the top.
    let whole: Bool
    let poster: UIImage
    /// Its head, in shares of the art from the upper left.
    let head: CGPoint

    private final class Box { let value: InkHeroArt; init(_ value: InkHeroArt) { self.value = value } }
    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.countLimit = 3
        return cache
    }()

    private actor Worker {
        private nonisolated let queue = ArtQueue.make("ink")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

        func make(_ art: CGImage, accent: UInt32, key: NSString) -> InkHeroArt? {
            if let kept = cache.object(forKey: key) { return kept.value }
            guard let made = autoreleasepool(invoking: { InkHeroArt.make(art, accent: accent) }) else { return nil }
            cache.setObject(Box(made), forKey: key)
            return made
        }
    }
    private static let worker = Worker()

    private static func key(_ art: CGImage, name: String, accent: UInt32) -> NSString { "\(FigureCutout.key(art, name: name))|\(accent)" as NSString }

    static func of(_ art: UIImage, name: String, accent: UInt32) async -> InkHeroArt? {
        guard let picture = art.cgImage else { return nil }
        let key = Self.key(picture, name: name, accent: accent)
        if let kept = cache.object(forKey: key) { return kept.value }
        return await worker.make(picture, accent: accent, key: key)
    }

    static func make(_ art: CGImage, accent: UInt32) -> InkHeroArt? {
        let context = CIContext(options: [.cacheIntermediates: false])
        func large(_ image: CGImage) -> CIImage {
            let scale = CIFilter.lanczosScaleTransform()
            scale.inputImage = CIImage(cgImage: image).clampedToExtent()
            scale.scale = 2
            let sharpen = CIFilter.unsharpMask()
            sharpen.inputImage = scale.outputImage
            sharpen.radius = 3
            sharpen.intensity = 0.45
            return (sharpen.outputImage ?? CIImage(cgImage: image)).cropped(to: CGRect(x: 0, y: 0, width: image.width * 2, height: image.height * 2))
        }
        func picture(_ image: CIImage) -> UIImage? { context.createCGImage(image, from: image.extent).map { UIImage(cgImage: $0) } }

        let flat = CIFilter.colorControls()
        flat.inputImage = CIImage(cgImage: art)
        flat.saturation = 0
        flat.contrast = 2.2
        // A dark picture is lifted and a bright one lowered until about half of it prints.
        let middle = CIFilter.areaAverage()
        middle.inputImage = CIImage(cgImage: art)
        middle.extent = CGRect(x: 0, y: 0, width: art.width, height: art.height)
        var mean = [UInt8](repeating: 128, count: 4)
        if let one = middle.outputImage { context.render(one, toBitmap: &mean, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()) }
        flat.brightness = 0.42 - (Float(mean[0]) * 0.3 + Float(mean[1]) * 0.59 + Float(mean[2]) * 0.11) / 255
        let clamp = CIFilter.colorClamp()
        clamp.inputImage = flat.outputImage
        let tones = CIFilter.falseColor()
        tones.inputImage = clamp.outputImage
        tones.color0 = CIColor(color: UIColor(Color(hex: InkStyle.ink)))
        tones.color1 = CIColor(color: UIColor(Color(hex: accent)))
        guard let sharp = picture(large(art)), let poster = tones.outputImage.flatMap({ picture($0.cropped(to: CGRect(x: 0, y: 0, width: art.width, height: art.height))) }) else { return nil }

        let gaze = ArtFocus.gaze(art), lifted = FigureCutout.lift(art, gaze: gaze)
        let mask = lifted?.mask
        let face = lifted?.face.flatMap { face in mask.map { CGPoint(x: face.midX / CGFloat($0.width), y: face.midY / CGFloat($0.height)) } }
        // A head that the picture cuts must not step out of the panel with a flat top; the tip of a horn or a spear may.
        let whole = mask.map { mask in (0..<mask.width).filter { mask[$0, 0] || mask[$0, 1] }.count * 9 < mask.width } ?? false
        var figure: UIImage?
        if let lifted {
            let front = CIImage(cgImage: lifted.figure).transformed(by: CGAffineTransform(scaleX: 2, y: 2), highQualityDownsample: true)
            let wide = CIFilter.morphologyMaximum()
            wide.inputImage = front
            wide.radius = 5
            let line = CIFilter.colorMatrix()
            line.inputImage = wide.outputImage
            line.rVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            line.gVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            line.bVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            let bounds = CGRect(x: 0, y: 0, width: art.width * 2, height: art.height * 2)
            figure = line.outputImage.flatMap { picture(front.composited(over: $0).cropped(to: bounds)) }
        }
        return InkHeroArt(sharp: sharp, figure: figure, whole: whole, poster: poster, head: face ?? gaze ?? CGPoint(x: 0.5, y: 0.3))
    }
}

/// Four corners of a cut, from the upper left round to the lower left.
struct InkQuad: Shape {
    var corners: [CGPoint]

    func path(in rect: CGRect) -> Path { Path { path in path.addLines(corners); path.closeSubpath() } }

    typealias Pair = AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData>
    var animatableData: AnimatablePair<Pair, Pair> {
        get { AnimatablePair(Pair(corners[0].animatableData, corners[1].animatableData), Pair(corners[2].animatableData, corners[3].animatableData)) }
        set {
            corners[0].animatableData = newValue.first.first
            corners[1].animatableData = newValue.first.second
            corners[2].animatableData = newValue.second.first
            corners[3].animatableData = newValue.second.second
        }
    }

    var bounds: CGRect {
        let x = corners.map(\.x), y = corners.map(\.y)
        return CGRect(x: x.min() ?? 0, y: y.min() ?? 0, width: (x.max() ?? 0) - (x.min() ?? 0), height: (y.max() ?? 0) - (y.min() ?? 0))
    }

    /// The room over the upper edge, between the sides carried on upward, where a figure may stand out of the cut.
    func above(by reach: CGFloat, over line: CGFloat = 0) -> InkQuad {
        func up(_ top: CGPoint, _ foot: CGPoint) -> CGPoint {
            let lean = (top.x - foot.x) / max(foot.y - top.y, 1)
            return CGPoint(x: top.x + lean * reach, y: top.y - reach)
        }
        return InkQuad(corners: [up(corners[0], corners[3]), up(corners[1], corners[2]), CGPoint(x: corners[1].x, y: corners[1].y + line), CGPoint(x: corners[0].x, y: corners[0].y + line)])
    }
}

/// The art in its cut with a hard shadow, the figure's head standing out over the upper edge, and the same picture going on in the
/// second cut as a print.
struct InkHero: View {
    /// The card, and the card as it is in a game when it is one there.
    let name: String
    var card: ZoneCard?
    var colors: [String] = []
    /// The printing a deck shows its commander in.
    var printing: CardArtSelection = .active
    let accent: UInt32
    let panel: InkQuad
    var second: InkQuad?
    /// The least width the picture covers, from the screen's left edge, when it goes on in a second cut.
    let width: CGFloat
    var saturation = 1.0
    /// How far the picture reaches above the cut's highest corner once its figure stands out there.
    var reach: CGFloat = 20
    /// The picture's top lies on the field's own edge, so even a head that the picture cuts may stand out.
    var bleeds = false
    /// The line of ink round the cut; the figure stands in front of it.
    var line: CGFloat = 0
    @State private var art: UIImage?
    @State private var made: InkHeroArt?
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        let out = made.map { $0.figure != nil && ($0.whole || bleeds) } ?? false, up: CGFloat = out ? reach : 0
        let frame = place(aspect: art.map { $0.size.width / max($0.size.height, 1) } ?? 1.37, head: made?.head ?? ArtFocus.head(art), up: up)
        ZStack(alignment: .topLeading) {
            if let second {
                second.fill(Color(hex: InkStyle.ink))
                if let made { shown(made.poster, frame.offsetBy(dx: 4, dy: 22)).clipShape(second).transition(.opacity) }
            }
            panel.fill(Color(hex: InkStyle.ink)).offset(x: 6, y: 7)
            Color.clear.overlay(alignment: .topLeading) { source.frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY) }
                .clipShape(panel)
            if let made {
                Group {
                    shown(made.sharp, frame).clipShape(panel)
                    if line > 0 { panel.stroke(Color(hex: InkStyle.ink), lineWidth: line) }
                    if out, let figure = made.figure { shown(figure, frame).clipShape(panel.above(by: 60, over: line)) }
                }
                .transition(.opacity)
            }
        }
        .saturation(saturation)
        .task(id: "\(art.map { "\(ObjectIdentifier($0).hashValue)" } ?? "")|\(accent)") {
            guard let art else { made = nil; return }
            let ready = await InkHeroArt.of(art, name: name, accent: accent)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { made = ready }
        }
        .onChange(of: name) { art = nil; made = nil }
    }

    @ViewBuilder private var source: some View {
        if let card {
            NativeCardArtworkView(card: card, variant: .inspection, contentMode: .fill, artOnly: true, settled: { art = $0 }) { _, _ in ArenaColorGlass(colors: ArenaCardFace.colors(card)) }
        } else {
            NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fill, artOnly: true, art: printing, settled: { art = $0 }) { _, _ in ArenaColorGlass(colors: colors) }
        }
    }

    private func shown(_ image: UIImage, _ frame: CGRect) -> some View {
        // An overlay, so a picture wider than the screen doesn't make the page wider.
        Color.clear.overlay(alignment: .topLeading) {
            Image(uiImage: image).resizable().interpolation(.high).frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY)
        }
    }

    /// The picture as large as the cut needs, the head in the cut's middle as far as the picture's edges allow.
    private func place(aspect: CGFloat, head: CGPoint?, up: CGFloat) -> CGRect {
        let cut = panel.bounds, left = second == nil ? cut.minX : min(cut.minX, 0), right = second == nil ? cut.maxX : max(width, cut.maxX), head = head ?? CGPoint(x: 0.5, y: 0.3)
        var height = max(cut.height + up, (right - left) / aspect)
        height *= FigureFit.nearer(head.x, art: height * aspect, left: left, right: right, middle: cut.midX)
        let wide = height * aspect
        // A figure that stands out over the edge starts at the picture's top; any other may come up until its head is in view.
        let rise = up > 0 ? 0 : min(height - cut.height, max(0, height * head.y - cut.height * 0.42))
        return CGRect(x: min(left, max(right - wide, cut.midX - wide * head.x)), y: cut.minY - up - rise, width: wide, height: height)
    }
}

// MARK: The end of a game

/// The winning card on the bright field, sinking into black where the numbers stand. A defeat is the same scene gone cold.
struct InkResultGround: View {
    let model: LookResultModel
    @Environment(\.inkTint) private var tint

    private var name: String { model.card?.card.name ?? model.figure }
    /// A card with the player's own picture shows all of it: its art box may hold nothing but lettering.
    private var own: Bool { model.card?.card.isToken != true && CustomCardArt.shared.revision(forName: name) != nil }
    private var field: UInt32 {
        switch model.outcome {
        case .victory: InkStyle.accent(tint)
        case .defeat: 0x34323E
        case .draw: 0x5A5662
        }
    }

    var body: some View {
        GeometryReader { proxy in
            if let aside = model.aside { sideways(proxy.size, aside) } else { upright(proxy.size) }
        }
    }

    /// The phone on its side: the bright field cut off where the words begin, the blade's line along the cut.
    private func sideways(_ size: CGSize, _ aside: LookResultModel.Aside) -> some View {
        let h = size.height, lean = h * 0.3, middle = aside.words.minX - 8, x = aside.spot.x, past: CGFloat = 20
        func line(_ y: CGFloat) -> CGFloat { middle + lean * (0.5 - y / h) }
        let half = InkQuad(corners: [CGPoint(x: -past, y: -past), CGPoint(x: line(-past), y: -past), CGPoint(x: line(h + past), y: h + past), CGPoint(x: -past, y: h + past)])
        let wide = min(x - 8, line(h * 0.1) - x - 34)
        let panel = InkQuad(corners: [CGPoint(x: x - wide * 0.86, y: h * 0.2), CGPoint(x: x + wide, y: h * 0.115), CGPoint(x: x + wide * 0.76, y: h * 0.9), CGPoint(x: x - wide, y: h * 0.965)])
        return ZStack(alignment: .topLeading) {
            Color(hex: InkStyle.ink)
            half.fill(Color(hex: field))
            Image("ink-burst").resizable().foregroundStyle(Color(hex: InkStyle.ink)).frame(width: h * 1.5, height: h * 1.5).position(x: x, y: h * 0.5).clipShape(half)
            Group {
                if own { whole.frame(height: h * 0.84).rotationEffect(.degrees(-4)).position(x: x, y: h * 0.52) } else { hero(panel, width: size.width).clipShape(half) }
            }
            .scaleEffect(model.landed ? 1 : 1.07)
            InkSlashDrawn(length: hypot(h, lean) + 90).rotationEffect(.radians(-Double(atan2(h, lean)))).position(x: middle, y: h / 2)
        }
        .frame(width: size.width, height: h)
        .clipped()
    }

    private var whole: some View {
        NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fit) { _, _ in Color.clear }
            .background(Color(hex: InkStyle.ink).offset(x: 6, y: 7)).saturation(model.outcome == .defeat ? 0.15 : 1)
    }

    private func hero(_ panel: InkQuad, width: CGFloat) -> some View {
        InkHero(name: name, card: model.card, accent: field, panel: panel, width: width, saturation: model.outcome == .defeat ? 0.15 : 1)
    }

    private func upright(_ size: CGSize) -> some View {
        let foot = size.height * 0.56
        return ZStack(alignment: .topLeading) {
            Color(hex: field)
            InkCap(above: size.height > 780 ? 54 : 24, width: size.width)
            Image("ink-burst").resizable().foregroundStyle(Color(hex: InkStyle.ink))
                .frame(width: size.width * 1.4, height: foot * 1.5).position(x: size.width * 0.5, y: foot * 0.86)
            Group {
                if own { whole.frame(height: foot * 0.74).rotationEffect(.degrees(-4)).position(x: size.width / 2, y: foot * 0.56) } else { hero(panel(size, foot: foot), width: size.width) }
            }
            .scaleEffect(model.landed ? 1 : 1.07)
            ground(size, foot: foot)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private func panel(_ size: CGSize, foot: CGFloat) -> InkQuad {
        InkQuad(corners: [CGPoint(x: size.width * 0.15, y: foot * 0.28), CGPoint(x: size.width * 0.87, y: foot * 0.195),
                         CGPoint(x: size.width * 0.815, y: foot * 1.02), CGPoint(x: size.width * 0.06, y: foot * 1.1)])
    }

    /// Torn at its upper edge, then black to the foot.
    private func ground(_ size: CGSize, foot: CGFloat) -> some View {
        VStack(spacing: -1) {
            Image("ink-sheet-edge").resizable().frame(width: size.width + 8, height: 80)
            Rectangle().frame(width: size.width + 8, height: size.height)
        }
        .foregroundStyle(Color(hex: InkStyle.ink))
        .modifier(InkClimb())
        .offset(x: -4, y: foot - 26)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// Painted in English, type in every other language; always bone in a line of ink.
struct InkResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome
    var scale: CGFloat = 1

    private var color: Color { Color(hex: outcome == .defeat ? InkStyle.coldInk : InkStyle.bone) }

    var body: some View {
        Group {
            if let name = InkTitles.painted(word) {
                let picture = Image(name).resizable()
                ZStack {
                    ForEach(0..<8, id: \.self) { step in
                        let angle = Double(step) * .pi / 4
                        picture.offset(x: 2.5 * cos(angle), y: 2.5 * sin(angle))
                    }
                    picture.offset(x: 4, y: 6)
                    picture.foregroundStyle(color)
                }
                .foregroundStyle(Color(hex: InkStyle.ink))
                .aspectRatio(outcome == .victory ? 1206.0 / 449 : outcome == .defeat ? 1206.0 / 396 : 990.0 / 181, contentMode: .fit)
                .frame(maxWidth: 370 * scale, maxHeight: 128 * scale)
            } else {
                Text(word.uppercased()).font(InkStyle.font(.display, 84 * scale)).lineLimit(1).minimumScaleFactor(0.4)
                    .foregroundStyle(color)
                    .shadow(color: Color(hex: InkStyle.ink), radius: 0, x: 4, y: 5)
                    .modifier(InkSkew()).modifier(InkClimb())
            }
        }
        .accessibilityElement().accessibilityLabel(word)
    }
}
