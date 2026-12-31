import CoreGraphics

/// Where one side's permanents stand on the board of the new looks, and how large they are (docs/THEMES.md). Numbers only: no
/// look has a say in it, so a fix here reaches every look.
///
/// Caleb's rules (2026-12-31): cards grow to fill the field; at most three rows a side besides the lands; six stand across
/// before a row slides, and a row that slides shows a cut card at its end; every permanent is 4 wide to 5 high.
struct BoardField: Equatable {
    enum Kind: Equatable { case creatures, others, lands }
    enum Seam: Equatable { case top, bottom }
    enum Side: Equatable { case leading, center, trailing }

    /// One run of cards, drawn by BattlefieldRow.
    struct Lane: Equatable {
        let kind: Kind
        /// Where its cards stand, without the room their glow needs.
        let rect: CGRect
        let card: CGSize
        let rows: Int
        /// Between two cards. Below zero they overlap (lands beside artifacts).
        var spacing: CGFloat = BoardField.spacing
        var side: Side = .center
        var slides = false
    }

    struct Rules: Equatable {
        var largest: CGFloat = 118
        var smallest: CGFloat = 56
        var largestLand: CGFloat = 66
        var smallestLand: CGFloat = 34
        /// How far a full side's lands may cover the feet of the row above them.
        var tuck: CGFloat = 24
        /// The least of an overlapped land that shows.
        var landPeek: CGFloat = 24
        var rowGap: CGFloat = 4
        var widestGap: CGFloat = 14

        func scaled(_ factor: CGFloat) -> Rules {
            Rules(largest: largest * factor, smallest: smallest * factor, largestLand: largestLand * factor,
                  smallestLand: smallestLand * factor, tuck: tuck * factor, landPeek: landPeek * factor,
                  rowGap: rowGap * factor, widestGap: widestGap * factor)
        }
    }

    static let ratio: CGFloat = 1.25
    /// BattlefieldRow's own: 8 at each end of a row and 4 between two cards.
    static let padding: CGFloat = 8, spacing: CGFloat = 4
    static let sectionGap: CGFloat = 6
    static let rowLimit = 3

    /// `creatures`, `others` and `lands` are the tiles' widths in cards (BattlefieldRow.arenaTileUnits). `seam` is the edge of
    /// `region` toward the middle of the table: creatures stand there, lands at the far edge.
    static func lanes(in region: CGRect, seam: Seam, creatures: [CGFloat], others: [CGFloat], lands: [CGFloat],
                      rules: Rules = Rules()) -> [Lane] {
        guard region.width > 2 * padding, region.height > 0 else { return [] }
        var best: Plan?
        for plan in plans(creatures: creatures, others: others, lands: lands, size: region.size, rules: rules)
        where best.map({ plan.score > $0.score + 0.5 }) ?? true { best = plan }
        return best.map { place($0, in: region, seam: seam, rules: rules) } ?? []
    }

    // MARK: Choosing

    /// One way to share the field out. Heights are cards only.
    private struct Plan {
        var creature: Fit?
        var other: Fit?
        /// The others stand at the end of the creatures' row.
        var merged = false
        /// The lands stand at the end of the others' row.
        var shared = false
        var land: Fit?
        var tuck: CGFloat = 0
        var score: CGFloat = 0
    }

    private struct Fit {
        var card: CGFloat
        var rows = 1
        var width: CGFloat
        var spacing = BoardField.spacing
        var slides = false
        /// Cards in view.
        var seen: CGFloat
        var height: CGFloat { CGFloat(rows) * card * ratio }
    }

    private static func plans(creatures: [CGFloat], others: [CGFloat], lands: [CGFloat], size: CGSize, rules: Rules) -> [Plan] {
        var found: [Plan] = []
        let creatureRows = creatures.isEmpty ? [0] : creatures.count > 1 ? [1, 2] : [1]
        let otherRows = others.isEmpty ? [0] : others.count > 1 ? [1, 2] : [1]
        for c in creatureRows {
            for o in otherRows where c + o <= rowLimit {
                for shared in [false, true] where !shared || (o == 1 && !lands.isEmpty) {
                    if let plan = stacked(creatures, c, others, o, lands, shared: shared, size: size, rules: rules) { found.append(plan) }
                }
            }
        }
        if !creatures.isEmpty, !others.isEmpty, let plan = merged(creatures, others, lands, size: size, rules: rules) { found.append(plan) }
        return found
    }

