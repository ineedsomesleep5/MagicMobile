import CoreGraphics
import XCTest
@testable import MagicMobile

final class FigureFitTests: XCTestCase {
    /// Every window a look has, and heads everywhere in the art: the art always covers the window, and the head is in it, near the middle
    /// whenever the art reaches far enough.
    func testTheHeadIsInEveryWindowAndNoEdgeShows() {
        let ratio: CGFloat = 1.37
        for window in [CGSize(width: 90, height: 112), CGSize(width: 316, height: 428), CGSize(width: 200, height: 200), CGSize(width: 380, height: 120), CGSize(width: 60, height: 110)] {
            for x in stride(from: 0.02, through: 0.98, by: 0.06) {
                for y in stride(from: 0.02, through: 0.98, by: 0.12) {
                    let place = FigureFit.cover(ratio, window: window, head: CGPoint(x: x, y: y)), at = CGPoint(x: place.minX + place.width * x, y: place.minY + place.height * y)
                    XCTAssertLessThanOrEqual(place.minX, 0.001); XCTAssertLessThanOrEqual(place.minY, 0.001)
                    XCTAssertGreaterThanOrEqual(place.maxX, window.width - 0.001); XCTAssertGreaterThanOrEqual(place.maxY, window.height - 0.001)
                    XCTAssertEqual(place.width / place.height, ratio, accuracy: 0.001)
                    XCTAssertTrue((0...window.width).contains(at.x) && (0...window.height).contains(at.y), "\(window) \(x) \(y)")
                    XCTAssertLessThanOrEqual(place.height, max(window.height, window.width / ratio) * 1.25 + 0.001)
                    if window.width < window.height, (0.25...0.75).contains(x) { XCTAssertEqual(at.x / window.width, 0.5, accuracy: 0.15, "\(window) \(x)") }
                }
            }
        }
    }

    /// The hound of 2027-01-01, its head a quarter of the way into the art: the last game's picture showed its collar.
    func testAHeadAtTheSideComesToTheMiddle() {
        let window = CGSize(width: 316, height: 428), head = CGPoint(x: 0.265, y: 0.29), place = FigureFit.cover(1.37, window: window, head: head)
        XCTAssertEqual(place.minX + place.width * head.x, window.width / 2, accuracy: window.width * 0.05)
    }

    /// Nobody known: the middle, and the band a wide window asks for.
    func testArtWithoutAHeadKeepsItsBand() {
        let wide = CGSize(width: 300, height: 100), top = FigureFit.cover(1.5, window: wide, head: nil, band: 0), foot = FigureFit.cover(1.5, window: wide, head: nil, band: 1)
        XCTAssertEqual(top, CGRect(x: 0, y: 0, width: 300, height: 200)); XCTAssertEqual(foot.minY, -100)
        XCTAssertEqual(FigureFit.cover(2, window: CGSize(width: 100, height: 100), head: nil).minX, -50)
    }

    /// Two bright spots: one of them, never the nobody between them.
    func testTheEyeChoosesOneSpot() throws {
        var map = [Float](repeating: 0, count: 20 * 10)
        for x in 2...4 { map[3 * 20 + x] = 1 }
        for x in 14...17 { map[6 * 20 + x] = 0.95 }
        let spot = try XCTUnwrap(FigureFit.spot(map, width: 20, height: 10))
        XCTAssertEqual(spot.x, 0.175, accuracy: 0.001); XCTAssertEqual(spot.y, 0.35, accuracy: 0.001)
        XCTAssertNil(FigureFit.spot([Float](repeating: 0, count: 200), width: 20, height: 10))
    }

    /// A player's own art with a title across it (Caleb's, 2027-01-01) was cut to the title.
    func testWordsAreNotAFace() throws {
        var map = [Float](repeating: 0.1, count: 400)
        for x in 2..<18 { for y in 11..<15 { map[y * 20 + x] = 1 } }
        map[4 * 20 + 6] = 0.7
        let title = CGRect(x: 0.08, y: 0.55, width: 0.84, height: 0.2)
        XCTAssertGreaterThan(try XCTUnwrap(FigureFit.spot(map, width: 20, height: 20)).y, 0.5)
        let eye = try XCTUnwrap(FigureFit.spot(map, width: 20, height: 20, lettering: [title]))
        XCTAssertEqual(eye.x, 0.325, accuracy: 0.01); XCTAssertEqual(eye.y, 0.225, accuracy: 0.01)
        XCTAssertNil(FigureFit.spot(map, width: 20, height: 20, lettering: [CGRect(x: 0, y: 0, width: 1, height: 1)]))

        let wide = CGRect(x: 0, y: 20, width: 300, height: 300)
        let kept = FigureFit.clear(wide, lettering: [title], gaze: eye, least: 150, width: 600, height: 450)
        XCTAssertLessThanOrEqual(kept.maxY, 0.55 * 450 + 0.01, "Above the title")
        XCTAssertTrue(kept.contains(CGPoint(x: eye.x * 600, y: eye.y * 450)), "With the eye in it")
        XCTAssertEqual(FigureFit.clear(wide, lettering: [], gaze: eye, least: 150, width: 600, height: 450), wide, "Art without words is left alone")

        XCTAssertEqual(FigureFit.band(beside: [title, CGRect(x: 0, y: 0.8, width: 1, height: 0.1)]), 0...0.55)
        XCTAssertNil(FigureFit.band(beside: []))
        // Isamaru's teeth were taken for lettering, and its portrait showed the hand on its collar (2027-01-01).
        XCTAssertFalse(FigureFit.isLine(CGSize(width: 0.44, height: 0.61), width: 566, height: 385))
        XCTAssertTrue(FigureFit.isLine(CGSize(width: 0.92, height: 0.21), width: 400, height: 420))
        for texture in ["?", "Il L", ", //j,11 ji,,, ,", ""] { XCTAssertFalse(FigureFit.isWord(texture), texture) }
        XCTAssertTrue(FigureFit.isWord("HONORED"))
        XCTAssertNil(FigureFit.band(beside: [CGRect(x: 0, y: 0.3, width: 1, height: 0.4)]), "Too little left on either side")
    }

    /// Faces on the wall are larger than the one that counts.
    func testTheFaceIsTheOneTheEyeGoesTo() {
        let small = CGRect(x: 0.5, y: 0.2, width: 0.1, height: 0.14), wall = CGRect(x: 0.05, y: 0.1, width: 0.2, height: 0.3)
        XCTAssertEqual(FigureFit.face([wall, small], gaze: CGPoint(x: 0.56, y: 0.25)), small)
        XCTAssertEqual(FigureFit.face([wall, small], gaze: nil), wall)
        XCTAssertNil(FigureFit.face([wall], gaze: CGPoint(x: 0.7, y: 0.7)))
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
