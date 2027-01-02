import CoreGraphics
import XCTest
@testable import MagicMobile

final class EmberPlacementTests: XCTestCase {
    private static let phones: [(size: CGSize, above: CGFloat, below: CGFloat)] = [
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
        Self.phones.flatMap { phone -> [(name: String, scene: EmberScene)] in
            let whole = phone.size, page = CGSize(width: whole.width, height: whole.height - phone.above - phone.below - 56)
            var all: [(name: String, scene: EmberScene)] = []
            for (lines, letters, beside) in [(1, 58, true), (2, 58, true), (2, 46, true), (1, 40, false), (2, 52, false)] as [(Int, CGFloat, Bool)] {
                all.append(("home \(lines) \(beside) \(whole.width)", EmberHomePlan(size: page, above: phone.above, lines: lines, letters: letters, beside: beside).scene))
            }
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

    /// Faces at the left, the middle and the right, high and low, small and large, in the art's own shape, with names of one to three words; and
    /// one art nobody knows a face in.
    private static var sitters: [EmberSitter] {
        var all = [EmberSitter.unknown]
        let names: [[CGFloat]] = [[2.9], [2.2, 2.6], [1.3, 3.8], [1.8, 1.4, 2.7]]
        for x in [0.06, 0.3, 0.5, 0.74, 0.94] { for y in [0.1, 0.3, 0.55] { for tall in [0.1, 0.24, 0.4] {
            let wide = tall * 0.56, head = CGRect(x: min(1 - wide, max(0, x - wide / 2)), y: max(0, y - tall / 2), width: wide, height: tall)
            all.append(EmberSitter(size: CGSize(width: 626, height: 457), head: head, words: names[all.count % names.count]))
        } } }
        return all
    }

    /// Every meeting: each phone upright and on its side, one to three opponents. Laid once, for both tests.
    private static let meetings: [(name: String, plan: EmberVersusPlan, seats: [EmberSitter])] = {
        var all: [(name: String, plan: EmberVersusPlan, seats: [EmberSitter])] = []
        let sitters = EmberPlacementTests.sitters
        for phone in phones + [(CGSize(width: 402, height: 874), 62, 34)] { for turned in [false, true] { for count in 1...3 { for index in stride(from: 0, to: sitters.count, by: count) {
            let notch = phone.below > 0, seats = (0...count).map { sitters[(index * (1 + 2 * $0) + 7 * $0) % sitters.count] }
            let plan = turned ? EmberVersusPlan(size: CGSize(width: phone.size.height, height: phone.size.width), above: 0, below: notch ? 21 : 0, left: notch ? phone.above : 0, right: notch ? phone.above : 0, you: seats[0], them: Array(seats[1...]))
                : EmberVersusPlan(size: phone.size, above: phone.above, below: phone.below, you: seats[0], them: Array(seats[1...]))
            all.append(("\(phone.size.width) \(turned ? "sideways" : "upright") against \(count), \(index)", plan, seats))
        } } } }
        return all
    }()

    func testNothingCoversAFaceWhenTheTableMeets() {
        for (name, plan, seats) in Self.meetings {
            let parts = [plan.yours] + plan.theirs
            XCTAssertEqual(parts.count, seats.count, name)
            for (part, sitter) in zip(parts, seats) {
                XCTAssertFalse(part.head.isEmpty, "\(name): no room for a head")
                XCTAssertTrue(CGRect(origin: .zero, size: plan.size).insetBy(dx: -0.01, dy: -0.01).contains(part.head), "\(name): a head leaves the page")
                for cover in [plan.vs] + parts.flatMap(plan.words) { XCTAssertFalse(cover.insetBy(dx: 0.01, dy: 0.01).intersects(part.head), "\(name): \(cover) covers the head at \(part.head)") }
                let known = EmberSitter.on(sitter.face, part.art)
                XCTAssertEqual(known.midX, part.head.midX, accuracy: 0.01, name); XCTAssertEqual(known.midY, part.head.midY, accuracy: 0.01, name)
                XCTAssertEqual(part.art.width / part.art.height, sitter.size.width / sitter.size.height, accuracy: 0.001, "\(name): the art is stretched")
                // The middle of every head lies on its own side of each cut.
                XCTAssertTrue(Self.holds(part.shape, CGPoint(x: part.head.midX, y: part.head.midY)), "\(name): a head lies over the cut")
            }
        }
    }

    func testEveryNameStandsOnItsOwnGround() {
        for (name, plan, _) in Self.meetings {
            let parts = [plan.yours] + plan.theirs
            for (index, part) in parts.enumerated() {
                XCTAssertGreaterThanOrEqual(part.letters, 13, name); XCTAssertGreaterThanOrEqual(part.line.height, 11, name)
                XCTAssertTrue(CGRect(origin: .zero, size: plan.size).contains(part.name.union(part.line)), "\(name): a name leaves the page")
                for other in parts[(index + 1)...] { XCTAssertFalse(part.name.union(part.line).intersects(other.name.union(other.line)), "\(name): two names meet") }
                XCTAssertFalse(part.name.intersects(plan.vs.insetBy(dx: plan.big * 0.05, dy: plan.big * 0.06)), "\(name): VS covers a name")
            }
            guard !plan.wide else { continue }
            if plan.theirs.count == 1 {
                // Name, face, VS, face, name.
                let them = plan.theirs[0], order = [them.name.midY, them.head.midY, plan.vs.midY, plan.yours.head.midY, plan.yours.name.midY]
                XCTAssertEqual(order, order.sorted(), name)
                XCTAssertGreaterThanOrEqual(them.head.minY, plan.words(them)[0].maxY, name)
            } else {
                for part in plan.theirs { XCTAssertLessThanOrEqual(part.name.maxY + 14, plan.ink.minY, "\(name): a name crowds VS") }
            }
        }
    }

    func testAnArtNobodyKnowsKeepsItsTopAndStandsInTheMiddle() {
        for phone in Self.phones {
            let plan = EmberVersusPlan(size: phone.size, above: phone.above, below: phone.below)
            XCTAssertGreaterThan(plan.theirs[0].art.minY, plan.theirs[0].name.maxY); XCTAssertGreaterThan(plan.yours.art.minY, plan.vs.maxY - 8)
            for part in [plan.yours, plan.theirs[0]] { XCTAssertEqual(part.art.midX, phone.size.width / 2, accuracy: phone.size.width * 0.05) }
        }
    }

    func testWhereNobodyIsSureEveryLikelyHeadIsFound() {
        let side = 40
        func map(_ hills: [(x: Int, y: Int, high: Float)]) -> [Float] {
            (0..<side * side).map { at in hills.map { hill in hill.high * exp(-Float((at % side - hill.x) * (at % side - hill.x) + (at / side - hill.y) * (at / side - hill.y)) / 18) }.max() ?? 0 }
        }
        let found = EmberSitter.peaks(map([(25, 12, 0.57), (13, 7, 0.43), (5, 33, 0.2)]), width: side, height: side)
        XCTAssertEqual(found.count, 2)
        XCTAssertEqual(found.first?.x ?? 0, 25.5 / 40, accuracy: 0.001); XCTAssertEqual(found.last?.y ?? 0, 7.5 / 40, accuracy: 0.001)
        XCTAssertTrue(EmberSitter.peaks([Float](repeating: 0, count: 1600), width: side, height: side).isEmpty)
    }

    private static func holds(_ corners: [CGPoint], _ p: CGPoint) -> Bool {
        let turns = corners.indices.map { i -> CGFloat in let a = corners[i], b = corners[(i + 1) % corners.count]; return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) }
        return turns.allSatisfy { $0 > 0 } || turns.allSatisfy { $0 < 0 }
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
