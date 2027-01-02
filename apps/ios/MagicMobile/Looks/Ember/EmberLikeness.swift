import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import SwiftUI
import UIKit
import Vision

/// A commander's art made ready to fill half a page: twice as many points and crisp, as light as its own darkness needs, its shadows in the
/// page's night and everything else in its own colours. Made once for each picture, off the main thread (docs/THEMES.md, Ember).
struct EmberLikeness {
    /// Whose night its shadows sink into: teal for you, plum for whoever stands against you.
    enum Night: String { case teal, plum
        var shadow: SIMD3<Float> { self == .teal ? SIMD3(0.01, 0.12, 0.20) : SIMD3(0.15, 0.02, 0.20) }
        /// The lightning's colour on that side.
        var lamp: SIMD3<Float> { self == .teal ? SIMD3(0.02, 0.58, 0.72) : SIMD3(0.92, 0.10, 0.48) }
    }

    /// The whole art. Its edges are soft, so that it goes over into `ground` without a seam.
    let art: UIImage
    /// Small and blurred, its edge colours carried on past the art: `reach` of the art's size on each side.
    let ground: UIImage
    static let reach = CGSize(width: 0.5, height: 0.9)
    /// Its figure alone, and where that lies in the art. Nil where the art gives no whole one.
    let figure: (image: UIImage, place: CGRect)?
    /// What stands behind it: its thick ink line and its hard shadow, as a comic's figure has them, and where that lies.
    var back: (image: UIImage, place: CGRect)?
    let sitter: EmberSitter
    /// False for the plain art that stands in for it.
    var made = true

    private final class Box { let value: EmberLikeness; init(_ value: EmberLikeness) { self.value = value } }
    private static let cache: NSCache<NSString, Box> = { let cache = NSCache<NSString, Box>(); cache.countLimit = 4; return cache }()
    private static func key(_ art: CGImage, _ name: String, _ night: Night) -> NSString { "\(FigureCutout.key(art, name: name))|\(night.rawValue)" as NSString }

