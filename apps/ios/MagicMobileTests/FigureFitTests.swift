import CoreGraphics
import XCTest
@testable import MagicMobile

final class FigureFitTests: XCTestCase {
    /// Art 200 wide behind a window 100 wide has 50 to spare on each side.
    func testArtMovesTowardsItsFocusAndNeverShowsItsEdge() {
        XCTAssertEqual(FigureFit.shift(0.5, art: 200, window: 100), 0)
        XCTAssertEqual(FigureFit.shift(0.4, art: 200, window: 100), 20, accuracy: 0.001)
        XCTAssertEqual(FigureFit.shift(0, art: 200, window: 100), 50)
        XCTAssertEqual(FigureFit.shift(1, art: 200, window: 100), -50)
        XCTAssertEqual(FigureFit.shift(0, art: 100, window: 100), 0)
        XCTAssertEqual(FigureFit.shift(1, art: 80, window: 100), 0, "art narrower than its window stays where it is")
    }

    /// A long body whose head is at the left: nothing may step out, and the frame follows the eye, all of it inside the art.
    func testABeastIsCentredWhereTheEyeGoes() throws {
        let width = 120, height = 80
        let mask = FigureFit.Mask(width: width, height: height, filled: (0..<width * height).map { (30..<80).contains($0 / width) && (5..<118).contains($0 % width) })
        for gaze in [CGPoint(x: 0.3, y: 0.5), CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)] {
            let fit = try XCTUnwrap(FigureFit.place(mask, face: nil, gaze: gaze))
            XCTAssertFalse(fit.steps)
            XCTAssertGreaterThanOrEqual(fit.center.x - fit.radius, 0); XCTAssertLessThanOrEqual(fit.center.x + fit.radius, CGFloat(width))
            XCTAssertGreaterThanOrEqual(fit.center.y - fit.radius, 0); XCTAssertLessThanOrEqual(fit.center.y + fit.radius, CGFloat(height))
        }
        let near = try XCTUnwrap(FigureFit.place(mask, face: nil, gaze: CGPoint(x: 0.3, y: 0.5))), plain = try XCTUnwrap(FigureFit.place(mask, face: nil))
        XCTAssertEqual(near.center.x, 36, accuracy: 0.001)
        XCTAssertGreaterThan(plain.center.x, near.center.x)
    }

    /// Vision waits for threads while it works: called by several tasks on Swift's shared threads it never comes back, and the app freezes
    /// (2026-12-31, sixty pictures at once on a six-core chip: none finished). Every file that calls it must do so on a queue of its own.
    func testVisionNeverRunsOnSwiftsSharedThreads() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("MagicMobile")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        var callers = 0
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            guard ["VNImageRequestHandler(", "FigureCutout.lift(", "ArtFocus.gaze("].contains(where: text.contains) else { continue }
            callers += 1
            XCTAssertTrue(text.contains("ArtQueue.make("), "\(file.lastPathComponent) calls Vision without a queue of its own")
        }
        XCTAssertGreaterThan(callers, 4)
    }

    /// A picture shows without its figure when finding that takes more than a moment; it never flickers when it doesn't, and a picture
    /// that was replaced meanwhile shows nothing.
    @MainActor func testArtDoesNotWaitForItsFigure() async {
        var shown: [Int?] = []
        await Patience.show(after: .milliseconds(20), { try? await Task.sleep(for: .milliseconds(300)); return 1 }) { shown.append($0) }
        XCTAssertEqual(shown, [nil, 1])
        shown = []
        await Patience.show(after: .seconds(5), { 2 }) { shown.append($0) }
        XCTAssertEqual(shown, [2])
        shown = []
        let replaced = Task { await Patience.show(after: .milliseconds(200), { try? await Task.sleep(for: .milliseconds(400)); return 3 }) { shown.append($0) } }
        try? await Task.sleep(for: .milliseconds(20))
        replaced.cancel()
        await replaced.value
        try? await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(shown, [])
    }
}
