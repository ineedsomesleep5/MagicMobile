import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit
import Vision

/// A commander's art made ready to fill half a page: twice as many points and crisp, as light as its own darkness needs, its shadows in the
/// page's night and everything else in its own colours. Made once for each picture, off the main thread (docs/THEMES.md, Ember).
struct EmberLikeness {
    /// Whose night its shadows sink into: teal for you, plum for whoever stands against you.
    enum Night: String { case teal, plum
        var shadow: SIMD3<Float> { self == .teal ? SIMD3(0.01, 0.12, 0.20) : SIMD3(0.15, 0.02, 0.20) }
    }

    /// The whole art. Its edges are soft, so that it goes over into `ground` without a seam.
    let art: UIImage
    /// Small and blurred, its edge colours carried on past the art: `reach` of the art's size on each side.
    let ground: UIImage
    static let reach = CGSize(width: 0.5, height: 0.9)
    /// Its figure alone, and where that lies in the art. Nil where the art gives no whole one.
    let figure: (image: UIImage, place: CGRect)?
    let sitter: EmberSitter

    private final class Box { let value: EmberLikeness; init(_ value: EmberLikeness) { self.value = value } }
    private static let cache: NSCache<NSString, Box> = { let cache = NSCache<NSString, Box>(); cache.countLimit = 4; return cache }()
    private static func key(_ art: CGImage, _ name: String, _ night: Night) -> NSString { "\(FigureCutout.key(art, name: name))|\(night.rawValue)" as NSString }

    private actor Worker {
        private nonisolated let queue = ArtQueue.make("ember.likeness")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }
        func make(_ art: CGImage, gaze: CGPoint?, night: Night, key: NSString) -> EmberLikeness? {
            if let kept = cache.object(forKey: key) { return kept.value }
            guard !Task.isCancelled, let made = autoreleasepool(invoking: { EmberLikeness.make(art, gaze: gaze, night: night) }) else { return nil }
            cache.setObject(Box(made), forKey: key)
            return made
        }
    }
    private static let worker = Worker()

    static func kept(_ art: UIImage, name: String, night: Night) -> EmberLikeness? { art.cgImage.flatMap { cache.object(forKey: key($0, name, night))?.value } }
    static func of(_ art: UIImage, name: String, night: Night) async -> EmberLikeness? {
        guard let picture = art.cgImage else { return nil }
        return await worker.make(picture, gaze: ArtFocus.head(art), night: night, key: key(picture, name, night))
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
        paint.light(head: head ?? EmberSitter.guess, night: night.shadow)
        guard let graded = paint.picture() else { return nil }

        let double = min(2, 1400 / CGFloat(max(art.width, 1))), size = CGSize(width: (CGFloat(art.width) * double).rounded(), height: (CGFloat(art.height) * double).rounded()), all = CGRect(origin: .zero, size: size)
        // Mitchell's curve: no bright line beside a dark one, as a sharper one leaves.
        let scaled = CIFilter.bicubicScaleTransform(); scaled.inputImage = CIImage(cgImage: graded).clampedToExtent(); scaled.scale = Float(double); scaled.aspectRatio = 1; scaled.parameterB = 0.33; scaled.parameterC = 0.33
        guard let large = scaled.outputImage, let plain = context.createCGImage(large.cropped(to: all), from: all) else { return nil }
        let lifted = FigureCutout.lift(plain, gaze: gaze), standing = lifted.flatMap { EmberStanding.make(plain, gaze: gaze, plain: true, lifted: $0) }
        // The figure's outer edge takes the lightning's light; without a figure there is no edge one could trust.
        let sharp = standing == nil ? plain : lifted.flatMap { rim(large.cropped(to: all), CIImage(cgImage: $0.figure), night, double, all) } ?? plain

        // What goes on past the art, at a tenth of its size.
        let small = CIImage(cgImage: plain).transformed(by: CGAffineTransform(scaleX: 0.1, y: 0.1)), little = CGRect(x: 0, y: 0, width: (size.width * 0.1).rounded(.down), height: (size.height * 0.1).rounded(.down))
        let blur = CIFilter.gaussianBlur(); blur.inputImage = small.cropped(to: little.insetBy(dx: 1, dy: 1)).clampedToExtent(); blur.radius = 5
        let wide = CGRect(x: -little.width * reach.width, y: -little.height * reach.height, width: little.width * (1 + 2 * reach.width), height: little.height * (1 + 2 * reach.height))
        guard let ground = blur.outputImage.flatMap({ context.createCGImage($0, from: wide.integral) }) else { return nil }

        let sitter = EmberSitter(size: CGSize(width: art.width, height: art.height), head: head, others: faces.filter { $0 != main }.map { $0.insetBy(dx: 0, dy: -$0.height * 0.15).offsetBy(dx: 0, dy: -$0.height * 0.1) }, maybe: places.dropFirst().map(beastHead), mass: main == nil ? standing?.place : nil)
        return EmberLikeness(art: UIImage(cgImage: soft(sharp) ?? sharp), ground: UIImage(cgImage: ground), figure: standing.map { (UIImage(cgImage: cut(sharp, $0) ?? $0.image.cgImage ?? sharp), $0.place) }, sitter: sitter)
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
    mutating func calm() {
        for (reach, grain) in [(2, 0.0011), (2, 0.0005)] as [(Int, Float)] {
            let lead = shade, mean = box(lead, reach), square = box(lead.map { $0 * $0 }, reach)
            let spread = mean.indices.map { max(0, square[$0] - mean[$0] * mean[$0]) }
            func led(_ channel: [Float]) -> [Float] {
                let own = box(channel, reach), both = box(channel.indices.map { channel[$0] * lead[$0] }, reach)
                let slope = own.indices.map { (both[$0] - mean[$0] * own[$0]) / (spread[$0] + grain) }, rest = own.indices.map { own[$0] - slope[$0] * mean[$0] }
                let a = box(slope, reach), b = box(rest, reach)
                return channel.indices.map { min(1, max(0, a[$0] * lead[$0] + b[$0])) }
            }
            red = led(red); green = led(green); blue = led(blue)
        }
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
    mutating func light(head: CGRect, night: SIMD3<Float>) {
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
        lights.sort()
        // A picture that lies under a haze has no dark at all: its darkest tone becomes dark first.
        let haze = min(0.16, lights[lights.count * 4 / 100] * 0.9), clear = lights.map { max(0, $0 - haze) / (1 - haze) }
        let top = max(0.25, clear[min(clear.count - 1, clear.count * 97 / 100)]), gain = min(1.8, max(1, 0.95 / top))
        func need(_ mean: Float, _ wish: Float) -> Float { log(wish) / log(min(0.9, max(0.03, mean * gain))) }
        // A head that is light enough already keeps its shading, however dark the cloak under it.
        let face = own.isEmpty ? 0 : own.reduce(0) { $0 + max(0, $1 - haze) / (1 - haze) } / Float(own.count)
        let power = min(1.15, max(0.6, need(clear.reduce(0, +) / Float(clear.count), 0.42), own.isEmpty ? 0 : need(face, 0.46)))
        for i in red.indices {
            let out = Self.grade(SIMD3(red[i], green[i], blue[i]), haze: haze, gain: gain, power: power, night: night)
            red[i] = out.x; green[i] = out.y; blue[i] = out.z
        }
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
