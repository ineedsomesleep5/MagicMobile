import CoreGraphics

// Where a figure stands in Ember, as numbers only, so it can be tested without a picture. Two rules live here. A figure that steps out of
// its frame has one place: what lies behind the frame and what stands over it are two pictures of the same rect. And no word, name, plate
// or button ever covers a head: every page with a figure gives its words their places here, and the figure goes where its head is free.

/// The whole art in a plate's units. Whatever is drawn of it goes through `Layer`, so the body never shows twice with a seam.
struct EmberPlacement: Equatable {
    let art: CGRect

    /// One picture of that art, `scale` points to a unit, shown in `box`.
    struct Layer: Equatable {
        let box: CGRect
        let wide: Int, tall: Int

        init(box: CGRect, scale: CGFloat) {
            self.box = box
            wide = max(1, Int((box.width * scale).rounded())); tall = max(1, Int((box.height * scale).rounded()))
        }

        /// Where the art lies in this picture, counted from its foot as Core Graphics does. The picture's own points are a little wider or
        /// narrower than `scale` says: the art takes that share too, so it lies right once the picture fills its box.
        func rect(_ placement: EmberPlacement) -> CGRect {
            let x = CGFloat(wide) / box.width, y = CGFloat(tall) / box.height, art = placement.art
            return CGRect(x: (art.minX - box.minX) * x, y: (box.maxY - art.maxY) * y, width: art.width * x, height: art.height * y)
        }

        /// Where a point of the art (shares from its upper left) is seen once the picture fills its box.
        func seen(_ point: CGPoint, _ placement: EmberPlacement) -> CGPoint {
            let rect = rect(placement)
            return CGPoint(x: box.minX + (rect.minX + point.x * rect.width) / CGFloat(wide) * box.width,
                           y: box.maxY - (rect.maxY - point.y * rect.height) / CGFloat(tall) * box.height)
        }
    }
}

/// Which opening of a plate the art fills, in the units of `EmberTile`'s box (a land's own box for a land).
enum EmberWindow: String, Sendable, CaseIterable {
    /// A creature's, the taller one of a card without numbers, a land's picture.
    case figure, tall, land
    /// A player's arch, laid over a creature's window: the picture behind reaches up into the round top (`EmberSeatPicture`).
    case arch

    var rect: CGRect {
        switch self {
        case .figure, .arch: CGRect(x: 14, y: 32, width: 92, height: 72)
        case .tall: CGRect(x: 14, y: 32, width: 92, height: 90)
        case .land: CGRect(x: 7, y: 7, width: 52, height: 68.5)
        }
    }
    /// Where the figure's own picture lies.
    var stage: CGRect { CGRect(x: 0, y: 4, width: 120, height: rect.maxY - 4) }
    /// What the picture behind fills.
    var back: CGRect { self == .arch ? CGRect(x: 14, y: 7, width: 92, height: 112) : rect }
}

/// A cut-out figure as a page sees it.
struct EmberStance: Equatable {
    /// Of the cut picture.
    var size: CGSize
    /// Its head, in shares of the picture from its upper left.
    var head: CGRect
    /// The art's edge cuts it here. Its foot always may be cut.
    var left = false, right = false, top = false
}

/// A page with a figure: where its words stand, where its head may be, and the line its cut foot is hidden behind.
struct EmberScene: Equatable {
    let size: CGSize
    /// The head stays in here, clear of everything in `words`.
    let free: CGRect
    /// Every headline, name, VS, plate and button of the page, as they stand once they have turned.
    let words: [CGRect]
    /// The figure reaches at least down to here.
    let foot: CGFloat

    /// The one rect the figure fills, as near to its wanted height as its head and its cuts allow. Nil when a cut would show or the head
    /// finds no room: then the page shows the art in a panel (`panel`).
    func place(_ figure: EmberStance) -> CGRect? {
        guard !figure.top, figure.size.height > 0, figure.head.width > 0, figure.head.height > 0, foot > free.minY else { return nil }
        let ratio = figure.size.width / figure.size.height, wanted = (foot - free.minY) * 1.06
        for share in [1, 1.12, 1.25, 1.4, 0.9, 1.6, 0.8] as [CGFloat] {
            let tall = wanted * share, wide = tall * ratio
            // Wings and tails may leave the page on both sides, but not most of the figure.
            guard wide < size.width * 1.8 else { continue }
            let head = CGRect(x: figure.head.minX * wide, y: figure.head.minY * tall, width: figure.head.width * wide, height: figure.head.height * tall)
            let x0 = max(free.minX - head.minX, figure.right ? size.width - wide : -.infinity), x1 = min(free.maxX - head.maxX, figure.left ? 0 : .infinity)
            let y0 = max(free.minY - head.minY, foot - tall), y1 = free.maxY - head.maxY
            guard x0 <= x1, y0 <= y1 else { continue }
            let x = free.midX - head.midX, y = free.minY + free.height * 0.1 - head.minY
            return CGRect(x: min(x1, max(x0, x)), y: min(y1, max(y0, y)), width: wide, height: tall)
        }
        return nil
    }