    private actor Worker {
        private nonisolated let queue = ArtQueue.make("ember.likeness")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }
        func make(_ art: CGImage, gaze: CGPoint?, night: Night, key: NSString) -> EmberLikeness? {
            if let kept = cache.object(forKey: key) { return kept.value }
            if let stored = EmberLikenessStore.read(key as String) { cache.setObject(Box(stored), forKey: key); return stored }
            guard !Task.isCancelled, let made = autoreleasepool(invoking: { EmberLikeness.make(art, gaze: gaze, night: night) }) else { return nil }
            cache.setObject(Box(made), forKey: key)
            EmberLikenessStore.write(made, key as String)
            return made
        }
    }
    private static let worker = Worker()

    static func kept(_ art: UIImage, name: String, night: Night) -> EmberLikeness? { art.cgImage.flatMap { cache.object(forKey: key($0, name, night))?.value } }
    static func of(_ art: UIImage, name: String, night: Night) async -> EmberLikeness? {
        guard let picture = art.cgImage else { return nil }
        return await worker.make(picture, gaze: ArtFocus.head(art), night: night, key: key(picture, name, night))
    }

    /// Made while the game still loads, for the page's first frame; let go again when the page closes.
    @MainActor static var ahead: [String: EmberLikeness] = [:]
    @MainActor static func ahead(_ name: String, _ night: Night) -> EmberLikeness? { ahead["\(name)|\(night.rawValue)"] }
    @MainActor static func keep(_ made: EmberLikeness, _ name: String, _ night: Night) { ahead["\(name)|\(night.rawValue)"] = made }

    /// The art as it is, where there was no time to make more of it: nothing but its colours carried on past its edges.
    static func plain(_ art: UIImage) -> EmberLikeness {
        let small = CGSize(width: 40, height: 29), wide = CGSize(width: small.width * (1 + 2 * reach.width), height: small.height * (1 + 2 * reach.height))
        let form = UIGraphicsImageRendererFormat(); form.scale = 1; form.opaque = true
        let ground = UIGraphicsImageRenderer(size: wide, format: form).image { _ in
            art.draw(in: CGRect(origin: .zero, size: wide))
            art.draw(in: CGRect(x: small.width * reach.width, y: small.height * reach.height, width: small.width, height: small.height))
        }
        let size = art.cgImage.map { CGSize(width: $0.width, height: $0.height) } ?? art.size
        let head = ArtFocus.head(art).map { CGRect(x: $0.x - 0.08, y: $0.y - 0.13, width: 0.16, height: 0.27).intersection(CGRect(x: 0, y: 0, width: 1, height: 1)) }
        return EmberLikeness(art: art.cgImage.flatMap(soft).map(UIImage.init(cgImage:)) ?? art, ground: ground, figure: nil, sitter: EmberSitter(size: size, head: head), made: false)
    }

    // MARK: Making it

    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func make(_ art: CGImage, gaze: CGPoint?, night: Night) -> EmberLikeness? {
        let faces = faces(art), main = FigureFit.face(faces, gaze: gaze ?? ArtFocus.gaze(art)), places = main == nil ? beast(art) : [], gaze = main == nil ? places.first ?? gaze ?? ArtFocus.gaze(art) : gaze
        // A face has hair or a crown over it and a chin under it; where there is none the eye's spot gets the room of a
        // beast's whole head.
        let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
        func beastHead(_ at: CGPoint) -> CGRect { CGRect(x: at.x - 0.1, y: at.y - 0.13, width: 0.2, height: 0.27).intersection(whole) }
        let head = main.map { $0.insetBy(dx: -$0.width * 0.16, dy: -$0.height * 0.3).offsetBy(dx: 0, dy: -$0.height * 0.17).intersection(whole) }
            ?? gaze.map(beastHead)
        guard var paint = EmberPaint(art) else { return nil }
        // The print's grain goes before any light is added: it would grow with it.
        paint.calm()
        paint.light(head: head ?? EmberSitter.guess, faces: faces, night: night.shadow)
        if let head { paint.key(head) }
        guard let graded = paint.picture() else { return nil }

        let double = min(2, 1400 / CGFloat(max(art.width, 1))), size = CGSize(width: (CGFloat(art.width) * double).rounded(), height: (CGFloat(art.height) * double).rounded()), all = CGRect(origin: .zero, size: size)
        // Mitchell's curve: no bright line beside a dark one, as a sharper one leaves.
        func larger(_ image: CGImage) -> CIImage {
            let scaled = CIFilter.bicubicScaleTransform(); scaled.inputImage = CIImage(cgImage: image).clampedToExtent(); scaled.scale = Float(double); scaled.aspectRatio = 1; scaled.parameterB = 0.2; scaled.parameterC = 0.4
            return (scaled.outputImage ?? CIImage(cgImage: image)).cropped(to: all)
        }
        let large = larger(graded)
        guard let plain = context.createCGImage(large, from: all) else { return nil }
        let lifted = FigureCutout.lift(plain, gaze: gaze), standing = lifted.flatMap { EmberStanding.make(plain, gaze: gaze, plain: true, lifted: $0) }
        // The ground sinks behind the figure: as the cut-out has it, else about the head and what is under it. Where nobody is sure of the
        // head all stays as it is. The figure's outer edge takes the lightning's light; without a cut-out there is no edge one could trust.
        let sharp: CGImage
        if let lifted, standing != nil, let far = paint.behind(night.lamp, 1).picture() {
            let figure = CIImage(cgImage: lifted.figure)
            sharp = rim(before(large, larger(far), figure, double, all), figure, night, double, all) ?? plain
        } else if let head, places.count < 2, let far = paint.behind(night.lamp, 0.9, but: paint.body(head)).picture() {
            sharp = context.createCGImage(larger(far), from: all) ?? plain
        } else { sharp = plain }

        // What goes on past the art, at a tenth of its size.
        let small = CIImage(cgImage: sharp).transformed(by: CGAffineTransform(scaleX: 0.1, y: 0.1)), little = CGRect(x: 0, y: 0, width: (size.width * 0.1).rounded(.down), height: (size.height * 0.1).rounded(.down))
        let blur = CIFilter.gaussianBlur(); blur.inputImage = small.cropped(to: little.insetBy(dx: 1, dy: 1)).clampedToExtent(); blur.radius = 5
        let wide = CGRect(x: -little.width * reach.width, y: -little.height * reach.height, width: little.width * (1 + 2 * reach.width), height: little.height * (1 + 2 * reach.height))
        guard let ground = blur.outputImage.flatMap({ context.createCGImage($0, from: wide.integral) }) else { return nil }

        let sitter = EmberSitter(size: CGSize(width: art.width, height: art.height), head: head, others: faces.filter { $0 != main }.map { $0.insetBy(dx: 0, dy: -$0.height * 0.15).offsetBy(dx: 0, dy: -$0.height * 0.1) }, maybe: places.dropFirst().map(beastHead), mass: main == nil ? standing?.place : nil,
                                  free: standing?.place, cutLeft: standing?.stance.left ?? false, cutRight: standing?.stance.right ?? false)
        // The figure ends as softly as the art does: a wing that reaches the art's edge would stop in a straight line.
        let gentle = soft(sharp) ?? sharp
        let figure = standing.map { (image: UIImage(cgImage: cut(gentle, $0) ?? $0.image.cgImage ?? gentle), place: $0.place) }
        return EmberLikeness(art: UIImage(cgImage: gentle), ground: UIImage(cgImage: ground), figure: figure, back: figure.flatMap { back($0.image, $0.place, night) }, sitter: sitter)
    }

    /// The figure in its own light before the ground in the page's.
    private static func before(_ near: CIImage, _ far: CIImage, _ shape: CIImage, _ double: CGFloat, _ all: CGRect) -> CIImage {
        let soft = CIFilter.gaussianBlur(); soft.inputImage = shape.cropped(to: all).clampedToExtent(); soft.radius = Float(1.1 * double)
        // Only from the outline inwards: a strip of the old ground round the figure would shine.
        let tight = CIFilter.colorMatrix(); tight.inputImage = soft.outputImage; tight.aVector = CIVector(x: 0, y: 0, z: 0, w: 2.4); tight.biasVector = CIVector(x: 0, y: 0, z: 0, w: -1.4)
        let clamp = CIFilter.colorClamp(); clamp.inputImage = tight.outputImage
        let blend = CIFilter.blendWithAlphaMask(); blend.inputImage = near; blend.backgroundImage = far; blend.maskImage = clamp.outputImage?.cropped(to: all)
        return blend.outputImage?.cropped(to: all) ?? near
    }

    /// The figure's own outline, thick and dark, over a hard shadow that falls away from the cut. Half the figure's points are enough for it.
    private static func back(_ figure: UIImage, _ place: CGRect, _ night: Night) -> (image: UIImage, place: CGRect)? {
        guard let shape = figure.cgImage else { return nil }
        let size = CGSize(width: CGFloat(shape.width) / 2, height: CGFloat(shape.height) / 2), full = size.width / place.width, line = full * 0.0062, pad = full * 0.045
        let box = CGSize(width: size.width + 2 * pad, height: size.height + 2 * pad), format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false; format.preferredRange = .standard
        func flat(_ color: UInt32) -> UIImage { UIGraphicsImageRenderer(size: size, format: format).image { _ in
            figure.draw(in: CGRect(origin: .zero, size: size)); UIColor(cgColor: EmberStyle.cg(color)).setFill(); UIRectFillUsingBlendMode(CGRect(origin: .zero, size: size), .sourceIn)
        } }
        let ink = flat(EmberStyle.ink), fall = flat(night == .teal ? 0x04304E : 0x4A0640), way: CGFloat = night == .teal ? 1 : -1
        let made = UIGraphicsImageRenderer(size: box, format: format).image { _ in
            for step in [1, 0.66, 0.33] as [CGFloat] { fall.draw(at: CGPoint(x: pad - way * pad * 0.62 * step, y: pad + pad * 0.5 * step)) }
            for turn in 0..<14 { let a = CGFloat(turn) / 14 * 2 * .pi; ink.draw(at: CGPoint(x: pad + cos(a) * line, y: pad + sin(a) * line)) }
        }
        let over = CGSize(width: pad / size.width * place.width, height: pad / size.height * place.height)
        return (made, place.insetBy(dx: -over.width, dy: -over.height))
    }

    /// The figure once more out of the picture that has its edge lit.
    private static func cut(_ picture: CGImage, _ standing: EmberStanding) -> CGImage? {
        guard let shape = standing.image.cgImage else { return nil }
        let size = CGSize(width: shape.width, height: shape.height), format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false; format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let full = CGSize(width: size.width / standing.place.width, height: size.height / standing.place.height)
            UIImage(cgImage: picture).draw(in: CGRect(x: -standing.place.minX * full.width, y: -standing.place.minY * full.height, width: full.width, height: full.height))
            UIImage(cgImage: shape).draw(in: CGRect(origin: .zero, size: size), blendMode: .destinationIn, alpha: 1)
        }.cgImage
    }

    /// A narrow soft line of the lightning's colour inside the figure's outline where that turns to the light: from the upper right on you,
    /// from the lower left on them.
    private static func rim(_ picture: CIImage, _ figure: CIImage, _ night: Night, _ double: CGFloat, _ all: CGRect) -> CGImage? {
        let way: CGFloat = night == .teal ? 1 : -1, step = 2.6 * double
        func alpha(_ image: CIImage) -> CIImage { let m = CIFilter.colorMatrix(); m.inputImage = image; let a = CIVector(x: 0, y: 0, z: 0, w: 1); m.rVector = a; m.gVector = a; m.bVector = a; m.aVector = CIVector(x: 0, y: 0, z: 0, w: 0); m.biasVector = CIVector(x: 0, y: 0, z: 0, w: 1); return m.outputImage ?? image }
        func smooth(_ image: CIImage, _ radius: CGFloat) -> CIImage { let b = CIFilter.gaussianBlur(); b.inputImage = image.clampedToExtent(); b.radius = Float(radius); return b.outputImage ?? image }
        let shape = alpha(figure.cropped(to: all)), calm = smooth(shape, 1.2 * double)
        // Inside the figure, where the figure moved away from the light no longer covers.
        let edge = CIFilter.subtractBlendMode(); edge.backgroundImage = calm; edge.inputImage = smooth(shape, 1.8 * double).transformed(by: CGAffineTransform(translationX: -step * way * 0.7, y: -step * way))
        let inside = CIFilter.multiplyBlendMode(); inside.inputImage = edge.outputImage; inside.backgroundImage = shape
        let strong = CIFilter.colorMatrix(); strong.inputImage = inside.outputImage; let row = CIVector(x: 1.25, y: 0, z: 0, w: 0); strong.rVector = row; strong.gVector = row; strong.bVector = row
        let clamp = CIFilter.colorClamp(); clamp.inputImage = strong.outputImage; clamp.maxComponents = CIVector(x: 0.85, y: 0.85, z: 0.85, w: 1)
        let color = night == .teal ? CIColor(red: 0.35, green: 0.92, blue: 0.97) : CIColor(red: 1, green: 0.34, blue: 0.64)
        let blend = CIFilter.blendWithMask(); blend.inputImage = CIImage(color: color).cropped(to: all); blend.backgroundImage = picture; blend.maskImage = clamp.outputImage?.cropped(to: all)
        return blend.outputImage.flatMap { context.createCGImage($0, from: all) }
    }

    /// Where the head of something without a face may be: where the eye goes, the surest place first.
    private static func beast(_ art: CGImage) -> [CGPoint] {
        #if targetEnvironment(simulator)
        return []
        #else
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        guard (try? VNImageRequestHandler(cgImage: art).perform([request])) != nil, let buffer = request.results?.first?.pixelBuffer,
              CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float else { return [] }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: Float.self) else { return [] }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer) / 4
        return EmberSitter.peaks((0..<width * height).map { base[$0 / width * row + $0 % width] }, width: width, height: height)
        #endif
    }

    /// Every face Vision sees, in shares from the upper left.
    private static func faces(_ art: CGImage) -> [CGRect] {
        let request = VNDetectFaceRectanglesRequest()
        ArtFocus.onTheSimulator(request)
        try? VNImageRequestHandler(cgImage: art).perform([request])
        return (request.results ?? []).map { CGRect(x: $0.boundingBox.minX, y: 1 - $0.boundingBox.maxY, width: $0.boundingBox.width, height: $0.boundingBox.height) }
    }

    /// Clear at its very edge, whole a fourteenth of its height further in.
    private static func soft(_ art: CGImage) -> CGImage? {
        let size = CGSize(width: art.width, height: art.height), format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false; format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let cg = renderer.cgContext, in_ = size.height / 14
            UIImage(cgImage: art).draw(at: .zero)
            cg.setBlendMode(.destinationOut)
            guard let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor.black.cgColor, UIColor.black.withAlphaComponent(0.5).cgColor, UIColor.black.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 0.4, 1]) else { return }
            for (from, to) in [(CGPoint.zero, CGPoint(x: 0, y: in_)), (CGPoint(x: 0, y: size.height), CGPoint(x: 0, y: size.height - in_)), (.zero, CGPoint(x: in_, y: 0)), (CGPoint(x: size.width, y: 0), CGPoint(x: size.width - in_, y: 0))] {
                cg.drawLinearGradient(fade, start: from, end: to, options: [])
            }
        }.cgImage
    }
}

