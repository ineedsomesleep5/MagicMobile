import CoreGraphics

/// Where a portrait stands on a card's art, and whether the figure may step out of its frame: above the frame's line it is free,
/// below it stays inside. A figure steps out only when its head does, whole, in one solid piece with a clear edge; a wing, a blade or
/// a guess at a cloak stays inside (Caleb, 2026-12-31: "I don't want to force it for every single card"). Numbers only, so it can be
/// tested without a picture.
struct FigureFit: Equatable {
    /// A round frame, or a wide panel whose figure leaves over the top edge alone.
    enum Shape: Equatable {
        case ring, panel(aspect: CGFloat)

        /// Half the frame's width, in radii (half its height).
        var half: CGFloat { if case .panel(let aspect) = self { aspect } else { 1 } }
        /// How far the figure may reach past the frame, in radii: beside it stand the hand, the mana and the chat.
        var side: CGFloat { self == .ring ? 0.62 : 0 }
        var top: CGFloat { 0.45 }
        /// How far down from the head's top the middle stands.
        var drop: CGFloat { self == .ring ? 1.3 : 1.4 }
    }

    var center: CGPoint
    /// Half the frame's height.
    var radius: CGFloat
    /// Above this height the figure may leave the frame.
    var line: CGFloat
    var steps: Bool

    static let side = Shape.ring.side, top = Shape.ring.top

    /// Where art of this shape lies to fill a window whose corner is 0,0: the head in the middle across and a little above it in height,
    /// as far as the art's edges allow, and from up to `closer` times as near when it stands at the art's side. Without a head `band` says
    /// which part shows when the window is wider than the art: 0 its top, 1 its foot. `eye` is where the head belongs, in shares of the window.
    static func cover(_ ratio: CGFloat, window: CGSize, head: CGPoint?, band: CGFloat = 0.5, closer: CGFloat = 1.25, eye: CGPoint = CGPoint(x: 0.5, y: 0.42)) -> CGRect {
        let ratio = ratio > 0 && ratio.isFinite ? ratio : 1.37, high = max(window.height, window.width / ratio)
        guard let head else { return CGRect(x: (window.width - high * ratio) / 2, y: (window.height - high) * band, width: high * ratio, height: high) }
        let tall = high * nearer(head.x, art: high * ratio, left: 0, right: window.width, middle: window.width * eye.x, closer: closer), wide = tall * ratio
        return CGRect(x: min(0, max(window.width - wide, window.width * eye.x - wide * head.x)),
                      y: min(0, max(window.height - tall, window.height * eye.y - tall * head.y)), width: wide, height: tall)
    }

    /// How much larger art that must reach from `left` to `right` has to be for its head to come near the middle: from 1 to `closer`.
    static func nearer(_ focus: CGFloat, art: CGFloat, left: CGFloat, right: CGFloat, middle: CGFloat, closer: CGFloat = 1.25) -> CGFloat {
        let slack = (right - left) * 0.14
        let wanted = max((middle - slack - left) / max(focus, 0.01), (right - middle - slack) / max(1 - focus, 0.01))
        return min(closer, max(1, wanted / max(art, 1)))
    }

    /// The face that the eye goes to, all in shares of the art: a picture on the wall, a friend in the back or a pattern in a cloak is not the
    /// one. The largest when nobody knows where the eye goes.
    static func face(_ faces: [CGRect], gaze: CGPoint?) -> CGRect? {
        faces.filter { face in gaze.map { abs(face.midX - $0.x) < max(0.13, face.width * 0.75) && abs(face.midY - $0.y) < max(0.18, face.height * 0.75) } ?? true }.max { $0.height < $1.height }
    }

    /// The weighted middle, in shares from the upper left, of the spot round a map's strongest point that is at least four fifths as strong.
    /// Of two heads or two lights it takes one: the middle between them is nobody.
    /// `lettering` is left out: words pull the eye harder than any face, and a player's own art can carry a title across it.
    static func spot(_ map: [Float], width: Int, height: Int, lettering: [CGRect] = []) -> CGPoint? {
        var map = map
        if !lettering.isEmpty, map.count == width * height {
            for at in map.indices {
                let point = CGPoint(x: (CGFloat(at % width) + 0.5) / CGFloat(width), y: (CGFloat(at / width) + 0.5) / CGFloat(height))
                if lettering.contains(where: { $0.insetBy(dx: -0.04, dy: -0.04).contains(point) }) { map[at] = 0 }
            }
        }
        guard map.count == width * height, let top = map.indices.max(by: { map[$0] < map[$1] }), map[top] > 0 else { return nil }
        let least = map[top] * 0.8
        var seen = [Bool](repeating: false, count: map.count), stack = [top], across: Float = 0, down: Float = 0, sum: Float = 0
        seen[top] = true
        while let at = stack.popLast() {
            let x = at % width
            across += map[at] * (Float(x) + 0.5); down += map[at] * (Float(at / width) + 0.5); sum += map[at]
            for next in [x > 0 ? at - 1 : -1, x < width - 1 ? at + 1 : -1, at - width, at + width] where next >= 0 && next < map.count && !seen[next] && map[next] >= least {
                seen[next] = true; stack.append(next)
            }
        }
        return CGPoint(x: CGFloat(across / sum) / CGFloat(width), y: CGFloat(down / sum) / CGFloat(height))
    }