    static func head(_ figure: EmberStance, in place: CGRect) -> CGRect {
        CGRect(x: place.minX + figure.head.minX * place.width, y: place.minY + figure.head.minY * place.height, width: figure.head.width * place.width, height: figure.head.height * place.height)
    }

    /// Where the slanted panel stands when there is no figure: all of it is free of words.
    var panel: CGRect {
        let box = free.insetBy(dx: min(22, free.width * 0.06), dy: 6), wide = min(box.width, box.height * 1.8)
        return CGRect(x: box.midX - wide / 2, y: box.minY, width: wide, height: box.height)
    }

    /// The box of a line that leans by `degrees` round its lower corner (or its middle).
    static func leaning(_ box: CGRect, _ degrees: CGFloat, middle: Bool = false) -> CGRect {
        let rise = box.width * abs(sin(degrees * .pi / 180)), over = middle ? rise / 2 : rise
        return CGRect(x: box.minX, y: box.minY - over, width: box.width, height: box.height + over + (middle ? over : 0))
    }
}

// MARK: The pages

/// Home, from its foot up: what is on, Play, the deck's name; the rest is the commander's.
struct EmberHomePlan: Equatable {
    let size: CGSize
    let tiles: CGRect, tile: CGSize
    let play: CGRect, name: CGRect
    /// The colours and the bracket: beside a short name, over a long one.
    let badge: CGRect
    let scene: EmberScene
    static let letters: CGFloat = 58

    /// `above` is the status bar, which `size` leaves out. `lines` and `letters` are the name's.
    init(size: CGSize, above: CGFloat, lines: Int, letters: CGFloat, beside: Bool) {
        self.size = size
        let short = size.height < 620
        tile = CGSize(width: max(108, min(136, (size.width - 36) / 3)), height: short ? 88 : 100)
        tiles = CGRect(x: 0, y: size.height - tile.height - (short ? 12 : 20), width: size.width, height: tile.height)
        let tall: CGFloat = short ? 62 : 74
        play = CGRect(x: 18, y: tiles.minY - tall - (short ? 18 : 24), width: size.width - 40, height: tall)
        let high = CGFloat(lines) * letters * 0.7 + CGFloat(lines - 1) * letters * 0.2, room = beside ? size.width - 36 - 134 : size.width - 36
        name = CGRect(x: 18, y: play.minY - (short ? 14 : 20) - high, width: room, height: high)
        let leaning = EmberScene.leaning(name, 3)
        badge = beside ? CGRect(x: size.width - 132, y: name.maxY - 64, width: 116, height: 62) : CGRect(x: 18, y: leaning.minY - 34, width: size.width - 36, height: 28)
        let top: CGFloat = 52, head = CGRect(x: 0, y: -above, width: size.width, height: above + 48)
        let under = min(leaning.minY, beside ? badge.minY : badge.minY) - 6
        scene = EmberScene(size: size, free: CGRect(x: 0, y: top, width: size.width, height: max(40, under - top)), words: [head, leaning, badge, play, tiles], foot: play.minY - 10)
    }
}

/// Who meets whom. Upright: they above the cut, you below it, VS where the cut runs at the left. On its side: you left of the cut, they
/// right of it, VS on the cut between two figures' free rooms. The plans' rects are the page's; a scene has its own corner (`yoursAt`,
/// `theirsAt`), so that a figure the art cuts at its side stands with that side at the page's edge or behind the cut.
struct EmberVersusPlan: Equatable {
    let size: CGSize
    let wide: Bool
    /// The cut's two ends on the page's edges: the left or lower one, the right or upper one.
    let low: CGPoint, high: CGPoint
    /// One point of the 390 by 844 page the scene was drawn on.
    let unit: CGFloat
    /// Of VS, and of the names.
    let big: CGFloat, letters: CGFloat
    let vs: CGRect
    let theirName: CGRect, theirLine: CGRect, yourName: CGRect, yourLine: CGRect
    let theirs: EmberScene, yours: EmberScene
    let theirsAt: CGPoint
    /// Where pictures of several opponents stand.
    let crowd: CGRect