/// A picture as numbers, for the two things that must happen to it at its own size: its grain goes, its light comes.
struct EmberPaint {
    private let width: Int, height: Int
    private var red: [Float], green: [Float], blue: [Float]

    init?(_ art: CGImage) {
        width = art.width; height = art.height
        guard width > 8, height > 8 else { return nil }
        let bytes = FigureCutout.pixels(art, width: width, height: height), count = width * height
        red = (0..<count).map { Float(bytes[$0 * 4]) / 255 }; green = (0..<count).map { Float(bytes[$0 * 4 + 1]) / 255 }; blue = (0..<count).map { Float(bytes[$0 * 4 + 2]) / 255 }
    }

    private var shade: [Float] { red.indices.map { 0.30 * red[$0] + 0.59 * green[$0] + 0.11 * blue[$0] } }

    /// A guided filter, led by the picture's own light: flat places lose their grain, an edge stays where it is and gets no line beside it.
    /// Only part of it: more, and hair and skin turn to wax.
    mutating func calm(_ much: Float = 0.35) {
        guard much > 0 else { return }
        let lead = shade, reach = 2, grain: Float = 0.0009, mean = box(lead, reach), square = box(lead.map { $0 * $0 }, reach)
        let spread = mean.indices.map { max(0, square[$0] - mean[$0] * mean[$0]) }
        func led(_ channel: [Float]) -> [Float] {
            let own = box(channel, reach), both = box(channel.indices.map { channel[$0] * lead[$0] }, reach)
            let slope = own.indices.map { (both[$0] - mean[$0] * own[$0]) / (spread[$0] + grain) }, rest = own.indices.map { own[$0] - slope[$0] * mean[$0] }
            let a = box(slope, reach), b = box(rest, reach)
            return channel.indices.map { channel[$0] + (min(1, max(0, a[$0] * lead[$0] + b[$0])) - channel[$0]) * much }
        }
        red = led(red); green = led(green); blue = led(blue)
    }