    /// Whether a find, as shares of its picture, has the shape of a line of large letters.
    static func isLine(_ find: CGSize, width: CGFloat, height: CGFloat) -> Bool {
        find.height > 0.05 && find.height < 0.35 && find.width > 0.15 && find.width * width > find.height * height * 1.5
    }

    /// Whether what was read is writing: a reader sees a letter or two in any texture.
    static func isWord(_ text: String) -> Bool { text.filter(\.isLetter).count >= 4 }

    /// The tallest part of a picture, top to foot as shares of it, with no words in it. Nil when there are none or too little is left.
    static func band(beside lettering: [CGRect]) -> ClosedRange<CGFloat>? {
        guard !lettering.isEmpty else { return nil }
        var from: CGFloat = 0, best: ClosedRange<CGFloat> = 0...0
        for (top, foot) in lettering.map({ (min(1, max(0, $0.minY)), min(1, max(0, $0.maxY))) }).sorted(by: { $0.0 < $1.0 }) + [(1, 1)] {
            if top - from > best.upperBound - best.lowerBound { best = from...top }
            from = max(from, foot)
        }
        return best.upperBound - best.lowerBound >= 0.38 ? best : nil
    }

    /// A square window that leaves out the words under or over what it looks at, by shrinking no further than `least`.
    static func clear(_ window: CGRect, lettering: [CGRect], gaze: CGPoint, least: CGFloat, width: CGFloat, height: CGFloat) -> CGRect {
        let low = lettering.filter { $0.minY > gaze.y }.map { $0.minY * height }.min() ?? height, high = lettering.filter { $0.maxY < gaze.y }.map { $0.maxY * height }.max() ?? 0
        guard window.maxY > low || window.minY < high else { return window }
        let side = min(window.width, max(low - high, min(least, height)))
        let y = low - high >= side ? min(max(gaze.y * height - side * 0.4, high), low - side) : gaze.y * height > (low + high) / 2 ? low - side : high
        return CGRect(x: min(max(gaze.x * width - side / 2, 0), width - side), y: min(max(y, 0), height - side), width: side, height: side)
    }

    /// The figure's shape, row by row from the top; true where it stands.
    struct Mask {
        let width: Int, height: Int
        let filled: [Bool]
        /// The art on the same grid, four bytes to a point. Empty when nobody asks how clear the edge is.
        var colors: [UInt8] = []
        subscript(x: Int, y: Int) -> Bool { x >= 0 && y >= 0 && x < width && y < height && filled[y * width + x] }

        /// How different the art is at two points, 0 to 255.
        func difference(_ a: (x: Int, y: Int), _ b: (x: Int, y: Int)) -> Int? {
            guard colors.count == width * height * 4, [a.x, b.x].allSatisfy({ (0..<width).contains($0) }), [a.y, b.y].allSatisfy({ (0..<height).contains($0) }) else { return nil }
            let i = (a.y * width + a.x) * 4, j = (b.y * width + b.x) * 4
            return (0..<3).reduce(0) { $0 + abs(Int(colors[i + $1]) - Int(colors[j + $1])) } / 3
        }

        /// The column with as much of the figure on its left as on its right, as a share of the width.
        func middle() -> CGFloat? {
            var columns = [Int](repeating: 0, count: width)
            for at in filled.indices where filled[at] { columns[at % width] += 1 }
            let half = columns.reduce(0, +) / 2
            var sum = 0
            return half == 0 ? nil : columns.firstIndex { sum += $0; return sum >= half }.map { (CGFloat($0) + 0.5) / CGFloat(width) }
        }

