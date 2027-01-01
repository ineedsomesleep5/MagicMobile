import Foundation
import UIKit
import Vision

// What Vision's requests answer in the Simulator, for a few shipped pictures: the same point for all of them means it is blind there.
func say(_ s: String) { print(s); fflush(stdout) }
/// The brightest point of the map, as shares of the picture.
func spot(_ b: CVPixelBuffer) -> String {
    CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(b)?.assumingMemoryBound(to: Float.self) else { return "?" }
    let width = CVPixelBufferGetWidth(b), height = CVPixelBufferGetHeight(b), row = CVPixelBufferGetBytesPerRow(b) / 4
    return FigureFit.spot((0..<width * height).map { base[$0 / width * row + $0 % width] }, width: width, height: height).map { "\($0)" } ?? "none"
}
let files = CommandLine.arguments.dropFirst()
for file in files {
    guard let art = UIImage(contentsOfFile: file)?.cgImage else { say("no picture \(file)"); continue }
    say("== \(file) \(art.width)x\(art.height)")
    let plain = VNGenerateAttentionBasedSaliencyImageRequest()
    say("revision \(plain.revision) of \(VNGenerateAttentionBasedSaliencyImageRequest.supportedRevisions)")
    do { for (stage, choices) in try plain.supportedComputeStageDevices { say("stage \(stage.rawValue): \(choices)") } } catch { say("devices: \(error)") }
    func run(_ label: String, _ request: VNGenerateAttentionBasedSaliencyImageRequest) {
        do {
            try VNImageRequestHandler(cgImage: art).perform([request])
            guard let b = request.results?.first?.pixelBuffer else { return say("\(label): no result") }
            let f = CVPixelBufferGetPixelFormatType(b)
            say("\(label): eye at \(spot(b)), \(CVPixelBufferGetWidth(b))x\(CVPixelBufferGetHeight(b)) format \(String(format: "%08x", f)) objects \(request.results?.first?.salientObjects?.map(\.boundingBox) ?? [])")
        } catch { say("\(label): \(error)") }
    }
    run("plain", plain)
    let count = (try? plain.supportedComputeStageDevices.values.map(\.count).max() ?? 0) ?? 0
    for index in 0..<count {
        let r = VNGenerateAttentionBasedSaliencyImageRequest()
        for (stage, choices) in (try? r.supportedComputeStageDevices) ?? [:] where index < choices.count { r.setComputeDevice(choices[index], for: stage) }
        run("device \(index)", r)
    }
    let face = VNDetectFaceRectanglesRequest()
    do { try VNImageRequestHandler(cgImage: art).perform([face]); say("faces: \(face.results?.count ?? -1)") } catch { say("faces: \(error)") }
    let objects = VNGenerateObjectnessBasedSaliencyImageRequest()
    do { try VNImageRequestHandler(cgImage: art).perform([objects]); say("objectness: \(objects.results?.first?.salientObjects?.map(\.boundingBox) ?? [])") } catch { say("objectness: \(error)") }
    let mask = VNGenerateForegroundInstanceMaskRequest()
    do { try VNImageRequestHandler(cgImage: art).perform([mask]); say("mask: \(mask.results?.first?.allInstances.count ?? -1)") } catch { say("mask: \(error)") }
}