    /// Where nobody could cut the figure out: about where its head, its shoulders and what is under them must be, less what has the colour of
    /// the ground beside the head.
    func body(_ head: CGRect) -> [Float] {
        let w = Float(width), h = Float(height), x0 = Float(head.midX) * w, y0 = Float(head.midY) * h, wide = Float(head.width) * w / 2, tall = Float(head.height) * h / 2
        func smooth(_ x: Float) -> Float { let x = min(1, max(0, x)); return x * x * (3 - 2 * x) }
        // The light ground beside and over the head, each place by itself: the mean of a sky and somebody's hair is neither.
        var grounds: [SIMD3<Float>] = []
        for (dx, dy) in [(-1.5, -0.5), (1.5, -0.5), (-1.25, -1), (1.25, -1), (-0.6, -1.5), (0.6, -1.5), (-1.8, 0), (1.8, 0)] as [(Float, Float)] {
            let cx = Int(x0 + dx * wide), cy = Int(y0 + dy * tall); var sum = SIMD3<Float>(repeating: 0), count: Float = 0
            for y in cy - 3...cy + 3 { for x in cx - 3...cx + 3 where x >= 0 && y >= 0 && x < width && y < height { let i = y * width + x; sum += SIMD3(red[i], green[i], blue[i]); count += 1 } }
            let mean = sum / max(count, 1)
            if count > 0, 0.30 * mean.x + 0.59 * mean.y + 0.11 * mean.z > 0.34 { grounds.append(mean) }
        }
        var out = [Float](repeating: 0, count: width * height)
        for y in 0..<height { for x in 0..<width {
            let i = y * width + x, dx = (Float(x) - x0) / wide, dy = (Float(y) - y0) / tall, from = (dx * dx + dy * dy).squareRoot()
            let core = max(smooth((0.98 - from) / 0.3), smooth((0.62 - abs(dx)) / 0.25) * smooth((dy - 0.2) / 0.3) * smooth((2.4 - dy) / 0.6))
            // Skin may have the sky's own colour: face, neck and breast stay whatever they look like. Round them a bell from the chin down.
            let half = dy < 0.5 ? 1.25 : 1.25 + 2.1 * smooth((dy - 0.5) / 1.3) + 0.12 * max(0, dy - 1.8), side = smooth((half - abs(dx)) / 0.7), up = smooth((dy + 1.45) / 0.35)
            var other: Float = 1
            if core < 1, side * up > 0 { for ground in grounds { let c = SIMD3(red[i], green[i], blue[i]) - ground; other = min(other, smooth(((c * c).sum().squareRoot() - 0.10) / 0.14)) } }
            // Well inside that bell a pale dress may look like the sky too.
            let inner = smooth((half * 0.62 - abs(dx)) / 0.5) * smooth((dy - 0.5) / 0.5) * 0.85
            out[i] = max(core, side * up * max(other, inner))
        } }
        return box(box(out, 2), 2)
    }