        /// The largest connected piece.
        func body() -> [Bool] {
            var label = [Int32](repeating: 0, count: filled.count), sizes: [Int] = [0], stack: [Int] = []
            for start in filled.indices where filled[start] && label[start] == 0 {
                let name = Int32(sizes.count)
                var size = 0
                label[start] = name; stack.append(start)
                while let at = stack.popLast() {
                    size += 1
                    let x = at % width
                    for next in [x > 0 ? at - 1 : -1, x < width - 1 ? at + 1 : -1, at - width, at + width] where next >= 0 && next < filled.count && filled[next] && label[next] == 0 {
                        label[next] = name; stack.append(next)
                    }
                }
                sizes.append(size)
            }
            let largest = Int32(sizes.indices.max { sizes[$0] < sizes[$1] } ?? 0)
            return label.map { $0 == largest && largest != 0 }
        }
    }

    /// What stands outside the frame, measured.
    struct Step: Equatable {
        /// Its size and the head's share of it, in squared radii.
        var area: CGFloat, head: CGFloat
        /// The share that hangs in the air, apart from the figure.
        var loose: CGFloat
        /// Its outline's length for its size: about 4 for a head and shoulders, past 8 for antlers, hair or a blade.
        var rough: CGFloat
        /// The share of its outline where the art hardly changes: there the edge is a guess.
        var faint: CGFloat

        var good: Bool { area > 0.09 && head > 0.075 && loose < 0.02 && rough < 7 && faint < 0.35 }
    }

    /// `face` in the mask's points, from the top. Nil when there is no figure to speak of. `gaze`, in shares of the art, is where plain art
    /// without a face is centred.
    static func place(_ mask: Mask, face: CGRect?, gaze: CGPoint? = nil, shape: Shape = .ring) -> FigureFit? {
        let w = CGFloat(mask.width), h = CGFloat(mask.height)
        guard mask.filled.count == mask.width * mask.height, w > 0, h > 0 else { return nil }
        let rows = (0..<mask.height).map { y in (0..<mask.width).reduce(0) { $0 + (mask[$1, y] ? 1 : 0) } }
        let area = rows.reduce(0, +)
        guard let first = rows.firstIndex(where: { $0 > 1 }), let last = rows.lastIndex(where: { $0 > 1 }),
              CGFloat(area) > w * h * 0.03, CGFloat(area) < w * h * 0.8 else { return nil }
        let tall = CGFloat(last - first)

        // The head: the face's, else what stands on top of the body's middle.
        let middle: CGFloat, headTop: CGFloat, size: CGFloat
        if let face {
            middle = face.midX
            // Never closer than this: a small face would fill the ring with a blur.
            size = max(face.height * 1.45, h * 0.24)
            headTop = CGFloat((max(0, Int(face.minY - face.height * 1.2))...max(0, Int(face.midY))).first { mask[Int(middle), $0] } ?? Int(face.minY))
        } else {
            let upper = first...min(last, first + Int(tall * 0.5))
            var columns = [Int](repeating: 0, count: mask.width)
            for y in upper { for x in 0..<mask.width where mask[x, y] { columns[x] += 1 } }
            let half = columns.reduce(0, +) / 2
            var sum = 0
            middle = CGFloat(columns.firstIndex { sum += $0; return sum >= half } ?? mask.width / 2)
            size = tall * 0.3
            headTop = CGFloat(upper.first { mask[Int(middle), $0] } ?? first)
        }

        let most = min(h / 2, w / 2 / shape.half), body = mask.body()
        func middleX(_ radius: CGFloat) -> CGFloat { min(max(middle, radius * shape.half), w - radius * shape.half) }
        // What stands on top of a beast's body may be a wing or its back: it is the head only where the eye goes too.
        let known = face != nil || gaze.map { abs($0.x * w - middle) < size * 0.6 } ?? true
        for factor in known ? [1, 1.15, 1.35, 1.6, 1.9] as [CGFloat] : [] {
            let radius = min(size * factor, most)
            let center = CGPoint(x: middleX(radius), y: min(max(headTop + radius * shape.drop, radius), h - radius))
            // The whole head shows, and most of it inside the art.
            guard center.y - radius * (1 + shape.top) <= headTop else { continue }
            if let line = freeLine(mask, center: center, radius: radius, shape: shape),
               step(mask, body: body, center: center, radius: radius, line: line, middle: middle, shape: shape).good {
                return FigureFit(center: center, radius: radius, line: line, steps: true)
            }
            if radius >= most { break }
        }
        // It would be cut: the plain art, with the whole head inside the frame.
        // Without a face to go by, the whole height of the art: a guess would show a wing or a cloak.
        let radius = min(face == nil ? h / 2 : size * 1.1, most)
        if face == nil, let gaze {
            // Closer in, so that a beast's head is more than a dot.
            let near = radius * 0.8, wide = near * shape.half
            return FigureFit(center: CGPoint(x: min(max(gaze.x * w, wide), w - wide), y: min(max(gaze.y * h, near), h - near)), radius: near, line: 0, steps: false)
        }
        return FigureFit(center: CGPoint(x: middleX(radius), y: min(max(headTop + radius * 0.94, radius), h - radius)),
                         radius: radius, line: 0, steps: false)
    }