    private static func stacked(_ creatures: [CGFloat], _ c: Int, _ others: [CGFloat], _ o: Int, _ lands: [CGFloat], shared: Bool,
                                size: CGSize, rules: Rules) -> Plan? {
        var plan = Plan()
        plan.creature = c == 0 ? nil : fit(creatures, rows: c, width: size.width, largest: rules.largest, rules: rules)
        let otherCap = min(rules.largest * 0.82, plan.creature?.card ?? rules.largest)
        plan.shared = shared
        if o > 0 {
            plan.other = fit(others, rows: o, width: size.width, largest: max(otherCap, rules.smallest), rules: rules)
            if shared, plan.other?.slides == true { return nil }
        }
        if !lands.isEmpty, !shared { plan.land = strip(lands, card: rules.largestLand, width: size.width, rules: rules) }
        let gaps = CGFloat(max(c + o - 1, 0) + (plan.land == nil || c + o == 0 ? 0 : 1)) * rules.rowGap
        func rowsHeight() -> CGFloat { (plan.creature?.height ?? 0) + (plan.other?.height ?? 0) }

        // Too high: the lands give way first, then they tuck under the last row, then every row shrinks alike.
        if let land = plan.land {
            let room = size.height - rowsHeight() - gaps
            if land.height > room {
                plan.land = strip(lands, card: max(rules.smallestLand, room / ratio), width: size.width, rules: rules)
                if c + o > 0 { plan.tuck = min(rules.tuck, max(0, (plan.land?.height ?? 0) - room)) }
            }
        }
        let room = size.height - gaps - (plan.land?.height ?? 0) + plan.tuck
        if rowsHeight() > room, rowsHeight() > 0 {
            let factor = room / rowsHeight()
            plan.creature = plan.creature.map { shrink($0, by: factor, units: creatures, width: size.width) }
            plan.other = plan.other.map { shrink($0, by: factor, units: others, width: size.width) }
        }
        if shared, let other = plan.other {
            let card = min(rules.largestLand, other.card * 0.8)
            let left = size.width - other.width - sectionGap
            guard let land = fan(lands, card: card, width: left, rules: rules) else { return nil }
            plan.land = land
        }
        plan.score = score(plan, rules: rules)
        return plan
    }

    private static func merged(_ creatures: [CGFloat], _ others: [CGFloat], _ lands: [CGFloat], size: CGSize, rules: Rules) -> Plan? {
        let small: CGFloat = 0.82
        let units = creatures.reduce(0, +) + others.reduce(0, +) * small
        let fixed = 4 * padding + CGFloat(creatures.count - 1 + others.count - 1) * spacing
        var card = min(rules.largest, (size.width - fixed) / units)
        var plan = Plan()
        plan.merged = true
        if !lands.isEmpty {
            plan.land = strip(lands, card: rules.largestLand, width: size.width, rules: rules)
            let room = size.height - card * ratio - rules.rowGap
            if let land = plan.land, land.height > room {
                plan.land = strip(lands, card: max(rules.smallestLand, room / ratio), width: size.width, rules: rules)
            }
        }
        card = min(card, (size.height - (plan.land.map { $0.height + rules.rowGap } ?? 0)) / ratio)
        guard card * small >= rules.smallest else { return nil }
        plan.creature = Fit(card: card, width: rowWidth(creatures, card: card), seen: CGFloat(creatures.count))
        plan.other = Fit(card: card * small, width: rowWidth(others, card: card * small), seen: CGFloat(others.count))
        plan.score = score(plan, rules: rules)
        return plan
    }

    /// What a player gets to see: the area of the cards in view, creatures first. Cards under the least size cost dearly.
    private static func score(_ plan: Plan, rules: Rules) -> CGFloat {
        func area(_ fit: Fit?, _ weight: CGFloat) -> CGFloat {
            guard let fit else { return 0 }
            return fit.seen * fit.card * fit.card * weight * (fit.card < rules.smallest * 0.985 ? 0.35 : 1)
        }
        let land = plan.land.map { $0.seen * $0.card * $0.card * 0.25 } ?? 0
        return (area(plan.creature, 1.3) + area(plan.other, 1) + land) / 100
    }

    // MARK: Fitting

    static func rowWidth(_ units: [CGFloat], card: CGFloat, spacing: CGFloat = BoardField.spacing) -> CGFloat {
        2 * padding + units.reduce(0, +) * card + CGFloat(max(units.count - 1, 0)) * spacing
    }

    private static func fit(_ units: [CGFloat], rows: Int, width: CGFloat, largest: CGFloat, rules: Rules) -> Fit {
        let split = ArenaRowFit.rows(units, count: rows)
        let card = split.map { (width - rowWidth($0, card: 0)) / max($0.reduce(0, +), 1) }.min() ?? largest
        if card >= rules.smallest {
            let card = min(card, largest)
            return Fit(card: card, rows: rows, width: split.map { rowWidth($0, card: card) }.max() ?? 0, seen: CGFloat(units.count))
        }
        // It slides: as many as stand whole at the least size, and a cut one that says there is more.
        let shown = sliding(width: width, least: rules.smallest)
        return Fit(card: shown.card, rows: rows, width: width, slides: true, seen: CGFloat(rows) * shown.count)
    }

    /// Whole cards plus 0.55 of the next.
    static func sliding(width: CGFloat, least: CGFloat) -> (card: CGFloat, count: CGFloat) {
        let whole = max(1, ((width - padding) / (least + spacing) - 0.55).rounded(.down))
        return ((width - padding - whole * spacing) / (whole + 0.55), whole + 0.55)
    }