    /// What lies behind the figure: where it is light it sinks, and leans to the colour of the lightning on that side.
    func behind(_ lamp: SIMD3<Float>, _ strength: Float, but near: [Float]? = nil) -> EmberPaint {
        var out = self
        let own = 0.30 * lamp.x + 0.59 * lamp.y + 0.11 * lamp.z, knee: Float = 0.28
        for i in red.indices {
            let here = strength * (1 - (near?[i] ?? 0))
            guard here > 0.004 else { continue }
            let c = SIMD3(red[i], green[i], blue[i]), old = max(0.002, 0.30 * c.x + 0.59 * c.y + 0.11 * c.z)
            let new = old < knee ? old : knee + 0.24 * (old - knee), much = 0.3 + 0.55 * min(1, old / 0.5)
            let made = (c * (new / old) * (1 - much) + lamp * (new / own) * much).clamped(lowerBound: SIMD3(repeating: 0), upperBound: SIMD3(repeating: 0.97))
            let mixed = c + (made - c) * here
            out.red[i] = mixed.x; out.green[i] = mixed.y; out.blue[i] = mixed.z
        }
        return out
    }

    /// The mean of the square round every point.
    private func box(_ map: [Float], _ reach: Int) -> [Float] {
        var across = [Float](repeating: 0, count: map.count), out = across
        map.withUnsafeBufferPointer { map in across.withUnsafeMutableBufferPointer { across in
            for y in 0..<height {
                let row = y * width; var sum: Float = 0
                for x in 0..<min(reach, width) { sum += map[row + x] }
                for x in 0..<width {
                    if x + reach < width { sum += map[row + x + reach] }
                    if x - reach - 1 >= 0 { sum -= map[row + x - reach - 1] }
                    across[row + x] = sum / Float(min(width - 1, x + reach) - max(0, x - reach) + 1)
                }
            }
        } }
        var sums = [Float](repeating: 0, count: width)
        across.withUnsafeBufferPointer { across in out.withUnsafeMutableBufferPointer { out in
            for y in 0..<min(reach, height) { for x in 0..<width { sums[x] += across[y * width + x] } }
            for y in 0..<height {
                let on = y + reach < height ? y + reach : nil, off = y - reach - 1 >= 0 ? y - reach - 1 : nil, count = Float(min(height - 1, y + reach) - max(0, y - reach) + 1)
                for x in 0..<width {
                    if let on { sums[x] += across[on * width + x] }
                    if let off { sums[x] -= across[off * width + x] }
                    out[y * width + x] = sums[x] / count
                }
            }
        } }
        return out
    }

