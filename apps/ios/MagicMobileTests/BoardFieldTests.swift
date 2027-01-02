import XCTest
@testable import MagicMobile

/// The new looks' shared board layout (Looks/BoardField.swift), on a 390 × 844 screen: your side 413...660, theirs 110...358.
final class BoardFieldTests: XCTestCase {
    private let yours = CGRect(x: 0, y: 413, width: 390, height: 247)
    private let theirs = CGRect(x: 0, y: 110, width: 390, height: 248)
    private func ones(_ count: Int) -> [CGFloat] { Array(repeating: 1, count: count) }
    private func lane(_ kind: BoardField.Kind, _ lanes: [BoardField.Lane]) throws -> BoardField.Lane { try XCTUnwrap(lanes.first { $0.kind == kind }) }

    func testAFewCreaturesStandLarge() throws {
        let lanes = BoardField.lanes(in: yours, seam: .top, creatures: ones(2), others: [], lands: ones(4))
        XCTAssertGreaterThan(try lane(.creatures, lanes).card.width, 110)
        XCTAssertEqual(try lane(.creatures, lanes).rect.minY, 413, "creatures stand at the middle of the table")
    }

    func testFourCreaturesAndTwoArtifactsShareTheFieldAsDrawn() throws {
        let lanes = BoardField.lanes(in: yours, seam: .top, creatures: ones(4), others: ones(2), lands: ones(6))
        let creatures = try lane(.creatures, lanes), others = try lane(.others, lanes), lands = try lane(.lands, lanes)
        XCTAssertEqual(creatures.card.width, 90, accuracy: 3)
        XCTAssertGreaterThan(others.card.width, 80)
        XCTAssertGreaterThan(lands.rect.minX, others.rect.minX, "lands stand beside the artifacts")
        XCTAssertLessThan(lands.spacing, 0, "and lie over each other")
    }

    func testAFullSideHasThreeRowsOfSixAndItsLands() throws {
        for (region, seam) in [(yours, BoardField.Seam.top), (theirs, .bottom)] {
            let lanes = BoardField.lanes(in: region, seam: seam, creatures: ones(12), others: ones(6), lands: ones(6))
            let creatures = try lane(.creatures, lanes), others = try lane(.others, lanes)
            XCTAssertEqual(creatures.rows, 2)
            XCTAssertEqual(others.rows, 1)
            XCTAssertGreaterThan(creatures.card.width, 55)
            XCTAssertFalse(creatures.slides || others.slides)
            let lands = try lane(.lands, lanes)
            XCTAssertEqual(lands.card.width, others.card.width, accuracy: 0.5, "lands keep the columns")
            XCTAssertGreaterThan(lands.behind, 0, "behind the row in front")
            XCTAssertGreaterThanOrEqual(lands.card.height - lands.behind, 25.9, "and still to be seen and tapped")
            XCTAssertEqual(lanes.first?.kind, .lands, "drawn first, so the row in front covers them")
        }
    }

    func testSevenCreaturesStandInTwoRowsRatherThanSlide() throws {
        let creatures = try lane(.creatures, BoardField.lanes(in: yours, seam: .top, creatures: ones(7), others: ones(7), lands: ones(5)))
        XCTAssertEqual(creatures.rows, 2)
        XCTAssertFalse(creatures.slides)
    }

    func testEighteenCreaturesStandInThreeRowsOfSix() throws {
        for (region, seam) in [(yours, BoardField.Seam.top), (theirs, .bottom)] {
            let creatures = try lane(.creatures, BoardField.lanes(in: region, seam: seam, creatures: ones(18), others: [], lands: ones(14)))
            XCTAssertEqual(creatures.rows, 3)
            XCTAssertFalse(creatures.slides)
            XCTAssertGreaterThan(creatures.card.width, 53)
        }
        XCTAssertEqual(ArenaRowFit.split(Array(1...14), count: 3), [[1, 2, 3, 4, 5], [6, 7, 8, 9, 10], [11, 12, 13, 14]])
        XCTAssertEqual(ArenaRowFit.split([1, 2], count: 3), [[1], [2]])
        XCTAssertEqual(ArenaRowFit.split([Int](), count: 2), [[]])
    }

    /// Seven across come a little under the least size instead of one being cut off at the edge (pictures, 2027-01-01).
    func testFourteenCreaturesBesideAnArtifactAreAllInView() throws {
        for (width, scale) in [(CGFloat(390), CGFloat(1)), (440, 1.13)] {
            let region = CGRect(x: 0, y: 413, width: width, height: 247 * scale)
            let creatures = try lane(.creatures, BoardField.lanes(in: region, seam: .top, creatures: ones(14), others: ones(1), lands: ones(6), rules: BoardField.Rules().scaled(scale)))
            XCTAssertEqual(creatures.rows, 2)
            XCTAssertFalse(creatures.slides, "\(width) wide")
        }
    }

