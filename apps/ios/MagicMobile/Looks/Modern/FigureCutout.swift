import CoreImage
import SwiftUI
import UIKit
import Vision

/// A commander's figure cut out of its art on the phone, for portraits whose figure steps out of the ring. Made once for each
/// picture, off the main thread. Until it is ready, and whenever the figure or its head would be cut, a portrait shows plain round
/// art. Every look may use it. (The Simulator has no such request, so it always shows the plain one.)
struct FigureCutout {
    /// The art inside the frame: square for a ring, wide for a panel.
    let round: UIImage
    /// The figure around the frame, already free above and cut to the frame below. It covers `reach` radii (half the frame's height)
    /// from the middle to each side and upward, and one down; a panel's covers the panel's width. Nil when it must stay inside.
    let figure: UIImage?

    static let reachSide = 1 + FigureFit.side, reachTop = 1 + FigureFit.top

    private final class Box { let value: FigureCutout?; init(_ value: FigureCutout?) { self.value = value } }
    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.countLimit = 12
        return cache
    }()

    /// The one worker: two portraits never cut at the same time.
    private actor Worker {
        private nonisolated let queue = ArtQueue.make("figure")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

        func cut(_ art: CGImage, key: NSString, shape: FigureFit.Shape) -> FigureCutout? {
            if let kept = cache.object(forKey: key) { return kept.value }
            let made = autoreleasepool { FigureCutout.make(art, shape: shape) }
            cache.setObject(Box(made), forKey: key)
            return made
        }
    }
    private static let worker = Worker()

    /// Already made for this picture, for the first frame of a portrait seen before.
    static func kept(_ art: UIImage, name: String, shape: FigureFit.Shape = .ring) -> FigureCutout? {
        art.cgImage.flatMap { cache.object(forKey: key($0, name: name, shape: shape))?.value }
    }

    static func of(_ art: UIImage, name: String, shape: FigureFit.Shape = .ring) async -> FigureCutout? {
        guard let picture = art.cgImage else { return nil }
        return await worker.cut(picture, key: key(picture, name: name, shape: shape), shape: shape)
    }

    private static func key(_ art: CGImage, name: String, shape: FigureFit.Shape) -> NSString { "\(key(art, name: name))|\(shape.half)" as NSString }

    /// The card, the picture's size and a few of its pixels: another printing or the player's own art is another picture.
    static func key(_ art: CGImage, name: String) -> NSString {
        "\(name)|\(art.width)x\(art.height)|\(pixels(art, width: 6, height: 4).map { String($0 >> 3, radix: 32) }.joined())" as NSString
    }

    // MARK: Cutting

    static func pixels(_ image: CGImage, width: Int, height: Int) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return bytes
    }

    /// The face the eye goes to, in shares of the art from its upper left.
    static func face(_ art: CGImage, gaze: CGPoint?) -> CGRect? {
        let faces = VNDetectFaceRectanglesRequest()
        ArtFocus.onTheSimulator(faces)
        try? VNImageRequestHandler(cgImage: art).perform([faces])
        // Vision counts from the lower left.
        return FigureFit.face((faces.results ?? []).map { CGRect(x: $0.boundingBox.minX, y: 1 - $0.boundingBox.maxY, width: $0.boundingBox.width, height: $0.boundingBox.height) }, gaze: gaze)
    }

    /// The figure alone on clear, its shape on a small grid, and the face in that grid's points. `gaze` is `ArtFocus.gaze`.
    static func lift(_ art: CGImage, gaze: CGPoint?) -> (figure: CGImage, mask: FigureFit.Mask, face: CGRect?)? {
        let handler = VNImageRequestHandler(cgImage: art)
        let subjects = VNGenerateForegroundInstanceMaskRequest()
        guard (try? handler.perform([subjects])) != nil, let found = subjects.results?.first else { return nil }
        let box = face(art, gaze: gaze)
        guard let instance = subject(found, head: box.map { CGPoint(x: $0.midX, y: $0.midY) } ?? gaze),
              let buffer = try? found.generateMaskedImage(ofInstances: [instance], from: handler, croppedToInstancesExtent: false) else { return nil }
        let picture = CIImage(cvPixelBuffer: buffer)
        guard let figure = CIContext(options: [.cacheIntermediates: false]).createCGImage(picture, from: picture.extent) else { return nil }

        let width = min(240, art.width), height = max(1, width * art.height / max(art.width, 1))
        let bytes = pixels(figure, width: width, height: height)
        let mask = FigureFit.Mask(width: width, height: height, filled: (0..<width * height).map { bytes[$0 * 4 + 3] > 110 }, colors: pixels(art, width: width, height: height))
        let face = box.map { CGRect(x: $0.minX * CGFloat(width), y: $0.minY * CGFloat(height), width: $0.width * CGFloat(width), height: $0.height * CGFloat(height)) }
        return (figure, mask, face)
    }

    private static func make(_ art: CGImage, shape: FigureFit.Shape) -> FigureCutout? {
        let gaze = ArtFocus.gaze(art)
        guard let lifted = lift(art, gaze: gaze), let fit = FigureFit.place(lifted.mask, face: lifted.face, gaze: gaze, shape: shape) else { return nil }
        return draw(art, figure: lifted.figure, fit: fit, shape: shape, scale: CGFloat(art.width) / CGFloat(lifted.mask.width))
    }

    /// The one whose head it is, else the largest.
    private static func subject(_ found: VNInstanceMaskObservation, head: CGPoint?) -> Int? {
        guard found.allInstances.count > 1 else { return found.allInstances.first }
        let buffer = found.instanceMask
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else { return found.allInstances.first }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer)
        if let head {
            let label = Int(base[min(height - 1, Int(head.y * CGFloat(height))) * row + min(width - 1, Int(head.x * CGFloat(width)))])
            if found.allInstances.contains(label) { return label }
        }
        var counts: [Int: Int] = [:]
        for y in 0..<height { for x in 0..<width { counts[Int(base[y * row + x]), default: 0] += 1 } }
        return found.allInstances.max { counts[$0, default: 0] < counts[$1, default: 0] }
    }

    private static func draw(_ art: CGImage, figure: CGImage, fit: FigureFit, shape: FigureFit.Shape, scale: CGFloat) -> FigureCutout? {
        let center = CGPoint(x: fit.center.x * scale, y: fit.center.y * scale), radius = fit.radius * scale
        // As large as a 60 point ring needs on the sharpest screen.
        let shown = min(radius, 100), ratio = shown / radius
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        func picture(_ image: CGImage, size: CGSize, origin: CGPoint, clip: ((CGContext) -> Void)? = nil) -> UIImage {
            UIGraphicsImageRenderer(size: size, format: format).image { context in
                clip?(context.cgContext)
                context.cgContext.interpolationQuality = .high
                UIImage(cgImage: image).draw(in: CGRect(x: -origin.x * ratio, y: -origin.y * ratio, width: CGFloat(image.width) * ratio, height: CGFloat(image.height) * ratio))
            }
        }
        let half = shape.half, side = half + shape.side, top = 1 + shape.top
        let round = picture(art, size: CGSize(width: 2 * shown * half, height: 2 * shown), origin: CGPoint(x: center.x - radius * half, y: center.y - radius))
        guard fit.steps else { return FigureCutout(round: round, figure: nil) }
        let size = CGSize(width: 2 * shown * side, height: shown * (top + 1))
        let free = picture(figure, size: size, origin: CGPoint(x: center.x - radius * side, y: center.y - radius * top)) { context in
            let line = (fit.line * scale - center.y) * ratio + shown * top
            context.addRect(CGRect(x: 0, y: 0, width: size.width, height: line))
            let frame = CGRect(x: size.width / 2 - shown * half, y: shown * (top - 1), width: 2 * shown * half, height: 2 * shown)
            if shape == .ring { context.addEllipse(in: frame) } else { context.addRect(frame) }
            context.clip()
        }
        return FigureCutout(round: round, figure: free)
    }
}