    init(size: CGSize, above: CGFloat, below: CGFloat, left: CGFloat = 0, right: CGFloat = 0) {
        self.size = size
        wide = size.width > size.height
        let w = size.width, h = size.height
        if wide {
            let k = min(h / 390, w / 844), from = max(left, 16), to = w - max(right, 16), top = max(above, 10)
            low = CGPoint(x: w * 0.44, y: h); high = CGPoint(x: w * 0.56, y: 0); unit = h / 390
            big = 104 * k; letters = 58 * k
            vs = CGRect(x: w / 2 - big * 0.48, y: h * 0.42 - big * 0.39, width: big * 0.96, height: big * 0.78)
            let base = h - max(below, 14), tall = 46 * k
            yourName = CGRect(x: from, y: base - tall, width: w * 0.44 - 18 - from, height: tall)
            yourLine = CGRect(x: from + 4, y: yourName.minY - 20 - 20 * k, width: yourName.width - 4, height: 15 * k)
            theirName = CGRect(x: w * 0.47 + 18, y: base - tall, width: to - w * 0.47 - 18, height: tall)
            theirLine = CGRect(x: theirName.minX, y: theirName.minY - 24 - 20 * k, width: theirName.width, height: 15 * k)
            let names = [EmberScene.leaning(theirName, 3), theirLine, vs.insetBy(dx: -4, dy: -4), EmberScene.leaning(yourName, 3), yourLine]
            yours = EmberScene(size: CGSize(width: w * 0.56, height: h), free: CGRect(x: from, y: top, width: vs.minX - 10 - from, height: yourLine.minY - 6 - top), words: names, foot: h)
            let x = w * 0.44
            theirsAt = CGPoint(x: x, y: 0)
            theirs = EmberScene(size: CGSize(width: w - x, height: h), free: CGRect(x: vs.maxX + 10 - x, y: top, width: to - vs.maxX - 10, height: theirLine.minY - 6 - top), words: names.map { $0.offsetBy(dx: -x, dy: 0) }, foot: h)
            crowd = CGRect(x: vs.maxX + 4, y: top, width: to - vs.maxX - 4, height: base - top)
        } else {
            let k = min(w / 390, h / 844), rightEnd = h * 0.408, leftEnd = h * 0.654
            func cut(_ x: CGFloat) -> CGFloat { leftEnd + (rightEnd - leftEnd) * x / w }
            low = CGPoint(x: 0, y: leftEnd); high = CGPoint(x: w, y: rightEnd); unit = w / 390
            big = 124 * k; letters = 74 * k
            vs = CGRect(x: 16 * k, y: cut(0) - big * 0.72 - 2 * k, width: big * 0.96, height: big * 0.78)
            theirLine = CGRect(x: w - 16 - 250 * k, y: cut(w) - 4 * k - 15 * k, width: 250 * k, height: 15 * k)
            theirName = CGRect(x: w - 16 - 280 * k, y: theirLine.minY - 62 * k, width: 280 * k, height: 52 * k)
            yourName = CGRect(x: 14, y: h - max(below, 20) - 78 * k, width: w - 32, height: 58 * k)
            yourLine = CGRect(x: 18, y: yourName.minY - 20 - 24 * k, width: w - 36, height: 15 * k)
            let names = [EmberScene.leaning(theirName, 3), theirLine, vs.insetBy(dx: -4, dy: -4), EmberScene.leaning(yourName, 3), yourLine]
            let top = max(above, 16)
            theirs = EmberScene(size: size, free: CGRect(x: 0, y: top, width: w, height: names[0].minY - 6 - top), words: names, foot: leftEnd)
            theirsAt = .zero
            let x = vs.maxX + 10, y = cut(x) + 12 * k
            yours = EmberScene(size: size, free: CGRect(x: x, y: y, width: w - x, height: min(yourLine.minY, names[3].minY) - 6 - y), words: names, foot: h)
            crowd = CGRect(x: 10, y: top + 8, width: w - 20, height: h * 0.36)
        }
    }

    /// `share` of the way along the cut, from its lower end.
    func cut(_ share: CGFloat) -> CGPoint { CGPoint(x: low.x + (high.x - low.x) * share, y: low.y + (high.y - low.y) * share) }