    private static func reach(_ mask: Mask, center: CGPoint, radius: CGFloat, shape: Shape) -> (left: Int, right: Int, roof: Int) {
        let wide = radius * (shape.half + shape.side)
        return (Int((center.x - wide).rounded()), Int((center.x + wide).rounded()), Int((center.y - radius * (1 + shape.top)).rounded()))
    }

    /// Whether a point stands outside the frame.
    private static func outside(_ x: Int, _ y: Int, center: CGPoint, radius: CGFloat, shape: Shape) -> Bool {
        let dy = CGFloat(y) - center.y, dx = abs(CGFloat(x) - center.x)
        guard abs(dy) < radius else { return true }
        return dx > (shape == .ring ? (radius * radius - dy * dy).squareRoot() : radius * shape.half) + 1
    }

    /// The lowest height at which the figure can be let out of the frame without any straight cut, nil when there is none.
    private static func freeLine(_ mask: Mask, center: CGPoint, radius: CGFloat, shape: Shape) -> CGFloat? {
        let (left, right, roof) = reach(mask, center: center, radius: radius, shape: shape)
        let columns = max(0, left)...min(mask.width - 1, right)
        func beyond(_ y: Int) -> Int { columns.reduce(0) { $0 + (mask[$1, y] && outside($1, y, center: center, radius: radius, shape: shape) ? 1 : 0) } }
        let line: Int
        if shape == .ring {
            guard let free = stride(from: Int(center.y), through: Int(center.y - radius * 0.6), by: -1).first(where: { beyond($0) <= 1 }) else { return nil }
            line = free
        } else {
            line = Int((center.y - radius).rounded())
        }
        guard line > max(roof, 0) else { return nil }
        // Cut by the room above or beside it, or by the picture's own edge.
        guard !columns.contains(where: { mask[$0, max(roof, 1)] }) else { return nil }
        guard !(max(roof, 0)...line).contains(where: { mask[max(left, 1), $0] || mask[min(right, mask.width - 2), $0] }) else { return nil }
        return CGFloat(line)
    }

    /// Measures what would stand outside.
    static func step(_ mask: Mask, body: [Bool], center: CGPoint, radius: CGFloat, line: CGFloat, middle: CGFloat, shape: Shape) -> Step {
        let (left, right, roof) = reach(mask, center: center, radius: radius, shape: shape)
        var area = 0, head = 0, loose = 0, edge = 0, known = 0, faint = 0
        for y in max(roof, 0)...max(Int(line), max(roof, 0)) {
            for x in max(0, left)...min(mask.width - 1, right) where mask[x, y] && outside(x, y, center: center, radius: radius, shape: shape) {
                area += 1
                if CGFloat(y) < center.y - radius * 0.9, abs(CGFloat(x) - middle) < radius * 0.5 { head += 1 }
                if !body[y * mask.width + x] { loose += 1 }
                for (dx, dy) in [(1, 0), (-1, 0), (0, -1), (0, 1)] where !mask[x + dx, y + dy] {
                    edge += 1
                    if let change = mask.difference((x - 2 * dx, y - 2 * dy), (x + 2 * dx, y + 2 * dy)) { known += 1; if change < 14 { faint += 1 } }
                }
            }
        }
        let square = radius * radius
        return Step(area: CGFloat(area) / square, head: CGFloat(head) / square, loose: CGFloat(loose) / CGFloat(max(area, 1)),
                    rough: CGFloat(edge) / CGFloat(max(area, 1)).squareRoot(), faint: CGFloat(faint) / CGFloat(max(known, 1)))
    }
}

/// What is worth waiting a moment for, but no longer: `show` gets nil when the moment has passed, then the thing itself.
enum Patience {
    @MainActor static func show<Value>(after moment: Duration = .milliseconds(350), _ make: () async -> Value?, _ show: @escaping @MainActor (Value?) -> Void) async {
        let early = Task { @MainActor in
            try? await Task.sleep(for: moment)
            if !Task.isCancelled { show(nil) }
        }
        let made = await withTaskCancellationHandler { await make() } onCancel: { early.cancel() }
        early.cancel()
        if !Task.isCancelled { show(made) }
    }
}
