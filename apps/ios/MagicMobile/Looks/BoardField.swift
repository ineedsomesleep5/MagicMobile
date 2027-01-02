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
        /// How much of its height lies behind the row in front of it, at the seam's side (a full side's lands).
        var behind: CGFloat = 0
    }

    struct Rules: Equatable {
        var largest: CGFloat = 118
        var smallest: CGFloat = 56
        var largestLand: CGFloat = 66
        var smallestLand: CGFloat = 40
        /// On a full side the lands stand behind the row in front, and at least this much of each looks out.
        var landShow: CGFloat = 26
        /// The least of an overlapped land that shows.
        var landPeek: CGFloat = 24
        var rowGap: CGFloat = 4
        var widestGap: CGFloat = 14
        /// The creatures and what stands beside them keep together in the middle, at most this far apart. Nil shares the row out between them.
        var beside: CGFloat?
        /// A crowded side's lands may stand behind the row in front, so the cards stay larger (TuckLandsToggle). Otherwise they always
        /// keep a row of their own, whole, and the cards make room.
        var tucksLands = true

        /// The phone on its side: one row of creatures and the lands whole under them, large enough to read.
        static let sideways = Rules(largest: 76, smallest: 54, largestLand: 58, smallestLand: 46, landShow: 34, beside: 22)

        func scaled(_ factor: CGFloat) -> Rules {
            Rules(largest: largest * factor, smallest: smallest * factor, largestLand: largestLand * factor,
                  smallestLand: smallestLand * factor, landShow: landShow * factor, landPeek: landPeek * factor,
                  rowGap: rowGap * factor, widestGap: widestGap * factor, beside: beside.map { $0 * factor }, tucksLands: tucksLands)
        }
    }

    static let ratio: CGFloat = 1.25
    /// BattlefieldRow's own: 8 at each end of a row and 4 between two cards.
    static let padding: CGFloat = 8, spacing: CGFloat = 4
    static let sectionGap: CGFloat = 6
    static let rowLimit = 3
    /// How far under the least size a row's cards may go before it slides instead.
    static let closer: CGFloat = 0.87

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
        /// How much of the lands is behind the last row.
        var behind: CGFloat = 0
        var score: CGFloat = 0
    }

    private struct Fit {
        var card: CGFloat
        var rows = 1
        var width: CGFloat
        var spacing = BoardField.spacing
        var slides = false
        /// Cards in view, of all of them.
        var seen: CGFloat
        var all: CGFloat
        var height: CGFloat { CGFloat(rows) * card * ratio }
    }

    private static func plans(creatures: [CGFloat], others: [CGFloat], lands: [CGFloat], size: CGSize, rules: Rules) -> [Plan] {
        var found: [Plan] = []
        /// A third row once two of six are full.
        func rows(_ cards: [CGFloat]) -> [Int] { cards.isEmpty ? [0] : cards.count > 12 ? [1, 2, 3] : cards.count > 1 ? [1, 2] : [1] }
        let creatureRows = rows(creatures), otherRows = rows(others)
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
        let gaps = CGFloat(max(c + o - 1, 0)) * rules.rowGap
        func rowsHeight() -> CGFloat { (plan.creature?.height ?? 0) + (plan.other?.height ?? 0) }

        // Too high: the lands give way a little, then they stand behind the last row, then the largest cards come down.
        var landTakes = plan.land.map { $0.height + (c + o > 0 ? rules.rowGap : 0) } ?? 0
        if let land = plan.land {
            let room = size.height - rowsHeight() - gaps - (c + o > 0 ? rules.rowGap : 0)
            if land.height > room, !rules.tucksLands, c + o > 0 {
                // Three rows leave them only the least size.
                let least = c + o < rowLimit ? max(rules.smallestLand, min(rules.largestLand, rules.smallestLand * 1.2)) : rules.smallestLand
                let whole = strip(lands, card: max(least, room / ratio), width: size.width, rules: rules)
                plan.land = whole
                landTakes = whole.height + rules.rowGap
            } else if land.height > room, c + o == 0 || room >= rules.smallestLand * ratio {
                plan.land = strip(lands, card: max(rules.smallestLand, room / ratio), width: size.width, rules: rules)
                landTakes = room + rules.rowGap
            } else if land.height > room {
                landTakes = max(rules.landShow, room + rules.rowGap)
                plan.behind = 1
            }
        }
        let room = size.height - gaps - landTakes
        if rowsHeight() > room, rowsHeight() > 0 {
            let most = cap([plan.creature, plan.other].compactMap { $0 }, height: room)
            plan.creature = plan.creature.map { limit($0, to: most, units: creatures, width: size.width) }
            plan.other = plan.other.map { limit($0, to: most, units: others, width: size.width) }
        }
        if plan.behind > 0, let front = plan.other ?? plan.creature {
            let land = strip(lands, card: min(rules.largestLand, max(front.card, rules.smallestLand)), width: size.width, rules: rules)
            plan.land = land
            plan.behind = max(0, land.height - landTakes)
        }
        if shared, let other = plan.other {
            let card = min(rules.largestLand, other.card * 0.8)
            let left = size.width - other.width - sectionGap
            // Smaller before they hide each other.
            let most = (left - 2 * padding - CGFloat(lands.count - 1) * rules.landPeek) / max(lands.reduce(0, +) - CGFloat(lands.count - 1), 1)
            guard most >= rules.smallestLand, let land = fan(lands, card: min(card, most), width: left, rules: rules) else { return nil }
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
        plan.creature = Fit(card: card, width: rowWidth(creatures, card: card), seen: CGFloat(creatures.count), all: CGFloat(creatures.count))
        plan.other = Fit(card: card * small, width: rowWidth(others, card: card * small), seen: CGFloat(others.count), all: CGFloat(others.count))
        plan.score = score(plan, rules: rules)
        return plan
    }

    /// What a player gets to see: the area of the cards in view, creatures first. A card that has to be slid into view and cards
    /// under the least size cost dearly.
    private static func score(_ plan: Plan, rules: Rules) -> CGFloat {
        func area(_ fit: Fit?, _ weight: CGFloat) -> CGFloat {
            guard let fit else { return 0 }
            // Three rows over whole lands come out a little under the least size: still better than cards out of sight.
            let least = rules.smallest * (rules.tucksLands ? 0.96 : 0.82)
            return fit.seen * min(1, fit.seen / max(fit.all, 1)) * fit.card * fit.card * weight * (fit.card < least ? 0.35 : 1)
        }
        let land = plan.land.map { $0.seen * $0.card * $0.card * (rules.tucksLands ? 0.12 : 0.3) } ?? 0
        // Lands behind a row are the last resort.
        return (area(plan.creature, 1.3) + area(plan.other, 1) + land) / 100 * (plan.behind > 0 ? 0.94 : 1)
    }

    // MARK: Fitting

    static func rowWidth(_ units: [CGFloat], card: CGFloat, spacing: CGFloat = BoardField.spacing) -> CGFloat {
        2 * padding + units.reduce(0, +) * card + CGFloat(max(units.count - 1, 0)) * spacing
    }

    private static func fit(_ units: [CGFloat], rows: Int, width: CGFloat, largest: CGFloat, rules: Rules) -> Fit {
        let split = ArenaRowFit.rows(units, count: rows)
        let card = split.map { (width - rowWidth($0, card: 0)) / max($0.reduce(0, +), 1) }.min() ?? largest
        // Eight across a phone come out a little under the least size: all of them in view, rather than one cut off at the edge.
        if card >= rules.smallest * closer {
            let card = min(card, largest)
            return Fit(card: card, rows: rows, width: split.map { rowWidth($0, card: card) }.max() ?? 0, seen: CGFloat(units.count),
                       all: CGFloat(units.count))
        }
        // It slides: as many as stand whole at the least size, and a cut one that says there is more.
        let shown = sliding(width: width, least: rules.smallest)
        return Fit(card: shown.card, rows: rows, width: width, slides: true, seen: CGFloat(rows) * shown.count, all: CGFloat(units.count))
    }

    /// Whole cards plus 0.55 of the next, no smaller than `least`.
    static func sliding(width: CGFloat, least: CGFloat) -> (card: CGFloat, count: CGFloat) {
        let whole = max(1, ((width - padding - 0.55 * least) / (least + spacing)).rounded(.down))
        return ((width - padding - whole * spacing) / (whole + 0.55), whole + 0.55)
    }

    /// The card size at which these rows together are `height` high: the largest come down to the next, then all together.
    private static func cap(_ fits: [Fit], height: CGFloat) -> CGFloat {
        var room = height / ratio, rows = fits.reduce(0) { $0 + $1.rows }
        for fit in fits.sorted(by: { $0.card < $1.card }) {
            if fit.card * CGFloat(rows) >= room { break }
            room -= fit.card * CGFloat(fit.rows)
            rows -= fit.rows
        }
        return room / CGFloat(max(rows, 1))
    }

    private static func limit(_ fit: Fit, to most: CGFloat, units: [CGFloat], width: CGFloat) -> Fit {
        guard fit.card > most else { return fit }
        var fit = fit
        let split = ArenaRowFit.rows(units, count: fit.rows)
        if fit.slides, split.contains(where: { rowWidth($0, card: most) > width }) {
            // Still too long: one more card in view, so the last one is still cut.
            var whole = max(1, fit.seen / CGFloat(fit.rows) - 0.55).rounded(.down)
            while (width - padding - whole * spacing) / (whole + 0.55) > most { whole += 1 }
            fit.card = (width - padding - whole * spacing) / (whole + 0.55)
            fit.seen = min(CGFloat(units.count), CGFloat(fit.rows) * (whole + 0.55))
            fit.slides = split.contains { rowWidth($0, card: fit.card) > width }
        } else {
            fit.card = most
            fit.slides = false
            fit.seen = CGFloat(units.count)
        }
        fit.width = min(width, split.map { rowWidth($0, card: fit.card) }.max() ?? 0)
        return fit
    }

    /// The lands' own strip: beside each other while they fit, then over each other, then sliding.
    private static func strip(_ units: [CGFloat], card: CGFloat, width: CGFloat, rules: Rules) -> Fit {
        if let fit = fan(units, card: card, width: width, rules: rules) { return fit }
        let peek = rules.landPeek + spacing
        return Fit(card: card, width: width, spacing: rules.landPeek - card, slides: true, seen: max(1, (width - card) / peek),
                   all: CGFloat(units.count))
    }

    private static func fan(_ units: [CGFloat], card: CGFloat, width: CGFloat, rules: Rules) -> Fit? {
        let whole = rowWidth(units, card: card)
        if whole <= width { return Fit(card: card, width: whole, seen: CGFloat(units.count), all: CGFloat(units.count)) }
        guard units.count > 1 else { return nil }
        let gap = spacing - (whole - width) / CGFloat(units.count - 1)
        guard card + gap >= rules.landPeek else { return nil }
        return Fit(card: card, width: width, spacing: gap, seen: CGFloat(units.count) * max(0.4, (card + gap) / card),
                   all: CGFloat(units.count))
    }

    // MARK: Placing

    private static func place(_ plan: Plan, in region: CGRect, seam: Seam, rules: Rules) -> [Lane] {
        var heights: [CGFloat] = []
        if let creature = plan.creature { heights.append(creature.height + CGFloat(creature.rows - 1) * rules.rowGap) }
        if let other = plan.other, !plan.merged { heights.append(other.height + CGFloat(other.rows - 1) * rules.rowGap) }
        let ownLand = plan.shared ? nil : plan.land
        let used = heights.reduce(0, +) + (ownLand?.height ?? 0) - plan.behind
        let gapCount = CGFloat(max(heights.count - 1, 0) + (ownLand == nil || heights.isEmpty || plan.behind > 0 ? 0 : 1))
        let spare = max(0, region.height - used)
        let gap = gapCount > 0 ? min(rules.widestGap, spare / gapCount) : 0
        var lanes: [Lane] = []
        /// `depth` runs from the seam outward.
        func lane(_ kind: Kind, _ fit: Fit, depth: CGFloat, height: CGFloat, x: CGFloat, width: CGFloat, side: Side) -> Lane {
            let y = seam == .top ? region.minY + depth : region.maxY - depth - height
            return Lane(kind: kind, rect: CGRect(x: x, y: y, width: width, height: height), card: CGSize(width: fit.card, height: fit.card * ratio),
                        rows: fit.rows, spacing: fit.spacing, side: side, slides: fit.slides)
        }
        /// `depth` is where the next row starts, `edge` where the last one ended.
        var depth: CGFloat = 0, edge: CGFloat = 0
        if let creature = plan.creature {
            let height = heights[0]
            if plan.merged, let other = plan.other {
                let free = max(0, region.width - creature.width - other.width), apart = rules.beside.map { min($0, free) }
                let lead = creature.width + (free - (apart ?? 0)) / 2, tail = other.width + (free - (apart ?? 0)) / 2
                lanes.append(lane(.creatures, creature, depth: 0, height: height, x: region.minX, width: lead, side: apart == nil ? .center : .trailing))
                lanes.append(lane(.others, other, depth: 0, height: other.height, x: region.maxX - tail, width: tail, side: apart == nil ? .center : .leading))
            } else {
                lanes.append(lane(.creatures, creature, depth: 0, height: height, x: region.minX, width: region.width, side: .center))
            }
            edge = height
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
            edge = depth + height
            depth += height + gap
        }
        if let land = ownLand {
            // At the far edge, but no farther from the cards than the widest gap.
            let start = heights.isEmpty ? region.height - land.height : plan.behind > 0 ? edge - plan.behind : depth
            var strip = lane(.lands, land, depth: min(start, region.height - land.height), height: land.height, x: region.minX,
                             width: region.width, side: .center)
            strip.behind = plan.behind
            // First in the list: the rows in front are drawn over it.
            lanes.insert(strip, at: 0)
        }
        return lanes
    }
}
