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
        var shadow: SIMD3<Float> { self == .teal ? SIMD3(0.00, 0.10, 0.19) : SIMD3(0.14, 0.01, 0.19) }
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
        let gaze = gaze ?? ArtFocus.gaze(art), faces = faces(art), main = FigureFit.face(faces, gaze: gaze)
        // A face has hair or a crown over it and a chin under it; where there is none the eye's spot gets the room of a
        // beast's whole head.
        let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
        let head = main.map { $0.insetBy(dx: -$0.width * 0.16, dy: -$0.height * 0.3).offsetBy(dx: 0, dy: -$0.height * 0.17).intersection(whole) }
            ?? gaze.map { CGRect(x: $0.x - 0.1, y: $0.y - 0.13, width: 0.2, height: 0.27).intersection(whole) }
        guard let cube = cube(art, head: head, night: night) else { return nil }

        // The print's grain would grow with it.
        let calm = CIFilter.median(); calm.inputImage = CIImage(cgImage: art)
        let double = min(2, 1400 / CGFloat(max(art.width, 1))), size = CGSize(width: (CGFloat(art.width) * double).rounded(), height: (CGFloat(art.height) * double).rounded()), all = CGRect(origin: .zero, size: size)
        let scaled = CIFilter.lanczosScaleTransform(); scaled.inputImage = (calm.outputImage ?? CIImage(cgImage: art)).clampedToExtent(); scaled.scale = Float(double); scaled.aspectRatio = 1
        let crisp = CIFilter.unsharpMask(); crisp.inputImage = scaled.outputImage; crisp.radius = Float(1.5 * double); crisp.intensity = 0.6
        // Body: the same again, wide and soft.
        let body = CIFilter.unsharpMask(); body.inputImage = crisp.outputImage; body.radius = Float(18 * double); body.intensity = 0.28
        let graded = CIFilter.colorCube(); graded.inputImage = body.outputImage; graded.cubeDimension = Float(Self.steps); graded.cubeData = cube
        guard let picture = graded.outputImage.map({ lit($0, night, double, face: main.map { CGRect(x: $0.minX * size.width, y: (1 - $0.maxY) * size.height, width: $0.width * size.width, height: $0.height * size.height) }) }), let sharp = context.createCGImage(picture.cropped(to: all), from: all) else { return nil }

        // What goes on past the art, at a tenth of its size.
        let small = CIImage(cgImage: sharp).transformed(by: CGAffineTransform(scaleX: 0.1, y: 0.1)), little = CGRect(x: 0, y: 0, width: (size.width * 0.1).rounded(.down), height: (size.height * 0.1).rounded(.down))
        let blur = CIFilter.gaussianBlur(); blur.inputImage = small.cropped(to: little.insetBy(dx: 1, dy: 1)).clampedToExtent(); blur.radius = 5
        let wide = CGRect(x: -little.width * reach.width, y: -little.height * reach.height, width: little.width * (1 + 2 * reach.width), height: little.height * (1 + 2 * reach.height))
        guard let ground = blur.outputImage.flatMap({ context.createCGImage($0, from: wide.integral) }) else { return nil }

        let standing = EmberStanding.make(sharp, gaze: gaze, plain: true)
        let sitter = EmberSitter(size: CGSize(width: art.width, height: art.height), head: head, others: faces.filter { $0 != main })
        return EmberLikeness(art: UIImage(cgImage: soft(sharp) ?? sharp), ground: UIImage(cgImage: ground), figure: standing.map { ($0.image, $0.place) }, sitter: sitter)
    }

    /// The lightning's light along everything that turns to it: cyan from the upper right on you, magenta from the lower left on them. Where a
    /// soft copy of the picture is lighter than the same copy a step nearer the light, something's edge stands against it.
    private static func lit(_ picture: CIImage, _ night: Night, _ double: CGFloat, face: CGRect?) -> CIImage {
        let soft = CIFilter.gaussianBlur(); soft.inputImage = picture; soft.radius = Float(1.8 * double)
        guard let soft = soft.outputImage else { return picture }
        let step = 3.2 * double, way: CGFloat = night == .teal ? 1 : -1
        let edge = CIFilter.subtractBlendMode(); edge.backgroundImage = soft; edge.inputImage = soft.transformed(by: CGAffineTransform(translationX: -step * way * 0.7, y: -step * way))
        let color: [CGFloat] = night == .teal ? [0.2, 0.9, 0.96] : [1, 0.16, 0.53], much: CGFloat = 3.4
        func row(_ c: CGFloat) -> CIVector { CIVector(x: 0.3 * c * much, y: 0.59 * c * much, z: 0.11 * c * much, w: 0) }
        let tint = CIFilter.colorMatrix(); tint.inputImage = edge.outputImage; tint.rVector = row(color[0]); tint.gVector = row(color[1]); tint.bVector = row(color[2]); tint.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        // A faint edge is only the grain of the paint.
        tint.biasVector = CIVector(x: -0.16 * color[0], y: -0.16 * color[1], z: -0.16 * color[2], w: 0)
        let clean = CIFilter.colorClamp(); clean.inputImage = tint.outputImage
        // A face keeps its own light.
        var shine = clean.outputImage
        if let face, let all = shine {
            let hole = CIFilter.radialGradient(); hole.center = CGPoint(x: face.midX, y: face.midY); hole.radius0 = Float(face.height * 0.42); hole.radius1 = Float(face.height * 0.75)
            hole.color0 = CIColor(red: 0.15, green: 0.15, blue: 0.15); hole.color1 = .white
            let dim = CIFilter.multiplyBlendMode(); dim.inputImage = hole.outputImage; dim.backgroundImage = all
            shine = dim.outputImage
        }
        let light = CIFilter.screenBlendMode(); light.inputImage = shine; light.backgroundImage = picture
        return light.outputImage ?? picture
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

    // MARK: Its light

    private static let steps = 24

    /// Measures how light the art is round its head, and lifts that to where every commander reads at a glance.
    private static func cube(_ art: CGImage, head: CGRect?, night: Night) -> Data? {
        let across = 48, down = 36, bytes = FigureCutout.pixels(art, width: across, height: down), head = head ?? EmberSitter.guess
        // The head, and the shoulders and chest under it.
        let near = CGRect(x: head.midX - 0.2, y: head.minY - 0.05, width: 0.4, height: head.height + 0.4)
        var lights: [Float] = []
        for y in 0..<down { for x in 0..<across where near.contains(CGPoint(x: (CGFloat(x) + 0.5) / CGFloat(across), y: (CGFloat(y) + 0.5) / CGFloat(down))) {
            let at = (y * across + x) * 4
            lights.append(light(SIMD3(Float(bytes[at]), Float(bytes[at + 1]), Float(bytes[at + 2])) / 255))
        } }
        guard !lights.isEmpty else { return nil }
        lights.sort()
        let top = max(0.25, lights[min(lights.count - 1, lights.count * 97 / 100)]), gain = min(1.9, max(1, 0.97 / top))
        let mean = min(0.9, max(0.03, lights.reduce(0, +) / Float(lights.count) * gain)), power = min(1.12, max(0.46, log(0.5) / log(mean)))

        var cube = [Float](); cube.reserveCapacity(steps * steps * steps * 4)
        for b in 0..<steps { for g in 0..<steps { for r in 0..<steps {
            let color = grade(SIMD3(Float(r), Float(g), Float(b)) / Float(steps - 1), gain: gain, power: power, shadow: night.shadow)
            cube += [color.x, color.y, color.z, 1]
        } } }
        return cube.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private static func light(_ c: SIMD3<Float>) -> Float { 0.30 * c.x + 0.59 * c.y + 0.11 * c.z }

    static func grade(_ c: SIMD3<Float>, gain: Float, power: Float, shadow: SIMD3<Float>) -> SIMD3<Float> {
        let old = max(0.002, light(c)), lifted = pow(min(1, old * gain), power)
        // A little contrast round the middle, flat at both ends.
        let new = lifted + 0.7 * lifted * (1 - lifted) * (2 * lifted - 1)
        var out = c * (new / old)
        // Richer colour, most in the middle tones; what would burn out keeps its hue.
        out = SIMD3(repeating: new) + (out - new) * (1 + 0.6 * (1 - abs(2 * new - 1)))
        let most = out.max()
        if most > 1 { out = SIMD3(repeating: new) + (out - new) * ((1 - new) / max(most - new, 0.001)) }
        // Only what is dark takes the night's colour: skin and faces keep their own.
        let dark = pow(max(0, 1 - new / 0.42), 1.4)
        out = out * (1 - 0.6 * dark) + (shadow * min(1, new * 7 + 0.25) + out * 0.5) * 0.6 * dark
        return out.clamped(lowerBound: SIMD3(repeating: 0), upperBound: SIMD3(repeating: 1))
    }
}
