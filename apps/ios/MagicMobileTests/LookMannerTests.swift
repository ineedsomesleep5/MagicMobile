import XCTest
@testable import MagicMobile

/// How each look moves (Looks/LookManner.swift, docs/MOTION.md).
final class LookMannerTests: XCTestCase {
    private let words = [2, 4, 7, 9, 14]

    /// Caleb, 2027-01-01: the effects "catered to the style" are only in that style.
    func testBurstsAndAShakingPageAreInksAndEmbersAlone() {
        XCTAssertEqual(AppLook.allCases.filter { $0.manner.bursts }, [.ink, .ember])
        for look in AppLook.allCases where look != .ink && look != .ember {
            let timing = LookWordTiming(look.manner, letters: 7)
            XCTAssertTrue(stride(from: 0, to: 2, by: 0.01).allSatisfy { timing.shake(at: $0) == .zero }, look.rawValue)
        }
        for manner in [LookManner.slam, .neon] {
            XCTAssertTrue(stride(from: 0, to: 2, by: 0.01).contains { LookWordTiming(manner, letters: 7).shake(at: $0) != .zero }, manner.rawValue)
        }
    }

    func testEveryLookHasAWayOfItsOwnAndClassicStandsStill() {
        XCTAssertEqual(Set(AppLook.allCases.map(\.manner)).count, AppLook.allCases.count)
        XCTAssertEqual(AppLook.today.manner, .still)
        XCTAssertEqual(LookWordTiming(.still, letters: 7).pose(3, at: 0), .landed)
        XCTAssertEqual(LookWordTiming(.still, letters: 7).total, 0)
    }

    func testAWordStartsUnseenAndEndsAsItselfWithinTwoSeconds() {
        for manner in LookManner.allCases where manner != .still {
            for letters in words {
                for quiet in [false, true] {
                    let timing = LookWordTiming(manner, letters: letters, quiet: quiet)
                    XCTAssertLessThan(timing.total, 1.8, "\(manner) \(letters)")
                    for letter in 0..<letters {
                        let before = timing.pose(letter, at: timing.start(letter) - 0.001)
                        XCTAssertTrue(before.opacity == 0 || before.reveal == 0, "\(manner): letter \(letter) is not there early")
                        XCTAssertEqual(timing.pose(letter, at: timing.total), .landed, "\(manner): letter \(letter) ends as itself")
                        // Just before the end it is all but there, so nothing jumps when the word takes over.
                        let last = timing.pose(letter, at: timing.total - 0.005)
                        XCTAssertEqual(last.scale, 1, accuracy: 0.02); XCTAssertEqual(last.x, 0, accuracy: 0.02); XCTAssertEqual(last.y, 0, accuracy: 0.02)
                        XCTAssertEqual(last.angle, 0, accuracy: 0.2); XCTAssertEqual(last.heat, 0, accuracy: 0.05); XCTAssertEqual(last.reveal, 1, accuracy: 0.001)
                    }
                }
            }
        }
    }

    func testADefeatHasNoHeat() {
        for manner in LookManner.allCases {
            let timing = LookWordTiming(manner, letters: 6, quiet: true)
            XCTAssertTrue(stride(from: 0, to: 2, by: 0.02).allSatisfy { time in (0..<6).allSatisfy { timing.pose($0, at: time).heat == 0 } }, manner.rawValue)
        }
    }

    func testAPageAnswersWithinHalfASecond() {
        for manner in LookManner.allCases {
            XCTAssertLessThanOrEqual(manner.page, 0.5)
            XCTAssertLessThan(manner.part(6).delay, 0.40)
        }
    }

    func testAWordIsCutBetweenItsLetters() {
        // Three letters: 12, 4 and 14 wide, with a gap of two after each.
        let columns = [0, 0, 0] + Array(repeating: 30, count: 12) + [0, 0] + Array(repeating: 40, count: 4) + [0, 0] + Array(repeating: 25, count: 14) + [0]
        let cuts = LookLetterCuts.cuts(columns, letters: 3)
        XCTAssertEqual(cuts.count, 4)
        XCTAssertEqual(cuts.first, 3); XCTAssertEqual(cuts.last, 37)
        XCTAssertTrue([15, 16].contains(cuts[1]), "\(cuts)"); XCTAssertTrue([21, 22].contains(cuts[2]), "\(cuts)")
    }

    func testABrushedWordWithoutGapsIsStillCut() {
        let cuts = LookLetterCuts.cuts((0..<300).map { 10 + $0 % 9 }, letters: 7)
        XCTAssertEqual(cuts.count, 8)
        XCTAssertEqual(cuts, cuts.sorted())
        XCTAssertTrue(zip(cuts, cuts.dropFirst()).allSatisfy { $1 - $0 >= 10 })
        XCTAssertEqual(LookLetterCuts.cuts([0, 0, 0], letters: 4), [0, 3])
        XCTAssertEqual(LookLetterCuts.cuts([0, 9, 9, 0], letters: 4), [1, 3])
    }
}