    /// Measures how light the art is round its head, and lifts that to where every commander reads at a glance.
    mutating func light(head: CGRect, faces: [CGRect] = [], night: SIMD3<Float>) {
        // The head, and the shoulders and chest under it.
        let near = CGRect(x: head.midX - 0.2, y: head.minY - 0.05, width: 0.4, height: head.height + 0.4), shade = shade
        var lights: [Float] = [], own: [Float] = []
        for y in stride(from: max(0, Int(near.minY * CGFloat(height))), to: min(height, Int(near.maxY * CGFloat(height))), by: 6) {
            for x in stride(from: max(0, Int(near.minX * CGFloat(width))), to: min(width, Int(near.maxX * CGFloat(width))), by: 6) {
                lights.append(shade[y * width + x])
                if head.contains(CGPoint(x: CGFloat(x) / CGFloat(width), y: CGFloat(y) / CGFloat(height))) { own.append(shade[y * width + x]) }
            }
        }
        guard !lights.isEmpty else { return }
        for face in faces { dim(face, shade) }
        lights.sort()
        // A picture that lies under a haze has no dark at all: its darkest tone becomes dark first.
        let haze = min(0.16, lights[lights.count * 4 / 100] * 0.9), clear = lights.map { max(0, $0 - haze) / (1 - haze) }
        let top = max(0.25, clear[min(clear.count - 1, clear.count * 97 / 100)]), gain = min(1.8, max(1, 0.95 / top))
        func need(_ mean: Float, _ wish: Float) -> Float { log(wish) / log(min(0.9, max(0.03, mean * gain))) }
        // A head that is light enough already keeps its shading, however dark the cloak under it.
        let face = own.isEmpty ? 0 : own.reduce(0) { $0 + max(0, $1 - haze) / (1 - haze) } / Float(own.count)
        let power = min(1.15, max(0.6, need(clear.reduce(0, +) / Float(clear.count), 0.42), own.isEmpty ? 0 : need(face, 0.46)))
        // A pale face in black hair has a dark mean: its skin decides then, or it burns out.
        own.sort()
        let skin = own.isEmpty ? 0 : min(0.9, max(0.03, max(0, own[own.count * 82 / 100] - haze) / (1 - haze) * gain)), held = own.isEmpty ? power : min(1.4, max(power, log(0.67) / log(skin)))
        for i in red.indices {
            let out = Self.grade(SIMD3(red[i], green[i], blue[i]), haze: haze, gain: gain, power: held, night: night)
            red[i] = out.x; green[i] = out.y; blue[i] = out.z
        }
    }