    /// What one side fills, a little past the page, `gap` off the cut.
    func side(over: Bool, gap: CGFloat = 3) -> [CGPoint] {
        let way = over ? gap : -gap
        let ends = [cut(-0.2), cut(1.2)].map { CGPoint(x: $0.x + (wide ? way : 0), y: $0.y - (wide ? 0 : way)) }, out: CGFloat = 200
        if wide { return ends + [CGPoint(x: over ? size.width + out : -out, y: ends[1].y), CGPoint(x: over ? size.width + out : -out, y: ends[0].y)] }
        return ends + [CGPoint(x: ends[1].x, y: over ? -out : size.height + out), CGPoint(x: ends[0].x, y: over ? -out : size.height + out)]
    }

    /// The place of one of several opponents: side by side, each down to the cut where it runs under them.
    func place(_ index: Int, of count: Int) -> CGRect {
        let each = crowd.width / CGFloat(count), x = crowd.minX + CGFloat(index) * each
        let foot = wide ? crowd.maxY : min(crowd.maxY, cut((x + each) / size.width).y - 30)
        return CGRect(x: x, y: crowd.minY, width: each - 9, height: foot - crowd.minY)
    }
}

/// The head of a page that starts a game: you at the left below the cut, whoever you will meet above it.
struct EmberDuelPlan: Equatable {
    let size: CGSize
    let right: CGFloat, left: CGFloat
    let back: CGRect, unknown: CGRect
    let name: CGRect, badge: CGRect, change: CGRect
    let scene: EmberScene

    init(size: CGSize, top: CGFloat, lines: Int, letters: CGFloat) {
        self.size = size
        let room = size.height - top
        right = top + room * 0.34; left = top + room * 0.72
        back = CGRect(x: 0, y: top, width: 62, height: 52)
        change = CGRect(x: size.width - 62, y: size.height - 46, width: 46, height: 44)
        badge = CGRect(x: 18, y: size.height - 30, width: size.width - 90, height: 28)
        let high = CGFloat(lines) * letters * 0.7 + CGFloat(lines - 1) * letters * 0.2
        name = CGRect(x: 18, y: badge.minY - 12 - high, width: size.width - 40, height: high)
        let leaning = EmberScene.leaning(name, 3), wide = min(150, size.width * 0.36)
        unknown = CGRect(x: size.width - wide - 6, y: top, width: wide, height: max(40, leaning.minY - top))
        scene = EmberScene(size: size, free: CGRect(x: 62, y: top + 4, width: unknown.minX + 26 - 62, height: max(40, leaning.minY - 6 - top - 4)), words: [back, leaning, badge, change], foot: size.height)
    }
}

/// Your profile's head: you at the left, your name at the right, a slanted cut under both.
struct EmberProfilePlan: Equatable {
    let size: CGSize
    let name: CGRect, title: CGRect
    let left: CGFloat, right: CGFloat
    let scene: EmberScene

    /// `top` is the foot of the page's header.
    init(size: CGSize, top: CGFloat) {
        self.size = size
        left = size.height - 6; right = size.height - 6 - size.width * 0.082
        let x = size.width * 0.455
        name = CGRect(x: x, y: top + 28, width: size.width - x - 16, height: 92)
        title = CGRect(x: x, y: name.maxY + 16, width: size.width - x - 16, height: max(60, right - name.maxY - 26))
        scene = EmberScene(size: size, free: CGRect(x: 0, y: top, width: x - 8, height: right - 30 - top), words: [CGRect(x: 0, y: 0, width: size.width, height: top), EmberScene.leaning(name, 3), title], foot: left)
    }
}

/// The end of a game: the word over the figure, the numbers under it.
struct EmberResultPlan: Equatable {
    let size: CGSize
    let word: CGRect, eye: CGRect, numbers: CGRect
    let scene: EmberScene
    /// How far the word is turned, in degrees.
    static let lean: CGFloat = 5

    init(size: CGSize, above: CGFloat) {
        self.size = size
        let top = max(above, 20)
        eye = CGRect(x: size.width - 60, y: top, width: 60, height: 48)
        // Two lines' room: "Unentschieden" is long in every size.
        word = CGRect(x: 12, y: top + 66, width: size.width - 24, height: min(96, size.width * 0.22))
        let leaning = EmberScene.leaning(word, Self.lean, middle: true), foot = size.height * 0.56
        numbers = CGRect(x: 0, y: foot, width: size.width, height: size.height - foot)
        scene = EmberScene(size: size, free: CGRect(x: 0, y: leaning.maxY + 2, width: size.width, height: foot - 8 - leaning.maxY - 2), words: [eye, leaning, numbers], foot: size.height * 0.82)
    }
}
