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
        case .land: CGRect(x: 5.6, y: 5.6, width: 54.8, height: 71.3)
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

/// What is known of a commander's art: its size in points of the picture, the head one meets, the other faces in it.
struct EmberSitter: Equatable {
    var size: CGSize
    /// In shares of the art from its upper left, with hair, hood or crown. Nil when nobody knows it: the art is then placed by the spot where
    /// heads mostly are.
    var head: CGRect?
    var others: [CGRect] = []
    /// Where else a faceless beast's head may be: nobody is sure, so the page shows these too.
    var maybe: [CGRect] = []
    /// The whole figure, where a beast without a face was cut free.
    var mass: CGRect?
    /// The cut-out figure, which stands before the page's own rays: its art need not fill the page then. Where the art's edge cuts it at a
    /// side, that side must lie outside the page.
    var free: CGRect?
    var cutLeft = false, cutRight = false
    /// How wide each word of the name is, for letters of one point.
    var words: [CGFloat] = [3]

    static let guess = CGRect(x: 0.43, y: 0.18, width: 0.14, height: 0.2)
    static let unknown = EmberSitter(size: CGSize(width: 626, height: 457), head: nil)
    var face: CGRect { head ?? Self.guess }

    /// The peaks of a map that are at least seven tenths as strong as its strongest, that one first, in shares from the upper left.
    static func peaks(_ map: [Float], width: Int, height: Int) -> [CGPoint] {
        guard map.count == width * height, let top = map.max(), top > 0 else { return [] }
        let reach = max(2, width / 13)
        var found: [(Float, CGPoint)] = []
        for y in 0..<height { for x in 0..<width where map[y * width + x] >= top * 0.7 {
            let here = map[y * width + x]
            guard (max(0, y - reach)...min(height - 1, y + reach)).allSatisfy({ j in (max(0, x - reach)...min(width - 1, x + reach)).allSatisfy { map[j * width + $0] <= here } }) else { continue }
            let at = CGPoint(x: (CGFloat(x) + 0.5) / CGFloat(width), y: (CGFloat(y) + 0.5) / CGFloat(height))
            if !found.contains(where: { hypot($0.1.x - at.x, $0.1.y - at.y) < 0.08 }) { found.append((here, at)) }
        } }
        return found.sorted { $0.0 > $1.0 }.prefix(3).map(\.1)
    }

    static func on(_ share: CGRect, _ art: CGRect) -> CGRect {
        CGRect(x: art.minX + share.minX * art.width, y: art.minY + share.minY * art.height, width: share.width * art.width, height: share.height * art.height)
    }
}

/// Who meets whom: every commander's art fills its whole side of the cut, edge to edge, with its head large. Upright they are above the cut
/// and you below it, on its side you left of it and they right of it; several opponents share their side as slanted slices. VS lies alone on the
/// cut over both sides. Upright against one the page is mirrored: name, face, VS, face, name. Every art is laid so that all of them miss its head.
struct EmberVersusPlan: Equatable {
    /// One commander's part of the page.
    struct Part: Equatable {
        /// What shows of it.
        var shape: [CGPoint]
        /// The box of that, inside the page: the art covers it.
        let box: CGRect
        /// The name's letters stand on the foot of this, the player's line over them.
        var name: CGRect, line: CGRect
        /// Their size, and after how many words the second line begins.
        var letters: CGFloat = 0
        var split: Int?
        /// Where the whole art lies. Past its edge the page goes on with the art's own blurred colours.
        var art = CGRect.zero
        /// Where its head lies, and the other faces in the art.
        var head = CGRect.zero, others: [CGRect] = []
    }
    let size: CGSize
    let wide: Bool
    /// The cut's two ends on the page's edges: the left or lower one, the right or upper one.
    let low: CGPoint, high: CGPoint
    /// One point of the 402 by 874 page the scene was drawn on.
    let unit: CGFloat
    /// The size of VS.
    let big: CGFloat
    private(set) var vs: CGRect
    /// VS with its dark rim and the coloured one under it.
    var ink: CGRect { Self.ink(vs, unit) }
    private static func ink(_ vs: CGRect, _ k: CGFloat) -> CGRect { CGRect(x: vs.minX - 8 * k, y: vs.minY - 10 * k, width: vs.width + 20 * k, height: vs.height + 24 * k) }
    /// Whether the one opponent's name stands at the head of the page.
    var mirrored: Bool { !wide && theirs.count == 1 }
    private(set) var yours: Part, theirs: [Part]

