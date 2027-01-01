import ObjectiveC
import SwiftUI
import UIKit
import Vision

/// Where the eye goes first in a card's art, so that a window narrower than the art keeps the head and not the middle of the body: most
/// commanders are beasts, and no face finder knows a hound or a dragon. Worked out once for each picture as it is decoded, off the main
/// thread (about 10 ms). The Simulator may not know; then the middle of the art shows, as it always did.
enum ArtFocus {
    nonisolated(unsafe) private static var key: UInt8 = 0

    /// The middle of the brightest part of Vision's attention map, as shares of the art from its upper left.
    static func gaze(_ art: CGImage) -> CGPoint? {
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        guard (try? VNImageRequestHandler(cgImage: art).perform([request])) != nil, let buffer = request.results?.first?.pixelBuffer,
              CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: Float.self) else { return nil }
        return middle(UnsafeBufferPointer(start: base, count: CVPixelBufferGetBytesPerRow(buffer) / 4 * CVPixelBufferGetHeight(buffer)),
                      width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer), row: CVPixelBufferGetBytesPerRow(buffer) / 4)
    }

    /// The weighted middle of everything at least four fifths as strong as the strongest point.
    static func middle(_ map: UnsafeBufferPointer<Float>, width: Int, height: Int, row: Int) -> CGPoint? {
        var most: Float = 0
        for y in 0..<height { for x in 0..<width { most = max(most, map[y * row + x]) } }
        guard most > 0 else { return nil }
        var across: Float = 0, down: Float = 0, sum: Float = 0
        for y in 0..<height {
            for x in 0..<width {
                let value = map[y * row + x]
                guard value >= most * 0.8 else { continue }
                across += value * (Float(x) + 0.5); down += value * (Float(y) + 0.5); sum += value
            }
        }
        return CGPoint(x: CGFloat(across / sum) / CGFloat(width), y: CGFloat(down / sum) / CGFloat(height))
    }

    /// Looks at a picture once and keeps the answer with it, for as long as the picture lives.
    static func note(_ image: UIImage) {
        guard let art = image.cgImage, let point = gaze(art) else { return }
        objc_setAssociatedObject(image, &key, NSValue(cgPoint: point), .OBJC_ASSOCIATION_RETAIN)
    }

    /// Across the art, 0 at its left.
    static func across(_ image: UIImage?) -> CGFloat {
        image.flatMap { objc_getAssociatedObject($0, &key) as? NSValue }?.cgPointValue.x ?? 0.5
    }
}

/// Art that fills its window and is as large as it ever was, moved sideways until what the eye looks for stands in the window.
struct FocusedArt: Layout {
    let focus: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let shift = FigureFit.shift(focus, art: bounds.width, window: proposal.width ?? bounds.width)
        subviews.first?.place(at: CGPoint(x: bounds.minX + shift, y: bounds.minY), proposal: proposal)
    }
}