    func testABiggerSideSlidesAndCutsItsLastCard() throws {
        let creatures = try lane(.creatures, BoardField.lanes(in: yours, seam: .top, creatures: ones(20), others: ones(9), lands: ones(9)))
        XCTAssertTrue(creatures.slides)
        let across = (390 - BoardField.padding) / (creatures.card.width + BoardField.spacing)
        XCTAssertEqual(across.truncatingRemainder(dividingBy: 1), 0.5, accuracy: 0.25, "the last card in view is cut")
    }

    /// With the phone on its side one creature and one artifact stand together in the middle, not at the two ends of a wide field.
    func testSidewaysTheRowKeepsTogetherInTheMiddle() throws {
        let field = CGRect(x: 76, y: 214, width: 614, height: 148)
        let lanes = BoardField.lanes(in: field, seam: .top, creatures: [1], others: [1], lands: [1, 1, 1, 1], rules: .sideways)
        let creature = try XCTUnwrap(lanes.first { $0.kind == .creatures }), other = try XCTUnwrap(lanes.first { $0.kind == .others })
        let left = creature.rect.maxX - BoardField.padding - creature.card.width, right = other.rect.minX + BoardField.padding + other.card.width
        XCTAssertEqual((left + right) / 2, field.midX, accuracy: 0.5)
        XCTAssertLessThanOrEqual(other.rect.minX - creature.rect.maxX, 22.5)
        XCTAssertEqual(try XCTUnwrap(lanes.first { $0.kind == .lands }).behind, 0, "the lands show whole")
    }

    /// Tuck Lands off (Caleb, 2027-01-01): however full the side, its lands stand whole in a row of their own and every other card is in view.
    func testUntuckedLandsAlwaysStandWhole() throws {
        var rules = BoardField.Rules()
        rules.tucksLands = false
        let region = CGRect(x: 0, y: 411, width: 390, height: 249)
        for (creatures, others, lands) in [(2, 5, 3), (6, 6, 8), (12, 0, 10), (12, 6, 8), (18, 0, 6), (1, 1, 1), (7, 11, 14)] {
            let lanes = BoardField.lanes(in: region, seam: .top, creatures: Array(repeating: 1, count: creatures), others: Array(repeating: 1, count: others),
                                         lands: Array(repeating: 1, count: lands), rules: rules)
            let land = try XCTUnwrap(lanes.first { $0.kind == .lands }), rest = lanes.filter { $0.kind != .lands }
            XCTAssertEqual(land.behind, 0, "\(creatures)/\(others)/\(lands)")
            XCTAssertGreaterThanOrEqual(land.card.width, 40 - 0.01)
            XCTAssertTrue(region.insetBy(dx: 0, dy: -0.5).contains(land.rect), "\(land.rect)")
            for lane in rest {
                XCTAssertGreaterThanOrEqual(lane.card.width, 45, "\(creatures)/\(others)/\(lands)")
                if lane.rect.maxX > land.rect.minX + 1, lane.rect.minX < land.rect.maxX - 1 { XCTAssertFalse(lane.rect.insetBy(dx: 0, dy: 0.5).intersects(land.rect), "\(lane.rect) \(land.rect)") }
            }
        }
    }

    func testAnEmptySideAndOnlyLands() throws {
        XCTAssertTrue(BoardField.lanes(in: yours, seam: .top, creatures: [], others: [], lands: []).isEmpty)
        let lands = try lane(.lands, BoardField.lanes(in: yours, seam: .top, creatures: [], others: [], lands: ones(3)))
        XCTAssertEqual(lands.card.width, 66)
        XCTAssertEqual(lands.rect.maxY, yours.maxY, accuracy: 0.5, "lands stand by their player")
    }

    /// Every side up to 24 creatures, 14 others and 14 land piles, on three phones: nothing leaves the field, rows never cover
    /// each other, only lands stand behind one, every permanent is 4 : 5, and what doesn't slide fits.
    func testNoSideEverBreaksTheRules() {
        for (width, scale) in [(CGFloat(375), CGFloat(0.79)), (390, 1), (440, 1.13)] {
            let rules = BoardField.Rules().scaled(scale)
            let region = CGRect(x: 0, y: 400, width: width, height: 247 * scale)
            for c in 0...24 { for o in 0...14 { for l in 0...14 {
                for seam in [BoardField.Seam.top, .bottom] {
                    let units = (ones(c).enumerated().map { $0.offset % 5 == 4 ? 1.3 : $0.element }, ones(o), ones(l).map { $0 * 1.12 })
                    let lanes = BoardField.lanes(in: region, seam: seam, creatures: units.0, others: units.1, lands: units.2, rules: rules)
                    let note = "\(c) creatures, \(o) others, \(l) lands, \(Int(width)) wide"
                    guard lanes.count == [c, o, l].filter({ $0 > 0 }).count else { return XCTFail("a lane is missing: \(note)") }
                    for lane in lanes {
                        let all = lane.kind == .creatures ? units.0 : lane.kind == .others ? units.1 : units.2
                        guard region.insetBy(dx: -0.5, dy: -0.5).contains(lane.rect) else { return XCTFail("\(lane.kind) leaves the field: \(note) \(lane.rect)") }
                        guard abs(lane.card.height - lane.card.width * 1.25) < 0.01 else { return XCTFail("shape: \(note)") }
                        let widest = ArenaRowFit.rows(all, count: lane.rows).map { BoardField.rowWidth($0, card: lane.card.width, spacing: lane.spacing) }.max() ?? 0
                        guard lane.slides || widest <= lane.rect.width + 0.5 else { return XCTFail("\(lane.kind) cut without sliding: \(note) \(widest) in \(lane.rect.width)") }
                        guard CGFloat(lane.rows) * lane.card.height <= lane.rect.height + 0.5 else { return XCTFail("\(lane.kind) taller than its lane: \(note)") }
                        guard lane.card.width >= (lane.kind == .lands ? 39.9 : 44) * scale else { return XCTFail("\(lane.kind) too small, \(lane.card.width): \(note)") }
                    }
                    for (i, a) in lanes.enumerated() { for b in lanes.dropFirst(i + 1) {
                        let cover = a.rect.intersection(b.rect)
                        let allowed = max(a.behind, b.behind) + 0.5
                        guard cover.isNull || cover.width < 0.5 || cover.height <= allowed else { return XCTFail("\(a.kind) and \(b.kind) overlap by \(cover.height): \(note)") }
                    } }
                }
            } } }
        }
    }

