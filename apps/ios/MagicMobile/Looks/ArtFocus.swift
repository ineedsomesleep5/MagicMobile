import Dispatch
import ObjectiveC
import SwiftUI
import UIKit
import Vision

/// Where a card's character looks at you from: the point of its head, so that a window narrower or wider than the art keeps the head and not
/// the middle of the body. Most commanders are beasts, and no face finder knows a hound or a dragon; Vision's map of where the eye goes first
/// lies on the head of nearly all of them (on 96 of 100 commanders, measured on 299). Worked out once for each picture as it is decoded, one
/// at a time (about 10 ms). Where Vision doesn't know, the middle of the art shows.
///
/// Vision waits for other threads while it works. Called from Swift's own few threads by several tasks at once it waits for ever, and the
/// whole app with it, so every actor that calls it runs on a queue of its own (`ArtQueue`).
enum ArtFocus {
    nonisolated(unsafe) private static var key: UInt8 = 0

    /// The middle of the strongest spot of Vision's attention map, as shares of the art from its upper left.
    static func gaze(_ art: CGImage) -> CGPoint? {
        #if targetEnvironment(simulator)
        return ArtHeads.head(art)
        #else
        let request = VNGenerateAttentionBasedSaliencyImageRequest(), letters = VNDetectTextRectanglesRequest()
        guard (try? VNImageRequestHandler(cgImage: art).perform([request, letters])) != nil, let buffer = request.results?.first?.pixelBuffer,
              CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: Float.self) else { return nil }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer) / 4
        return FigureFit.spot((0..<width * height).map { base[$0 / width * row + $0 % width] }, width: width, height: height, lettering: words(letters, in: art))
        #endif
    }

    /// The large lettering in a picture, as shares of it from its upper left. Printed art has none; a player's own may (3 to 16 ms, and about
    /// 20 more where something looks like it).
    static func lettering(_ art: CGImage) -> [CGRect] {
        #if targetEnvironment(simulator)
        return []
        #else
        let request = VNDetectTextRectanglesRequest()
        return (try? VNImageRequestHandler(cgImage: art).perform([request])) == nil ? [] : words(request, in: art)
        #endif
    }

    /// Teeth, folds and trees look like letters to the finder of text (on 30 of 299 commanders), so only what can be read counts.
    private static func words(_ request: VNDetectTextRectanglesRequest, in art: CGImage) -> [CGRect] {
        let lines = (request.results ?? []).map(\.boundingBox).filter { FigureFit.isLine($0.size, width: CGFloat(art.width), height: CGFloat(art.height)) }
        guard !lines.isEmpty else { return [] }
        let reader = VNRecognizeTextRequest()
        reader.recognitionLevel = .fast
        reader.usesLanguageCorrection = false
        guard (try? VNImageRequestHandler(cgImage: art).perform([reader])) != nil else { return [] }
        let read = (reader.results ?? []).filter { FigureFit.isWord($0.topCandidates(1).first?.string ?? "") }.map(\.boundingBox)
        return lines.filter { line in read.contains { $0.intersects(line) } }.map { CGRect(x: $0.minX, y: 1 - $0.maxY, width: $0.width, height: $0.height) }
    }

    /// The Simulator has no Neural Engine, and Vision doesn't look for another way by itself.
    static func onTheSimulator(_ request: VNRequest) {
        #if targetEnvironment(simulator)
        guard let devices = try? request.supportedComputeStageDevices else { return }
        for (stage, choices) in devices {
            if let processor = choices.first(where: { if case .cpu = $0 { true } else { false } }) { request.setComputeDevice(processor, for: stage) }
        }
        #endif
    }

    private actor Eye {
        private nonisolated let queue = ArtQueue.make("focus")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

        func look(_ art: CGImage) -> CGPoint? { Task.isCancelled ? nil : autoreleasepool { ArtFocus.gaze(art) } }
    }
    private static let eye = Eye()

    /// Looks at a picture once and keeps the answer with it, for as long as the picture lives.
    static func note(_ image: UIImage) async {
        guard let art = image.cgImage, let point = await eye.look(art) else { return }
        objc_setAssociatedObject(image, &key, NSValue(cgPoint: point), .OBJC_ASSOCIATION_RETAIN)
    }

    /// Nil when nobody has looked at this picture, or Vision had no answer.
    static func head(_ image: UIImage?) -> CGPoint? {
        image.flatMap { objc_getAssociatedObject($0, &key) as? NSValue }?.cgPointValue
    }
}

/// The thread of an actor that calls Vision: never one of Swift's shared ones (see ArtFocus).
enum ArtQueue {
    static func make(_ name: String) -> DispatchSerialQueue { DispatchSerialQueue(label: "MagicMobile.art." + name, qos: .userInitiated) }
}

/// Art that fills its window with the head of its character in the middle, as far as the art allows.
struct FocusedArt: Layout {
    let head: CGPoint?
    /// Which part shows in a window wider than the art while the head isn't known: 0 the top, 1 the foot.
    var band: CGFloat = 0.5
    /// Where the head belongs, in shares of the window.
    var eye = CGPoint(x: 0.5, y: 0.42)

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // The art is as large as it must be to fill the window, which lies in its middle.
        func side(_ proposed: CGFloat?, _ whole: CGFloat) -> CGFloat { proposed.flatMap { $0.isFinite ? min($0, whole) : nil } ?? whole }
        let window = CGSize(width: side(proposal.width, bounds.width), height: side(proposal.height, bounds.height))
        let place = FigureFit.cover(bounds.width / max(bounds.height, 1), window: window, head: head, band: band, eye: eye)
        subviews.first?.place(at: CGPoint(x: bounds.midX - window.width / 2 + place.minX, y: bounds.midY - window.height / 2 + place.minY), proposal: ProposedViewSize(place.size))
    }
}

extension EnvironmentValues {
    /// See `FocusedArt.band`.
    @Entry var artBand: CGFloat = 0.5
    /// See `FocusedArt.eye`.
    @Entry var artEye = CGPoint(x: 0.5, y: 0.42)
}
