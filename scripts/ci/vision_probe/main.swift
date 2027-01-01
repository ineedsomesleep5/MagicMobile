import Foundation
import UIKit
import Vision

// Why Vision's attention map may have no answer in the Simulator.
func say(_ s: String) { print(s); fflush(stdout) }
let files = CommandLine.arguments.dropFirst()
for file in files {
    guard let art = UIImage(contentsOfFile: file)?.cgImage else { say("no picture \(file)"); continue }
    say("== \(file) \(art.width)x\(art.height)")
    say("app's answer: \(String(describing: ArtFocus.gaze(art)))")
    let plain = VNGenerateAttentionBasedSaliencyImageRequest()
    say("revision \(plain.revision) of \(VNGenerateAttentionBasedSaliencyImageRequest.supportedRevisions)")
    do { for (stage, choices) in try plain.supportedComputeStageDevices { say("stage \(stage.rawValue): \(choices)") } } catch { say("devices: \(error)") }
    func run(_ label: String, _ request: VNGenerateAttentionBasedSaliencyImageRequest) {
        do {
            try VNImageRequestHandler(cgImage: art).perform([request])
            guard let b = request.results?.first?.pixelBuffer else { return say("\(label): no result") }
            let f = CVPixelBufferGetPixelFormatType(b)
            say("\(label): \(CVPixelBufferGetWidth(b))x\(CVPixelBufferGetHeight(b)) format \(String(format: "%08x", f)) objects \(request.results?.first?.salientObjects?.map(\.boundingBox) ?? [])")
        } catch { say("\(label): \(error)") }
    }
    run("plain", plain)
    let count = (try? plain.supportedComputeStageDevices.values.map(\.count).max()) ?? 0
    for index in 0..<(count ?? 0) {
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