    static let lean: CGFloat = 3

    init(size: CGSize, above: CGFloat, below: CGFloat, left: CGFloat = 0, right: CGFloat = 0, you: EmberSitter = .unknown, them: [EmberSitter] = [.unknown]) {
        self.size = size
        wide = size.width > size.height
        let w = size.width, h = size.height, count = max(1, them.count), crowd = count > 1
        let k = wide ? min(h / 402, w / 874) : min(w / 402, h / 874)
        unit = k; big = (crowd ? 124 : wide ? 146 : 150) * k
        if wide {
            low = CGPoint(x: w * 0.44, y: h); high = CGPoint(x: w * 0.56, y: 0)
            let from = max(left, 16), to = w - max(right, 16), base = h - max(below, 14) - 4 * k, tall = 92 * k
            let mine = CGRect(x: from, y: base - tall, width: w * 0.45 - 14 - from, height: tall)
            yours = Part(shape: [], box: CGRect(x: 0, y: 0, width: high.x, height: h), name: mine, line: CGRect(x: mine.minX, y: mine.minY - 24 * k, width: mine.width, height: 16 * k))
            theirs = []
            if crowd {
                // The slices lean as the cut does.
                let x0 = low.x, lean = high.x - low.x, each = (to + 14 - low.x - lean * 0.4) / CGFloat(count)
                for index in 0..<count {
                    let a = x0 + each * CGFloat(index), b = index == count - 1 ? w + lean : a + each, inner = a + lean * 0.3 + 10, outer = min(b + lean * 0.02 - 6, to)
                    let name = CGRect(x: inner, y: base - 70 * k, width: outer - inner, height: 70 * k)
                    theirs.append(Part(shape: Self.slice(a, b, lean, h), box: CGRect(x: a, y: 0, width: min(w, b + lean) - a, height: h), name: name, line: CGRect(x: inner, y: name.minY - 20 * k, width: name.width, height: 13)))
                }
            } else {
                let name = CGRect(x: w * 0.48 + 14, y: base - tall, width: to - w * 0.48 - 14, height: tall)
                theirs = [Part(shape: [], box: CGRect(x: low.x, y: 0, width: w - low.x, height: h), name: name, line: CGRect(x: name.minX, y: name.minY - 24 * k, width: name.width, height: 16 * k))]
            }
        } else {
            let rightEnd = h * (crowd ? 0.455 : 0.425), leftEnd = h * (crowd ? 0.545 : 0.575)
            low = CGPoint(x: 0, y: leftEnd); high = CGPoint(x: w, y: rightEnd)
            let base = h - max(below, 16) - 6 * k, tall = 104 * k, mine = CGRect(x: 16, y: base - tall, width: w - 32, height: tall)
            yours = Part(shape: [], box: CGRect(x: 0, y: rightEnd, width: w, height: h - rightEnd), name: mine, line: CGRect(x: mine.minX, y: mine.minY - 26 * k, width: mine.width, height: 17 * k))
            theirs = []
            if crowd {
                let lean = h * 0.05, each = (w + lean) / CGFloat(count)
                for index in 0..<count {
                    let a = -lean + each * CGFloat(index), b = a + each
                    // The line of names follows the cut and keeps over VS.
                    let inner = max(8, a + 9), outer = min(w - 8, b - 3), foot = h * 0.5 - big * 0.39 - 18 * k - 20
                    let name = CGRect(x: inner, y: foot - 62 * k, width: outer - inner, height: 62 * k)
                    theirs.append(Part(shape: Self.slice(a, b, lean, leftEnd + 60), box: CGRect(x: max(0, a), y: 0, width: min(w, b + lean) - max(0, a), height: leftEnd), name: name, line: CGRect(x: inner, y: name.minY - 18 * k, width: name.width, height: 13)))
                }
            } else {
                let name = CGRect(x: 16, y: max(above, 12) + 8 * k, width: w - 32, height: 84 * k)
                theirs = [Part(shape: [], box: CGRect(x: 0, y: 0, width: w, height: leftEnd), name: name, line: CGRect(x: name.minX, y: name.maxY + 8 * k, width: name.width, height: 17 * k))]
            }
        }
        vs = .zero
        Self.set(&yours, you.words, most: (wide ? 104 : 92) * k)
        for index in theirs.indices { Self.set(&theirs[index], index < them.count ? them[index].words : [3], most: (crowd ? 46 : wide ? 104 : 92) * k, top: !wide && !crowd) }
        // VS keeps to the middle unless a face lies there and another place on the cut is free.
        let edges = EdgeRoom(top: max(above, 14) + 2, left: wide ? max(left, 8) : 8, right: wide ? max(right, 8) : 8)
        var best: (cost: CGFloat, vs: CGRect, yours: Part, theirs: [Part])?
        for share in [0.5, 0.43, 0.57, 0.36, 0.64] as [CGFloat] where wide ? share > 0.4 : !crowd || abs(share - 0.5) < 0.1 {
            let at = cut(share), box = CGRect(x: at.x - big * 0.49, y: at.y - big * 0.39, width: big * 0.98, height: big * 0.78)
            let whole = Self.ink(box, k)
            let clear = [whole] + ([yours] + theirs).flatMap(words)
            var mine = yours, foes = theirs, cost = abs(share - 0.5) * 260
            cost += lay(&mine, you, clear: clear, over: false, edges, k)
            for index in foes.indices { cost += lay(&foes[index], index < them.count ? them[index] : .unknown, clear: clear, over: true, edges, k) }
            cost += CGFloat(([mine] + foes).flatMap(words).filter { (wide ? whole : box.insetBy(dx: big * 0.04, dy: big * 0.05)).intersects($0) }.count) * 600
            if best == nil || cost < best!.cost - 0.5 { best = (cost, box, mine, foes) }
        }
        if let best { vs = best.vs; yours = best.yours; theirs = best.theirs }
        yours.shape = side(over: false)
        if !crowd { theirs[0].shape = side(over: true) }
    }