    /// A lamp on the face: the head stands a step lighter than all the rest, the arms and the cloak far from it a step darker.
    mutating func key(_ head: CGRect) {
        let w = Float(width), h = Float(height), x0 = Float(head.midX) * w, y0 = Float(head.midY) * h, wide = max(1, Float(head.width) * w), tall = max(1, Float(head.height) * h)
        // A head that is light already gets less of it, or its skin burns out.
        var own: [Float] = []
        for y in stride(from: max(0, Int(head.minY * CGFloat(height))), to: min(height, Int(head.maxY * CGFloat(height))), by: 4) { for x in stride(from: max(0, Int(head.minX * CGFloat(width))), to: min(width, Int(head.maxX * CGFloat(width))), by: 4) {
            let i = y * width + x; own.append(0.30 * red[i] + 0.59 * green[i] + 0.11 * blue[i])
        } }
        own.sort()
        let skin = own.isEmpty ? 0.6 : max(0.05, own[own.count * 82 / 100]), more = min(0.36, max(0, 0.72 / skin - 1))
        for y in 0..<height { for x in 0..<width {
            let i = y * width + x, dx = (Float(x) - x0) / wide, dy = (Float(y) - y0) / tall, from = (dx * dx + dy * dy * 0.8).squareRoot()
            let near = max(0, 1 - from / 1.3), lift = 1 + more * near * near * (3 - 2 * near) - 0.2 * min(1, max(0, (from - 1.6) / 2.4))
            func lit(_ c: Float) -> Float { let c = c * lift; return c < 0.72 ? c : 0.72 + 0.25 * (1 - exp(-(c - 0.72) / 0.25)) }
            red[i] = lit(red[i]); green[i] = lit(green[i]); blue[i] = lit(blue[i])
        } }
    }

    /// An eye's white, or a glint on a pupil, is a small light spot in a dark place: lifted with the rest it would glow. It goes down towards
    /// what is round it, in the band of the face where eyes are.
    private mutating func dim(_ face: CGRect, _ shade: [Float]) {
        let w = CGFloat(width), h = CGFloat(height), wide = face.width * w, reach = max(2, Int(wide * 0.075)), around = box(shade, reach)
        let band = CGRect(x: (face.minX + face.width * 0.06) * w, y: (face.minY + face.height * 0.16) * h, width: wide * 0.88, height: face.height * h * 0.4)
        for y in max(0, Int(band.minY))..<max(0, min(height, Int(band.maxY))) { for x in max(0, Int(band.minX))..<max(0, min(width, Int(band.maxX))) {
            let i = y * width + x, most = around[i] * 0.97
            guard shade[i] > most, around[i] < 0.7 else { continue }
            // Nothing ends at the band's edge.
            let edge = Float(min(1, min(CGFloat(y) - band.minY, band.maxY - CGFloat(y)) / (band.height * 0.2)))
            let down = 1 - max(0, edge) * (1 - (most + (shade[i] - most) * 0.15) / shade[i])
            red[i] *= down; green[i] *= down; blue[i] *= down
        } }
    }