    /// Modern is where everyone starts and what stands in for a look the player doesn't have. Today's own look is put away.
    func testAStoredLookThePlayerDoesNotHaveShowsAsModern() {
        XCTAssertEqual(AppLook.defaultValue, "modern")
        XCTAssertEqual(AppLook.resolved(nil, open: AppLook.free), .modern)
        XCTAssertEqual(AppLook.resolved("ink", open: AppLook.free), .ink)
        XCTAssertEqual(AppLook.resolved("tavern", open: AppLook.free), .modern)
        XCTAssertEqual(AppLook.resolved("tavern", open: AppLook.free.union([.tavern])), .tavern)
        XCTAssertEqual(AppLook.resolved("today", open: AppLook.built), .modern)
        XCTAssertEqual(AppLook.resolved("something new", open: AppLook.built), .modern)
        XCTAssertEqual(AppLook.offered(), [.modern, .ink, .arcana, .tavern, .ember, .observatory, .gate])
        XCTAssertEqual(AppLook.offered(built: [.today, .gate, .modern]), [.today, .modern, .gate])
    }

    /// Until the player chooses, today's look keeps its own cards and the new looks the printed ones; a choice holds in every look.
    func testTheCardDesignIsOneChoiceForEveryLook() {
        XCTAssertEqual(AppLook.allCases.filter { CardDesign.look.fullArt($0) }, [.today])
        XCTAssertEqual(AppLook.allCases.filter { CardDesign.fullArt.fullArt($0) }, AppLook.allCases)
        XCTAssertEqual(AppLook.allCases.filter { CardDesign.printed.fullArt($0) }, [])
    }

    /// A land's border shows what it makes: several is `many` (white), nothing is `none` (grey).
    func testALandShowsWhatItMakes() {
        func land(_ name: String, _ type: String, _ text: String?) -> LookTint { LookTint(card: CardIdentity(name: name, typeLine: type, oracleText: text)) }
        XCTAssertEqual(land("Plains", "Basic Land — Plains", "({T}: Add {W}.)"), LookTint.white)
        XCTAssertEqual(land("Swamp", "Basic Land — Swamp", nil), LookTint.black)
        XCTAssertEqual(land("Breeding Pool", "Land — Forest Island", nil), LookTint.many)
        XCTAssertEqual(land("Command Tower", "Land", "{T}: Add one mana of any color in your commander's color identity."), LookTint.many)
        XCTAssertEqual(land("Castle Garenbrig", "Land", "{T}: Add {G}.\n{2}{G}{G}, {T}: Add six {G}."), LookTint.green)
        XCTAssertEqual(land("Temple Garden", "Land", "{T}: Add {G} or {W}."), LookTint.many)
        XCTAssertEqual(land("Reliquary Tower", "Land", "You have no maximum hand size.\n{T}: Add {C}."), LookTint.none)
        XCTAssertEqual(land("Polluted Delta", "Land", "{T}, Pay 1 life, Sacrifice this land: Search your library for an Island or Swamp card, put it onto the battlefield, then shuffle."), LookTint.many)
        XCTAssertEqual(land("Evolving Wilds", "Land", "{T}, Sacrifice this land: Search your library for a basic land card, put it onto the battlefield tapped, then shuffle."), LookTint.many)
        XCTAssertEqual(LookTint(card: CardIdentity(name: "Sol Ring", typeLine: "Artifact", oracleText: "{T}: Add {C}{C}.", manaCost: "{1}")), LookTint.none)
        XCTAssertEqual(LookTint(card: CardIdentity(name: "Atraxa", typeLine: "Legendary Creature", oracleText: nil, manaCost: "{G}{W}{U}{B}")), LookTint.many)
    }
}