    private struct EdgeRoom { let top: CGFloat, left: CGFloat, right: CGFloat }

    private static func slice(_ a: CGFloat, _ b: CGFloat, _ lean: CGFloat, _ foot: CGFloat) -> [CGPoint] {
        let over: CGFloat = 40, more = lean * over / max(foot, 1)
        return [CGPoint(x: a + lean + more, y: -over), CGPoint(x: b + lean + more, y: -over), CGPoint(x: b - more, y: foot + over), CGPoint(x: a - more, y: foot + over)]
    }

    /// What a part's words cover. They lean round the foot of their outer end, and the room of the player's line is as high as they rise; those
    /// at the head of the page lean round its top and sink.
    func words(_ part: Part) -> [CGRect] {
        let all = part.name.union(part.line).insetBy(dx: -2, dy: -3), low = part.name.maxY + part.name.width * sin(Self.lean * .pi / 180) + 4
        return [mirrored && part.name.maxY < part.line.minY ? CGRect(x: all.minX, y: all.minY, width: all.width, height: max(all.maxY, low) - all.minY) : all]
    }

    /// The largest letters the name's place holds, on one line or two; the place shrinks to them.
    private static func set(_ part: inout Part, _ widths: [CGFloat], most: CGFloat, top: Bool = false) {
        let space: CGFloat = 0.2, room = part.name
        func long(_ words: ArraySlice<CGFloat>) -> CGFloat { max(0.3, words.reduce(0, +) + space * CGFloat(words.count - 1)) }
        let one = min(room.width / long(widths[...]), room.height / 0.72, most)
        var letters = one, split: Int?
        if widths.count > 1 {
            for at in 1..<widths.count {
                let two = min(room.width / max(long(widths[..<at]), long(widths[at...])), room.height / 1.64, most)
                if two > max(letters, one * 1.12) { letters = two; split = at }
            }
        }
        part.letters = letters; part.split = split
        let tall = letters * (split == nil ? 0.72 : 1.64), up = part.name.minY - part.line.minY, down = part.line.minY - part.name.maxY
        part.name = CGRect(x: room.minX, y: top ? room.minY : room.maxY - tall, width: room.width, height: tall)
        part.line.origin.y = top ? part.name.maxY + down : part.name.minY - up
    }

