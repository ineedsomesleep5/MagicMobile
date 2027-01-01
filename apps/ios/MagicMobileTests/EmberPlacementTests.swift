import CoreGraphics
import XCTest
@testable import MagicMobile

final class EmberPlacementTests: XCTestCase {
    private let phones: [(size: CGSize, above: CGFloat, below: CGFloat)] = [
        (CGSize(width: 375, height: 667), 20, 0), (CGSize(width: 390, height: 844), 47, 34), (CGSize(width: 440, height: 956), 62, 34),
    ]

    /// Heads at the left, the middle and the right, high and low, small and large, in tall and in broad pictures.
    private var stances: [EmberStance] {
        var all: [EmberStance] = []
        for size in [CGSize(width: 500, height: 900), CGSize(width: 900, height: 900), CGSize(width: 1300, height: 800)] {
            for x in [0.08, 0.3, 0.5, 0.7, 0.92] { for y in [0.06, 0.15, 0.3, 0.5] { for wide in [0.08, 0.2] {
                let high = wide * size.width / size.height * 1.3, head = CGRect(x: x - wide / 2, y: max(0, y - high / 2), width: wide, height: high)
                for (left, right) in [(false, false), (true, false), (false, true)] { all.append(EmberStance(size: size, head: head, left: left, right: right)) }
            } } }
        }
        return all
    }

    /// Every page that shows a figure, at every phone's size.
    private var scenes: [(name: String, scene: EmberScene)] {
        phones.flatMap { phone -> [(name: String, scene: EmberScene)] in
            let whole = phone.size, page = CGSize(width: whole.width, height: whole.height - phone.above - phone.below - 56)
            var all: [(name: String, scene: EmberScene)] = []
            for (lines, letters, beside) in [(1, 58, true), (2, 58, true), (2, 46, true), (1, 40, false), (2, 52, false)] as [(Int, CGFloat, Bool)] {
                all.append(("home \(lines) \(beside) \(whole.width)", EmberHomePlan(size: page, above: phone.above, lines: lines, letters: letters, beside: beside).scene))
            }
            let versus = EmberVersusPlan(size: whole, above: phone.above, below: phone.below)
            all += [("versus, theirs \(whole.width)", versus.theirs), ("versus, yours \(whole.width)", versus.yours)]
            let turned = EmberVersusPlan(size: CGSize(width: whole.height, height: whole.width), above: 0, below: phone.below > 0 ? 21 : 0, left: phone.below > 0 ? phone.above : 0, right: phone.below > 0 ? phone.above : 0)
            all += [("sideways, theirs \(whole.height)", turned.theirs), ("sideways, yours \(whole.height)", turned.yours)]
            let safe = whole.height - phone.above - phone.below, stage = CGSize(width: whole.width, height: max(236, min(360, safe * 0.4)) + phone.above)
            for lines in 1...2 { all.append(("quick match \(lines) \(whole.width)", EmberDuelPlan(size: stage, top: phone.above, lines: lines, letters: 40).scene)) }
            all.append(("profile \(whole.width)", EmberProfilePlan(size: CGSize(width: whole.width, height: 400), top: 104).scene))
            all.append(("result \(whole.width)", EmberResultPlan(size: whole, above: phone.above).scene))
            return all
        }
    }

    func testNoWordNamePlateOrButtonTouchesAHead() {
        for (name, scene) in scenes {
            var stood = 0
            for stance in stances {
                guard let place = scene.place(stance) else { continue }
                stood += 1
                let head = EmberScene.head(stance, in: place)
                for word in scene.words { XCTAssertFalse(word.intersects(head.insetBy(dx: 0.01, dy: 0.01)), "\(name): \(word) covers the head at \(head)") }
                XCTAssertGreaterThanOrEqual(place.maxY, scene.foot - 0.01, "\(name): the figure's cut foot shows")
                if stance.left { XCTAssertLessThanOrEqual(place.minX, 0.01, "\(name): the cut at the left shows") }
                if stance.right { XCTAssertGreaterThanOrEqual(place.maxX, scene.size.width - 0.01, "\(name): the cut at the right shows") }
                XCTAssertEqual(place.width / place.height, stance.size.width / stance.size.height, accuracy: 0.001, "\(name): the figure is stretched")
            }
            XCTAssertGreaterThan(stood, stances.count / 4, "\(name) finds room for too few figures")
        }
    }

    func testThePanelThatStandsInForAFigureIsFreeOfWordsToo() {
        for (name, scene) in scenes {
            XCTAssertGreaterThan(scene.panel.width, 60, name); XCTAssertGreaterThan(scene.panel.height, 60, name)
            for word in scene.words { XCTAssertFalse(word.intersects(scene.panel), "\(name): \(word) covers the panel \(scene.panel)") }
        }
    }

    func testAFigureCutAtItsHeadOrWithoutAHeadGetsThePanel() {
        for (name, scene) in scenes {
            XCTAssertNil(scene.place(EmberStance(size: CGSize(width: 800, height: 900), head: CGRect(x: 0.4, y: 0, width: 0.2, height: 0.2), top: true)), name)
            XCTAssertNil(scene.place(EmberStance(size: CGSize(width: 800, height: 900), head: .zero)), name)
        }
    }

    /// What lies inside the frame and what steps over it are the same body: every point of the art is seen at one place.
    func testTheFigureInsideItsFrameAndOverItIsOnePlacement() {
        for window in EmberWindow.allCases {
            for art in [CGRect(x: -20, y: 2, width: 150, height: 110), CGRect(x: 9.3, y: -14.7, width: 101.9, height: 139.2)] {
                let placement = EmberPlacement(art: art)
                for scale in [1, 2.37, 3, 5.61] as [CGFloat] {
                    let back = EmberPlacement.Layer(box: window.back, scale: scale), over = EmberPlacement.Layer(box: window.stage, scale: scale)
                    for point in [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0.3), CGPoint(x: 0.91, y: 0.77), CGPoint(x: 1, y: 1)] {
                        let one = back.seen(point, placement), two = over.seen(point, placement)
                        XCTAssertEqual(one.x, two.x, accuracy: 0.001, "\(window) at \(scale)"); XCTAssertEqual(one.y, two.y, accuracy: 0.001, "\(window) at \(scale)")
                        XCTAssertEqual(one.x, art.minX + point.x * art.width, accuracy: 0.001); XCTAssertEqual(one.y, art.minY + point.y * art.height, accuracy: 0.001)
                    }
                }
            }
        }
    }
}