    private static func shrink(_ fit: Fit, by factor: CGFloat, units: [CGFloat], width: CGFloat) -> Fit {
        var fit = fit
        fit.card *= factor
        if fit.slides {
            fit.seen = min(CGFloat(units.count), CGFloat(fit.rows) * (width - padding) / (fit.card + spacing))
            fit.slides = ArenaRowFit.rows(units, count: fit.rows).contains { rowWidth($0, card: fit.card) > width }
        }
        fit.width = min(width, ArenaRowFit.rows(units, count: fit.rows).map { rowWidth($0, card: fit.card) }.max() ?? 0)
        return fit
    }

    /// The lands' own strip: beside each other while they fit, then over each other, then sliding.
    private static func strip(_ units: [CGFloat], card: CGFloat, width: CGFloat, rules: Rules) -> Fit {
        if let fit = fan(units, card: card, width: width, rules: rules) { return fit }
        let peek = rules.landPeek + spacing
        return Fit(card: card, width: width, spacing: rules.landPeek - card, slides: true, seen: max(1, (width - card) / peek))
    }

    private static func fan(_ units: [CGFloat], card: CGFloat, width: CGFloat, rules: Rules) -> Fit? {
        let whole = rowWidth(units, card: card)
        if whole <= width { return Fit(card: card, width: whole, seen: CGFloat(units.count)) }
        guard units.count > 1 else { return nil }
        let gap = spacing - (whole - width) / CGFloat(units.count - 1)
        guard card + gap >= rules.landPeek else { return nil }
        return Fit(card: card, width: width, spacing: gap, seen: CGFloat(units.count) * max(0.4, (card + gap) / card))
    }

    // MARK: Placing

    private static func place(_ plan: Plan, in region: CGRect, seam: Seam, rules: Rules) -> [Lane] {
        var heights: [CGFloat] = []
        if let creature = plan.creature { heights.append(creature.height + CGFloat(creature.rows - 1) * rules.rowGap) }
        if let other = plan.other, !plan.merged { heights.append(other.height + CGFloat(other.rows - 1) * rules.rowGap) }
        let ownLand = plan.shared ? nil : plan.land
        let used = heights.reduce(0, +) + (ownLand?.height ?? 0) - plan.tuck
        let gapCount = CGFloat(max(heights.count - 1, 0) + (ownLand == nil || heights.isEmpty ? 0 : 1))
        let spare = max(0, region.height - used)
        let gap = gapCount > 0 ? min(rules.widestGap, spare / gapCount) : 0
        var lanes: [Lane] = []
        /// `depth` runs from the seam outward.
        func lane(_ kind: Kind, _ fit: Fit, depth: CGFloat, height: CGFloat, x: CGFloat, width: CGFloat, side: Side) -> Lane {
            let y = seam == .top ? region.minY + depth : region.maxY - depth - height
            return Lane(kind: kind, rect: CGRect(x: x, y: y, width: width, height: height), card: CGSize(width: fit.card, height: fit.card * ratio),
                        rows: fit.rows, spacing: fit.spacing, side: side, slides: fit.slides)
        }
        var depth: CGFloat = 0
        if let creature = plan.creature {
            let height = heights[0]
            if plan.merged, let other = plan.other {
                let free = max(0, region.width - creature.width - other.width)
                lanes.append(lane(.creatures, creature, depth: 0, height: height, x: region.minX, width: creature.width + free / 2, side: .center))
                lanes.append(lane(.others, other, depth: 0, height: other.height, x: region.minX + creature.width + free / 2,
                                  width: other.width + free / 2, side: .center))
            } else {
                lanes.append(lane(.creatures, creature, depth: 0, height: height, x: region.minX, width: region.width, side: .center))
            }
            depth = height + gap
        }
        if let other = plan.other, !plan.merged {
            let height = heights[heights.count - 1]
            if plan.shared, let land = plan.land {
                let free = max(0, region.width - other.width - land.width - sectionGap)
                lanes.append(lane(.others, other, depth: depth, height: height, x: region.minX, width: other.width + free / 2, side: .leading))
                lanes.append(lane(.lands, land, depth: depth + (height - land.height) / 2, height: land.height,
                                  x: region.maxX - land.width - free / 2, width: land.width + free / 2, side: .trailing))
            } else {
                lanes.append(lane(.others, other, depth: depth, height: height, x: region.minX, width: region.width, side: .center))
            }
            depth += height + gap
        }
        if let land = ownLand {
            // At the far edge, but no farther from the cards than the widest gap.
            let start = max(0, (heights.isEmpty ? region.height - land.height : depth) - plan.tuck)
            lanes.append(lane(.lands, land, depth: min(start, region.height - land.height), height: land.height, x: region.minX,
                              width: region.width, side: .center))
        }
        return lanes
    }
}