    /// Lays one art: its head as large as the page wants and its points allow, clear of every word, the page covered. Returns how far that is
    /// from what one would wish.
    private func lay(_ part: inout Part, _ sitter: EmberSitter, clear: [CGRect], over: Bool, _ edges: EdgeRoom, _ k: CGFloat) -> CGFloat {
        let face = sitter.face, art = sitter.size, box = part.box, known = sitter.head != nil
        // Free of the names, in the middle of what is free of VS too.
        let top = part.name.maxY < part.line.minY, x0 = max(box.minX, edges.left), x1 = min(box.maxX, size.width - edges.right)
        let y0 = top ? words(part)[0].maxY + 2 : over || wide ? edges.top : box.minY + 8, y1 = top ? box.maxY : part.line.minY - 4, foot = top ? clear[0].minY : y1
        // The height one sees art in, and how far down it must reach: the letters and their shade hide the rest.
        let seen = max(40 * k, (wide || part.name.minY > y0 ? part.line.minY : clear[0].minY) - (over || wide ? y0 : clear[0].maxY)), end = over || wide ? box.maxY : min(box.maxY, part.name.midY)
        // Points of the page for one point of a 626 wide art: more than 1.7 shows the print's grain. A head takes
        // about half of what one sees.
        let one = k * 626 / max(art.width, 1), cover = max(box.width / art.width, (end - (over || wide ? y0 : cut(0.5).y)) * 0.96 / art.height)
        let sure = sitter.maybe.isEmpty, wish = (!sure ? (wide ? 0.37 : 0.24) * size.height : wide ? (theirs.count > 1 && over ? 0.24 : 0.29) * size.height : (theirs.count > 1 && over ? 0.42 : 0.5) * seen) / max(face.height * art.height, 1)
        // Only where nobody is sure of the head may the figure's width ask for more.
        let figure = sure ? 0 : sitter.mass.map { 0.95 * box.width / max($0.width * art.width, 1) } ?? 0
        // Nobody knows where the head is: most of the art, from its top, in the middle.
        let first = known ? max(sitter.free == nil ? cover : 0.7 * one, min(max(wish, figure), 1.7 * one)) : max(cover, 1.0 * one)
        var best: (cost: CGFloat, art: CGRect, head: CGRect)?
        for scale in [1, 0.92, 0.84, 0.76, 0.68, 0.6, 0.52, 0.45, 0.37, 0.3, 0.24] as [CGFloat] {
            let zoom = first * scale, whole = CGSize(width: art.width * zoom, height: art.height * zoom), head = CGSize(width: face.width * whole.width, height: face.height * whole.height)
            guard head.width < x1 - x0, head.height < y1 - y0 else { continue }
            let aim = CGPoint(x: wide ? (x0 + x1) / 2 + (over ? 1 : -1) * size.width * 0.03 : (x0 + x1) / 2, y: y0 + head.height / 2 + (foot - y0 - head.height) * (wide ? 0.42 : over ? (theirs.count > 1 ? 0.4 : 0.5) : sitter.free == nil ? 0.8 : 0.12))
            for across in 0...14 { for down in 0...14 {
                let at = CGPoint(x: x0 + (x1 - x0 - head.width) * CGFloat(across) / 14, y: y0 + (y1 - y0 - head.height) * CGFloat(down) / 14), spot = CGRect(origin: at, size: head)
                guard !clear.contains(where: { $0.intersects(spot) }), inside(spot, part, over: over) else { continue }
                let place = CGRect(x: at.x - face.minX * whole.width, y: at.y - face.minY * whole.height, width: whole.width, height: whole.height)
                // Without a head to go by the art stands in the middle and keeps its top.
                if !known, abs(place.midX - (x0 + x1) / 2) > (x1 - x0) / 14 + 1 || place.minY < (wide || over && !top ? 0 : top ? y0 - 6 * k : clear[0].maxY - 12 * k) - 0.5 { continue }
                // A figure that stands free needs no art round it: only its cut foot and its cut sides must lie outside what one sees.
                let free = sitter.free.map { EmberSitter.on($0, place) }
                let bare = free.map { 3 * max(0, end - $0.maxY) / box.height + (sitter.cutLeft ? max(0, $0.minX - box.minX) / box.width : 0) + (sitter.cutRight ? max(0, box.maxX - $0.maxX) / box.width : 0) }
                    ?? max(0, place.minX - box.minX) / box.width + max(0, box.maxX - place.maxX) / box.width + 0.45 * max(0, place.minY - box.minY) / box.height + 2 * max(0, end - place.maxY) / box.height
                let hidden = sitter.others.filter { other in let seen = EmberSitter.on(other, place); return box.intersects(seen) && clear.contains { $0.intersects(seen) } }.count
                let lost = sitter.maybe.filter { other in
                    let seen = EmberSitter.on(other, place), middle = seen.insetBy(dx: seen.width * 0.2, dy: seen.height * 0.2)
                    return clear.contains { $0.intersects(middle) } || middle.minX < x0 || middle.maxX > x1 || !inside(middle, part, over: over)
                }.count
                let cost = (1 - scale) * 420 + hypot(spot.midX - aim.x, (spot.midY - aim.y) * 1.2) / k + bare * 700 + CGFloat(hidden) * (wide ? 420 : 600) + CGFloat(lost) * 300
                if best == nil || cost < best!.cost { best = (cost, place, spot) }
            } }
        }
        guard let best else {
            // No room for a head: the art simply fills its side.
            part.art = CGRect(x: box.midX - art.width * first / 2, y: box.minY, width: art.width * first, height: art.height * first); part.head = .zero
            return 5000
        }
        part.art = best.art; part.head = best.head; part.others = (sitter.others + sitter.maybe).map { EmberSitter.on($0, best.art) }
        return best.cost
    }