    /// More light with a soft shoulder: nothing ever reaches white, nothing falls to black, and what is dark leans to the night's colour.
    static func grade(_ c: SIMD3<Float>, haze: Float = 0, gain: Float, power: Float, night: SIMD3<Float>) -> SIMD3<Float> {
        let old = max(0.004, 0.30 * c.x + 0.59 * c.y + 0.11 * c.z), raised = pow(min(1.4, max(0.002, old - haze * (1 - old)) / (1 - haze) * gain), power), lifted = raised + 0.7 * raised * max(0, 1 - raised) * (2 * raised - 1), knee: Float = 0.58, room: Float = 0.36
        let new = lifted < knee ? lifted : knee + room * (1 - exp(-(lifted - knee) / room))
        var out = SIMD3(repeating: new) + (c * (new / old) - new) * (1 + 0.6 * (1 - abs(2 * new - 1)))
        let most = out.max()
        if most > 0.97 { out = SIMD3(repeating: new) + (out - new) * ((0.97 - new) / max(most - new, 0.001)) }
        out = out.clamped(lowerBound: SIMD3(repeating: 0), upperBound: SIMD3(repeating: 1))
        let dark = pow(max(0, 1 - new / 0.45), 1.5)
        out = out * (1 - 0.3 * dark) + (night + out * 0.6) * 0.3 * dark
        // The floor: a deep tone of that colour, never black.
        let floor = night * 0.22
        return floor + out * (SIMD3(repeating: 1) - floor)
    }

    func picture() -> CGImage? {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for i in red.indices { bytes[i * 4] = UInt8(red[i] * 255 + 0.5); bytes[i * 4 + 1] = UInt8(green[i] * 255 + 0.5); bytes[i * 4 + 2] = UInt8(blue[i] * 255 + 0.5) }
        return CGDataProvider(data: Data(bytes) as CFData).flatMap {
            CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
    }
}

/// Finished likenesses on disk, so that a commander met again is there at once. The system may clear them; the oldest go first.
private enum EmberLikenessStore {
    private struct Sheet: Codable {
        var size: CGSize, head: CGRect?, others: [CGRect], maybe: [CGRect], mass: CGRect?, free: CGRect?, cutLeft: Bool, cutRight: Bool, figure: CGRect?, back: CGRect?
    }
    /// Raise it whenever `make` draws something else.
    private static let version = 1, most = 24
    private static let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ember-likeness-\(version)", isDirectory: true)
    private static func place(_ key: String) -> URL {
        // FNV-1a: the same name in every run.
        let hash = key.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        return folder.appendingPathComponent(String(hash, radix: 36), isDirectory: true)
    }

    static func read(_ key: String) -> EmberLikeness? {
        let place = place(key)
        func image(_ name: String) -> UIImage? { UIImage(contentsOfFile: place.appendingPathComponent(name + ".heic").path)?.preparingForDisplay() }
        guard let data = try? Data(contentsOf: place.appendingPathComponent("sheet.json")), let sheet = try? JSONDecoder().decode(Sheet.self, from: data) else { return nil }
        let sitter = EmberSitter(size: sheet.size, head: sheet.head, others: sheet.others, maybe: sheet.maybe, mass: sheet.mass, free: sheet.free, cutLeft: sheet.cutLeft, cutRight: sheet.cutRight)
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: place.path)
        if let at = sheet.figure {
            guard let figure = image("figure") else { return nil }
            return EmberLikeness(art: figure, ground: figure, figure: (figure, at), back: sheet.back.flatMap { at in image("back").map { ($0, at) } }, sitter: sitter)
        }
        guard let art = image("art"), let ground = image("ground") else { return nil }
        return EmberLikeness(art: art, ground: ground, figure: nil, sitter: sitter)
    }

    /// A page that stands a cut-out needs its art no more.
    static func write(_ made: EmberLikeness, _ key: String) {
        let files = FileManager.default, place = place(key), s = made.sitter
        let sheet = Sheet(size: s.size, head: s.head, others: s.others, maybe: s.maybe, mass: s.mass, free: s.free, cutLeft: s.cutLeft, cutRight: s.cutRight, figure: made.figure?.place, back: made.back?.place)
        Task.detached(priority: .utility) {
            try? files.createDirectory(at: place, withIntermediateDirectories: true)
            let all = made.figure.map { [("figure", $0.image)] + (made.back.map { [("back", $0.image)] } ?? []) } ?? [("art", made.art), ("ground", made.ground)]
            for (name, image) in all {
                guard let picture = image.cgImage, let to = CGImageDestinationCreateWithURL(place.appendingPathComponent(name + ".heic") as CFURL, "public.heic" as CFString, 1, nil) else { return }
                CGImageDestinationAddImage(to, picture, [kCGImageDestinationLossyCompressionQuality: 0.86] as CFDictionary)
                guard CGImageDestinationFinalize(to) else { return }
            }
            // Last, so that half a likeness is none.
            try? JSONEncoder().encode(sheet).write(to: place.appendingPathComponent("sheet.json"), options: .atomic)
            let old = ((try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
                .map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }.sorted { $0.1 > $1.1 }
            for (url, _) in old.dropFirst(most) { try? files.removeItem(at: url) }
        }
    }
}