    /// Whether a head stands wholly on its own side of every cut round it.
    private func inside(_ head: CGRect, _ part: Part, over: Bool) -> Bool {
        let corners = [CGPoint(x: head.minX, y: head.minY), CGPoint(x: head.maxX, y: head.minY), CGPoint(x: head.minX, y: head.maxY), CGPoint(x: head.maxX, y: head.maxY)]
        /// How far a point lies to the right of the way from `a` up to `b`.
        func past(_ a: CGPoint, _ b: CGPoint, _ p: CGPoint) -> CGFloat { ((b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)) / max(hypot(b.x - a.x, b.y - a.y), 1) }
        // You are right of (below) the upright page's cut, they right of the other one's.
        let way: CGFloat = over == wide ? 1 : -1
        guard corners.allSatisfy({ past(low, high, $0) * way > 6 * unit }) else { return false }
        guard part.shape.count == 4 else { return true }
        return corners.allSatisfy { past(part.shape[3], part.shape[0], $0) > 2 && past(part.shape[2], part.shape[1], $0) < -2 }
    }

    /// `share` of the way along the cut, from its lower end.
    func cut(_ share: CGFloat) -> CGPoint { CGPoint(x: low.x + (high.x - low.x) * share, y: low.y + (high.y - low.y) * share) }

    /// What one side fills, a little past the page; `lift` moves its edge over to the other side.
    func side(over: Bool, lift: CGFloat = 0) -> [CGPoint] {
        let ends = [cut(-0.2), cut(1.2)].map { CGPoint(x: $0.x + (wide ? (over ? -lift : lift) : 0), y: $0.y + (wide ? 0 : over ? lift : -lift)) }, out: CGFloat = 200
        if wide { return ends + [CGPoint(x: over ? size.width + out : -out, y: ends[1].y), CGPoint(x: over ? size.width + out : -out, y: ends[0].y)] }
        return ends + [CGPoint(x: ends[1].x, y: over ? -out : size.height + out), CGPoint(x: ends[0].x, y: over ? -out : size.height + out)]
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

    /// `numbers`: where what you won begins, once it is there.
    init(size: CGSize, above: CGFloat, numbers from: CGFloat? = nil) {
        self.size = size
        let top = max(above, 20)
        eye = CGRect(x: size.width - 60, y: top, width: 60, height: 48)
        // Two lines' room: "Unentschieden" is long in every size.
        word = CGRect(x: 12, y: top + 66, width: size.width - 24, height: min(96, size.width * 0.22))
        let leaning = EmberScene.leaning(word, Self.lean, middle: true), foot = from.map { min(size.height * 0.74, max(size.height * 0.5, $0)) } ?? size.height * 0.56
        numbers = CGRect(x: 0, y: foot, width: size.width, height: size.height - foot)
        scene = EmberScene(size: size, free: CGRect(x: 0, y: leaning.maxY + 2, width: size.width, height: foot - 8 - leaning.maxY - 2), words: [eye, leaning, numbers], foot: size.height * 0.82)
    }

    /// The phone on its side: the figure at the left, word and numbers in their own column.
    static func beside(_ words: CGRect, in size: CGSize) -> EmberScene {
        EmberScene(size: size, free: CGRect(x: 12, y: 18, width: max(60, words.minX - 24), height: size.height * 0.56), words: [words], foot: size.height * 0.98)
    }
}
