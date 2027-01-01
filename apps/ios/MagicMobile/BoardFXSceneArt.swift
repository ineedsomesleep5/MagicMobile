import SwiftUI

// What the full-screen scenes look like (BoardFXShowStage says where and when): each a function of the rectangles it happens to
// and the time since its deed, and of nothing else of the app, so a sheet of pictures can be drawn from this file on a Mac
// (docs/LESSONS.md, "Board shaders without a simulator"). Every size is a share of the tile it happens to.
enum BoardFXSceneArt {
    /// One rectangle drawn by a shader.
    struct Piece {
        let frame: CGRect
        let shader: Shader
    }

    /// How a scene is lit on this table.
    struct Light {
        /// A bright table: light alone disappears there, so everything has a dark edge and is painted.
        var bright = false
        /// A comic's look: the star and the heat of a slam are only its own.
        var bursts = false
        var library = ShaderLibrary.default
        var solid: Double { bright ? 1 : 0 }
    }

    /// A still of the screen and its size, for what bends the board.
    struct Still {
        let image: Image
        let size: CGSize
    }

    /// Something happening to one tile: where, how long ago, and a number of its own.
    struct Spot {
        let rect: CGRect
        let t: TimeInterval
        let seed: Double
        var color: Color? = nil
        var middle: CGPoint { CGPoint(x: rect.midX, y: rect.midY) }
    }

    static let holy = Color(red: 1, green: 0.84, blue: 0.45)
    static let water = Color(red: 0.22, green: 0.6, blue: 1), deep = Color(red: 0.01, green: 0.05, blue: 0.16)
    static let violet = Color(red: 0.62, green: 0.24, blue: 1)
    static let flame = Color(red: 1, green: 0.42, blue: 0.12)
    static let leaf = Color(red: 0.55, green: 0.95, blue: 0.28)

    static func out(_ t: Double) -> Double { let u = 1 - min(max(t, 0), 1); return 1 - u * u * u }
    static func smooth(_ t: Double) -> Double { let u = min(max(t, 0), 1); return u * u * (3 - 2 * u) }
    static func noise(_ seed: Double, _ i: Int, _ j: Int = 0) -> Double {
        let v = sin(seed * 12.9898 + Double(i) * 78.233 + Double(j) * 37.719) * 43758.5453
        return v - v.rounded(.down)
    }

    // MARK: Pieces

    static func pillar(_ spot: Spot, size: CGFloat, life: Double, light: Light) -> Piece {
        let wide = spot.rect.width * size, frame = CGRect(x: spot.rect.midX - wide * 2.9, y: 0, width: wide * 5.8, height: spot.rect.maxY + wide * 1.5)
        return Piece(frame: frame, shader: light.library.mmPillar(.float2(frame.width / 2, spot.rect.maxY - spot.rect.height * 0.12), .float(wide), .float(spot.t), .float(life),
                                                                  .color(holy), .float(spot.seed), .float(light.solid)))
    }

    /// When the whirl has swallowed what stood there, and when it throws it out again.
    static let swallowed: TimeInterval = 0.4

    /// `dark`: how far the board around it is dimmed. Without a still it is water alone.
    static func whirl(_ spot: Spot, size: CGFloat, life: Double, dark: Double, still: Still?, light: Light) -> Piece {
        let side = max(spot.rect.width, spot.rect.height) * 3.2 * size
        let frame = CGRect(x: spot.rect.midX - side / 2, y: spot.rect.midY - side / 2, width: side, height: side)
        return Piece(frame: frame, shader: light.library.mmWhirl(.float2(frame.size), .float2(frame.origin), .float2(still?.size ?? .zero), .float(spot.t), .float(life), .float(dark),
                                                                 .color(water), .color(deep), .float(spot.seed), .float(light.solid), .image(still?.image ?? blank)))
    }

    static let blank = Image(size: CGSize(width: 1, height: 1)) { $0.fill(Path(CGRect(x: 0, y: 0, width: 1, height: 1)), with: .color(.black)) }

    static func quake(_ spot: Spot, size: CGFloat, life: Double, tint: Color, light: Light) -> Piece {
        let side = max(spot.rect.width, spot.rect.height) * 6.4 * size
        let frame = CGRect(x: spot.rect.midX - side / 2, y: spot.rect.midY - side / 2, width: side, height: side)
        return Piece(frame: frame, shader: light.library.mmQuake(.float2(frame.size), .float(Double(spot.rect.height / side) * 1.0), .float(spot.t), .float(life), .color(tint),
                                                                 .float(spot.seed), .float(light.solid)))
    }

    /// Where the front of a wipe is: it reaches every card as that card goes. `stops`: the middles of those cards and when they go, in order.
    static func front(_ stops: [(y: CGFloat, at: TimeInterval)], way: CGFloat, tile: CGFloat, t: TimeInterval) -> CGFloat {
        guard let first = stops.first, let last = stops.last else { return 0 }
        // In from before the first card, and out past the last as fast as it came.
        let run = max(0.15, last.at - first.at), pace = max(abs(last.y - first.y) / run, tile * 5)
        if t <= first.at { return first.y - way * pace * (first.at - t) }
        if t >= last.at { return last.y + way * pace * (t - last.at) }
        for (a, b) in zip(stops, stops.dropFirst()) where t < b.at {
            return a.y + (b.y - a.y) * (t - a.at) / max(0.001, b.at - a.at)
        }
        return last.y
    }

    static func wave(front: CGFloat, way: CGFloat, tile: CGFloat, screen: CGSize, t: TimeInterval, life: Double, tint: Color, seed: Double, light: Light) -> Piece {
        Piece(frame: CGRect(origin: .zero, size: screen), shader: light.library.mmWave(.float2(screen), .float(front), .float(way), .float(tile), .float(t), .float(life), .color(tint), .float(seed),
                                                                                      .float(light.solid)))
    }

    // MARK: Ribbons

    /// A line with a width of its own at every place: what roots and streams of light are made of.
    struct Ribbon {
        var points: [CGPoint]
        /// The way to its left at each point.
        private let sides: [CGVector]
        let length: CGFloat
        private let along: [CGFloat]

        init(_ points: [CGPoint]) {
            self.points = points
            var sides: [CGVector] = [], along: [CGFloat] = [0]
            for i in points.indices {
                let a = points[max(0, i - 1)], b = points[min(points.count - 1, i + 1)], l = max(0.001, hypot(b.x - a.x, b.y - a.y))
                sides.append(CGVector(dx: -(b.y - a.y) / l, dy: (b.x - a.x) / l))
                if i > 0 { along.append(along[i - 1] + hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)) }
            }
            self.sides = sides
            self.along = along
            length = max(1, along.last ?? 1)
        }

        func at(_ u: Double) -> (point: CGPoint, side: CGVector) {
            let s = CGFloat(min(max(u, 0), 1)) * length
            var i = 0
            while i < along.count - 2, along[i + 1] < s { i += 1 }
            guard points.count > 1 else { return (points.first ?? .zero, .zero) }
            let k = (s - along[i]) / max(0.001, along[i + 1] - along[i]), a = points[i], b = points[i + 1], n = sides[i], m = sides[i + 1]
            return (CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k), CGVector(dx: n.dx + (m.dx - n.dx) * k, dy: n.dy + (m.dy - n.dy) * k))
        }

        /// Its outline from `from` to `to` (0 to 1 along it). `half`: how wide it is to each side; `shift`: how far to its left it lies, in halves.
        func path(from: Double = 0, _ to: Double, shift: Double = 0, scale: Double = 1, half: (Double) -> CGFloat) -> Path {
            guard to > from else { return Path() }
            let steps = max(3, Int((to - from) * Double(length) / 7))
            var left: [CGPoint] = [], right: [CGPoint] = []
            for i in 0...min(steps, 70) {
                let u = from + (to - from) * Double(i) / Double(min(steps, 70)), (p, n) = at(u), w = half(u), c = w * shift, h = w * scale
                left.append(CGPoint(x: p.x + n.dx * (c + h), y: p.y + n.dy * (c + h)))
                right.append(CGPoint(x: p.x + n.dx * (c - h), y: p.y + n.dy * (c - h)))
            }
            var path = Path()
            path.addLines(left + right.reversed())
            path.closeSubpath()
            return path
        }

        /// What a shader needs to know of it: place, half width and length so far, at thirty places.
        func measured(_ to: Double, half: (Double) -> CGFloat) -> [Float] {
            (0...30).flatMap { i -> [Float] in
                let u = to * Double(i) / 30, p = at(u).point
                return [Float(p.x), Float(p.y), Float(half(u)), Float(u * Double(length))]
            }
        }
    }

    static func curve(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ count: Int = 22) -> [CGPoint] {
        (0...count).map { i in
            let t = CGFloat(i) / CGFloat(count), u = 1 - t, w = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
            return CGPoint(x: a.x * w.0 + b.x * w.1 + c.x * w.2 + d.x * w.3, y: a.y * w.0 + b.y * w.1 + c.y * w.2 + d.y * w.3)
        }
    }

    // MARK: Green

    /// Roots that come up from the edge of the table in front of their player and close around each tile; then their leaves burst.
    /// `ground`: that edge. `seat`: the portrait, which they leave free. `lead`: how long before the deed they set out.
    static func roots(_ spots: [Spot], ground: CGFloat, seat: CGRect, size: CGFloat, lead: TimeInterval, life: Double, light: Light, in context: inout GraphicsContext) {
        guard let first = spots.first else { return }
        let below = ground > first.rect.midY, up: CGFloat = below ? -1 : 1, wide = first.rect.width * size
        // Warm light on the table: where they come from, and under what they hold.
        let dawn = smooth((first.t + lead) / 0.22) * life
        func pool(_ c: CGPoint, _ r: CGFloat, _ strength: Double) {
            var layer = context
            if !light.bright { layer.blendMode = .plusLighter }
            let warm = light.bright ? Color(red: 0.36, green: 0.58, blue: 0.05) : Color(red: 0.50, green: 0.60, blue: 0.10)
            layer.opacity = strength * dawn
            layer.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.8, width: r * 2, height: r * 1.6)),
                       with: .radialGradient(Gradient(stops: [.init(color: warm.opacity(0.8), location: 0), .init(color: warm.opacity(0.28), location: 0.5), .init(color: warm.opacity(0), location: 1)]),
                                             center: c, startRadius: 0, endRadius: r))
        }
        pool(CGPoint(x: seat.midX, y: ground), wide * 2.7, light.bright ? 0.5 : 0.8)
        for spot in spots.prefix(5) { pool(spot.middle, wide * (spots.count == 1 ? 2.1 : 1.5), 0.8 * smooth((spot.t + lead * 0.5) / 0.3)) }

        // One thing is held from both sides, several by one root each.
        let strands = spots.flatMap { spot in (spots.count == 1 ? [-1.0, 1.0] : [spot.rect.midX < seat.midX ? -1.0 : 1.0]).map { (spot, $0) } }
        for (index, (spot, hand)) in strands.prefix(6).enumerated() {
            let r = spot.rect, seed = spot.seed + Double(index) * 3.7
            let same = strands[..<index].filter { $0.1 == hand }.count
            // Out of the ground beside the portrait, never over the life.
            let base = CGPoint(x: seat.midX + CGFloat(hand) * (seat.width * 0.5 + wide * (0.62 + 0.72 * CGFloat(same))), y: ground - up * wide * 0.5)
            let gap = r.width * 0.07, box = r.insetBy(dx: -gap, dy: -gap), foot = below ? box.maxY : box.minY, head = below ? box.minY : box.maxY
            let side = hand < 0 ? box.minX : box.maxX, far = hand < 0 ? box.maxX : box.minX
            let enter = CGPoint(x: side, y: foot + (head - foot) * 0.18)
            let reach = abs(enter.y - base.y), sway = CGFloat(hand) * min(wide * 1.3, reach * 0.34) * CGFloat(0.55 + 0.9 * noise(seed, 4))
            var line = curve(base, CGPoint(x: base.x + sway * 0.9, y: base.y + up * reach * 0.42), CGPoint(x: enter.x + sway * (0.9 + 0.4 * noise(seed, 1)), y: enter.y - up * reach * 0.30), enter)
            // Up the side, over the corner, along the far edge and a little down the other side.
            let c = r.width * 0.16
            line += [CGPoint(x: side, y: head - up * c * 1.6)] + curve(CGPoint(x: side, y: head - up * c), CGPoint(x: side, y: head), CGPoint(x: side, y: head), CGPoint(x: side + (far > side ? c : -c), y: head), 5)
            line += [CGPoint(x: (side + far) / 2, y: head + up * gap * 0.6)] + curve(CGPoint(x: far + (far > side ? -c : c), y: head), CGPoint(x: far, y: head), CGPoint(x: far, y: head), CGPoint(x: far, y: head - up * c), 5)
            line.append(CGPoint(x: far, y: head - up * r.height * 0.42))
            // It wanders a little; round the card it lies close.
            let n = line.count
            line = line.enumerated().map { i, p in
                let u = Double(i) / Double(n), w = (sin(u * 15 + seed) * 0.11 + sin(u * 37 + seed * 2) * 0.03) * Double(wide) * max(0.16, 1 - u * 1.5)
                return CGPoint(x: p.x + CGFloat(w), y: p.y)
            }
            let ribbon = Ribbon(line)
            // At the card when the deed falls, around it a fifth of a second later.
            let share = Double(Ribbon(Array(line.prefix(23))).length / ribbon.length), t = spot.t + lead
            let grown = t < lead ? share * pow(smooth(t / lead), 0.8) : share + (1 - share) * out((t - lead) / 0.24)
            guard grown > 0.01 else { continue }
            let thin = pow(life, 0.7), thick = wide * (spots.count == 1 ? 0.27 : 0.23)
            func half(_ u: Double) -> CGFloat {
                let taper = u < share ? 1 - 0.62 * pow(u / share, 0.7) : 0.38 - 0.24 * (u - share) / max(0.01, 1 - share)
                return thick * CGFloat(taper * thin * min(1, (grown - u) * Double(ribbon.length) / Double(thick * 2.2) + 0.04) * (1 + 0.10 * sin(u * 31 + seed)))
            }
            // Thin ones that leave it on the way.
            let shoots: [(ribbon: Ribbon, at: Double, half: CGFloat)] = (0..<3).map { k in
                let at = share * (0.24 + 0.24 * Double(k)), (p, s) = ribbon.at(at), way: CGFloat = (k % 2 == 0 ? 1 : -1), long = wide * (0.95 - 0.2 * CGFloat(k))
                let a = ribbon.at(at + 0.03).point, l = max(0.001, hypot(a.x - p.x, a.y - p.y)), f = CGVector(dx: (a.x - p.x) / l, dy: (a.y - p.y) / l)
                func step(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: p.x + (f.dx * x + s.dx * way * y) * long, y: p.y + (f.dy * x + s.dy * way * y) * long) }
                return (Ribbon(curve(p, step(0.55, 0.12), step(0.85, 0.75), step(0.42, 0.86), 12)), at, half(at) * 0.5)
            }
            context.drawLayer { layer in
                // Behind the hand: it comes from under the edge, with no cut end.
                layer.clip(to: Path(below ? CGRect(x: -500, y: -500, width: 2000, height: ground + 500) : CGRect(x: -500, y: ground, width: 2000, height: 3000)))
                func draw(_ ribbon: Ribbon, _ to: Double, _ half: @escaping (Double) -> CGFloat) {
                    // Its shadow, its own light on the table, a dark edge, and the bark.
                    layer.fill(ribbon.path(to, scale: 1.25, half: half).offsetBy(dx: 3, dy: 5), with: .color(.black.opacity(0.35)))
                    var glow = layer
                    if !light.bright { glow.blendMode = .plusLighter }
                    glow.fill(ribbon.path(to, scale: 1.9, half: half), with: .color(leaf.opacity(light.bright ? 0.14 : 0.10)))
                    layer.fill(ribbon.path(to) { half($0) + 1.4 }, with: .color(Color(red: 0.045, green: 0.035, blue: 0.015)))
                    let line = ribbon.measured(to, half: half)
                    layer.fill(ribbon.path(to, half: half), with: .shader(light.library.mmBark(.floatArray(line), .float(to * Double(ribbon.length)), .float(spot.t), .color(leaf), .float(seed))))
                }
                for shoot in shoots where grown > shoot.at {
                    let to = out((grown - shoot.at) * 3.4)
                    draw(shoot.ribbon, to, { shoot.half * CGFloat((1 - 0.86 * $0) * min(1, (to - $0) * 5 + 0.05)) })
                }
                draw(ribbon, grown, half)
                // Leaves, left and right by turns, each opening as the root passes.
                for k in 0..<7 {
                    let at = 0.16 + 0.12 * Double(k) + 0.03 * noise(seed, k, 9), open = out((grown - at) * 5), gone = smooth((spot.t - 0.36) / 0.12)
                    guard open > 0, gone < 1 else { continue }
                    let (p, s) = ribbon.at(at), way: Double = k % 2 == 0 ? 1 : -1, w = half(at)
                    let angle = atan2(Double(s.dy) * way, Double(s.dx) * way) + (noise(seed, k) - 0.5) * 0.9 + way * 0.45 * (below ? -1 : 1)
                    leafShape(at: CGPoint(x: p.x + s.dx * CGFloat(way) * w * 0.7, y: p.y + s.dy * CGFloat(way) * w * 0.7), long: wide * (0.30 + 0.24 * noise(seed, k, 2)) * CGFloat(open * thin), angle: angle,
                              opacity: 1 - gone, light: light, in: &layer)
                }
            }
        }
        // The leaves burst from around it and sail off.
        for spot in spots.prefix(5) {
            let q = (spot.t - 0.34) / 0.42, count = spots.count == 1 ? 18 : 9
            guard q > 0, q < 1 else { continue }
            for k in 0..<count {
                let a = (Double(k) + 0.7 * noise(spot.seed, k)) / Double(count) * 2 * .pi, far = (0.9 + 1.5 * noise(spot.seed, k, 3)) * out(q)
                let r = Double(wide) * (0.45 + far), fall = Double(wide) * 0.5 * q * q
                let p = CGPoint(x: spot.rect.midX + cos(a) * r, y: spot.rect.midY + sin(a) * r * 1.1 + fall)
                leafShape(at: p, long: wide * (0.34 + 0.24 * noise(spot.seed, k, 5)), angle: a + q * 3.4 * (noise(spot.seed, k, 7) - 0.5) * 2, opacity: (1 - q * q) * min(1, life * 2), light: light, in: &context)
            }
        }
    }

    private static func leafShape(at p: CGPoint, long: CGFloat, angle: Double, opacity: Double, light: Light, in context: inout GraphicsContext) {
        guard long > 0.5, opacity > 0.01 else { return }
        var layer = context
        layer.opacity = opacity
        layer.translateBy(x: p.x, y: p.y)
        layer.rotate(by: .radians(angle))
        let w = long * 0.34
        var shape = Path()
        shape.move(to: .zero)
        shape.addCurve(to: CGPoint(x: long, y: 0), control1: CGPoint(x: long * 0.2, y: -w * 1.3), control2: CGPoint(x: long * 0.7, y: -w))
        shape.addCurve(to: .zero, control1: CGPoint(x: long * 0.7, y: w), control2: CGPoint(x: long * 0.2, y: w * 1.3))
        layer.stroke(shape, with: .color(Color(red: 0.02, green: 0.06, blue: 0.015).opacity(0.9)), lineWidth: max(1, long * 0.06))
        // One half catches the light, whichever way the leaf has turned.
        let top = sin(angle) * 0.5 + cos(angle) * 0.86 > 0 ? -1.0 : 1.0
        layer.fill(shape, with: .linearGradient(Gradient(stops: [.init(color: Color(red: 0.62, green: 0.90, blue: 0.28), location: 0), .init(color: Color(red: 0.30, green: 0.62, blue: 0.13), location: 0.48),
                                                                 .init(color: Color(red: 0.10, green: 0.30, blue: 0.07), location: 0.53), .init(color: Color(red: 0.16, green: 0.40, blue: 0.09), location: 1)]),
                                                startPoint: CGPoint(x: long * 0.5, y: w * top), endPoint: CGPoint(x: long * 0.5, y: -w * top)))
        var vein = Path()
        vein.move(to: CGPoint(x: -long * 0.1, y: 0)); vein.addLine(to: CGPoint(x: long * 0.86, y: 0))
        layer.stroke(vein, with: .color(Color(red: 0.80, green: 1, blue: 0.48).opacity(0.8)), lineWidth: max(0.6, long * 0.03))
    }

    // MARK: Tokens

    /// Lights from what made them, one to each token, and a ring as each lands; the last one's goes round them all.
    static func swarm(_ spots: [Spot], from: CGPoint, size: CGFloat, life: Double, tint: Color, light: Light, in context: inout GraphicsContext) {
        guard let first = spots.first else { return }
        let travel = 0.3, wide = first.rect.width * size
        for (k, spot) in spots.enumerated() {
            let to = spot.middle, way: CGFloat = k % 2 == 0 ? 1 : -1, l = max(1, hypot(to.x - from.x, to.y - from.y))
            let n = CGVector(dx: -(to.y - from.y) / l * way, dy: (to.x - from.x) / l * way), bow = l * (0.16 + 0.26 * CGFloat(noise(spot.seed, k)))
            let line = Ribbon(curve(from, CGPoint(x: from.x + (to.x - from.x) * 0.2 + n.dx * bow, y: from.y + (to.y - from.y) * 0.2 + n.dy * bow),
                                    CGPoint(x: from.x + (to.x - from.x) * 0.75 + n.dx * bow * 0.8, y: from.y + (to.y - from.y) * 0.75 + n.dy * bow * 0.8), to, 18))
            let p = (spot.t + travel) / travel
            if p > 0, p < 1.45 {
                let head = min(1, pow(max(0, p), 1.25)), tail = min(1, pow(max(0, p - 0.45), 1.25))
                comet(line, tail, head, width: wide * 0.13, tint: tint, opacity: life, light: light, in: &context)
            }
            // Its landing: a ring, and what it throws up.
            let q = spot.t / 0.3
            guard q >= 0, q < 1 else { continue }
            let r = wide * (0.5 + 0.75 * out(q))
            ring(CGRect(x: to.x - r, y: to.y - r, width: r * 2, height: r * 2), width: wide * 0.12 * (1 - q), tint: tint, opacity: (1 - q) * life, light: light, round: true, in: &context)
            for s in 0..<9 {
                let a = Double(s) / 9 * 2 * .pi + noise(spot.seed, s) * 0.7, far = Double(wide) * (0.45 + (0.7 + 0.8 * noise(spot.seed, s, 2)) * out(q))
                spark(CGPoint(x: to.x + cos(a) * far, y: to.y + sin(a) * far), long: wide * 0.3 * (1 - q), angle: a, tint: tint, opacity: (1 - q) * life, light: light, in: &context)
            }
        }
        // All of them, once.
        guard let last = spots.map(\.t).min(), last >= 0, last < 0.4 else { return }
        let all = spots.map(\.rect).reduce(first.rect) { $0.union($1) }
        for k in 0..<2 {
            let q = (last - Double(k) * 0.08) / 0.32
            guard q > 0, q < 1 else { continue }
            let grow = wide * (0.4 + 1.3 * out(q))
            ring(all.insetBy(dx: -grow, dy: -grow), width: wide * 0.16 * (1 - q), tint: tint, opacity: (1 - q) * life, light: light, round: true, in: &context)
        }
    }

    private static func comet(_ line: Ribbon, _ tail: Double, _ head: Double, width: CGFloat, tint: Color, opacity: Double, light: Light, in context: inout GraphicsContext) {
        guard head > tail else { return }
        var layer = context
        layer.opacity = opacity
        func half(_ u: Double) -> CGFloat { width * CGFloat(pow((u - tail) / (head - tail), 0.8)) }
        let end = line.at(head).point
        if light.bright {
            layer.fill(line.path(from: tail, head) { half($0) + 2 }, with: .color(.black.opacity(0.55)))
            layer.fill(Path(ellipseIn: CGRect(x: end.x - width * 1.7, y: end.y - width * 1.7, width: width * 3.4, height: width * 3.4)), with: .color(.black.opacity(0.5)))
        }
        if !light.bright { layer.blendMode = .plusLighter }
        layer.fill(line.path(from: tail, head, scale: 2.3, half: half), with: .color(tint.opacity(0.28)))
        layer.fill(line.path(from: tail, head, half: half), with: .color(tint))
        layer.fill(line.path(from: tail + (head - tail) * 0.4, head, scale: 0.45, half: half), with: .color(.white.opacity(0.95)))
        guard head < 1 else { return }
        layer.fill(Path(ellipseIn: CGRect(x: end.x - width * 3, y: end.y - width * 3, width: width * 6, height: width * 6)),
                   with: .radialGradient(Gradient(colors: [.white, tint, tint.opacity(0)]), center: end, startRadius: 0, endRadius: width * 3))
    }

    private static func ring(_ rect: CGRect, width: CGFloat, tint: Color, opacity: Double, light: Light, round: Bool = false, in context: inout GraphicsContext) {
        guard width > 0.2, opacity > 0.01 else { return }
        var layer = context
        layer.opacity = opacity
        let path = round ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) * 0.2)
        glow(path, width: width, tint: tint, light: light, in: &layer)
    }

    /// A line of light: a soft edge, its colour, a white core. On a bright table it stands on its own dark.
    private static func glow(_ path: Path, width: CGFloat, tint: Color, light: Light, in layer: inout GraphicsContext) {
        func line(_ color: Color, _ w: CGFloat) { layer.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round)) }
        if light.bright { line(.black.opacity(0.28), width * 3.4 + 3); line(.black.opacity(0.45), width * 1.8 + 2) } else { layer.blendMode = .plusLighter; line(tint.opacity(0.22), width * 3.6 + 2) }
        line(tint.opacity(light.bright ? 1 : 0.6), width * 1.5 + 1)
        line(.white.opacity(0.95), width * 0.5 + 0.4)
    }

    private static func spark(_ p: CGPoint, long: CGFloat, angle: Double, tint: Color, opacity: Double, light: Light, in context: inout GraphicsContext) {
        guard long > 0.8 else { return }
        var line = Path()
        line.move(to: p); line.addLine(to: CGPoint(x: p.x + cos(angle) * long, y: p.y + sin(angle) * long))
        var layer = context
        layer.opacity = opacity
        if light.bright { layer.stroke(line, with: .color(.black.opacity(0.5)), style: StrokeStyle(lineWidth: long * 0.28 + 1.6, lineCap: .round)) }
        layer.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: long * 0.26, lineCap: .round))
        layer.stroke(line, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: long * 0.1, lineCap: .round))
    }

    // MARK: Ramp

    /// Light stands up out of each land and runs together over their player: there a bead for each joins a ring, and the ring closes.
    static func ramp(_ spots: [Spot], to: CGPoint, size: CGFloat, life: Double, tint: Color, light: Light, in context: inout GraphicsContext) {
        guard let first = spots.first else { return }
        let wide = first.rect.width * size, up: CGFloat = to.y > first.rect.midY ? -1 : 1, travel = 0.34, count = spots.count
        let crown = wide * 1.35
        let joined = spots.map { max(0, min(1, ($0.t - travel) / 0.05)) }.reduce(0, +)
        for (k, spot) in spots.enumerated() where spot.t > 0 {
            let color = spot.color ?? tint, r = spot.rect, q = spot.t / 0.42
            // The land gives its light: a sheet that rises from it.
            if q < 1 {
                let tall = r.height * (0.6 + 2.0 * out(q)), sheet = CGRect(x: r.minX, y: r.maxY - tall, width: r.width, height: tall)
                var layer = context
                layer.opacity = (1 - q) * life
                if light.bright { layer.fill(Path(roundedRect: sheet, cornerRadius: r.width * 0.12), with: .linearGradient(Gradient(colors: [.black.opacity(0), .black.opacity(0.45)]), startPoint: CGPoint(x: 0, y: sheet.minY), endPoint: CGPoint(x: 0, y: sheet.maxY))) }
                if !light.bright { layer.blendMode = .plusLighter }
                layer.fill(Path(roundedRect: sheet, cornerRadius: r.width * 0.12), with: .linearGradient(Gradient(colors: [color.opacity(0), color.opacity(0.75), .white.opacity(0.9)]), startPoint: CGPoint(x: 0, y: sheet.minY), endPoint: CGPoint(x: 0, y: sheet.maxY)))
            }
            // And it runs to the ring, to a place of its own there.
            let a = Double(k) / Double(count) * 2 * .pi - .pi / 2 + spot.t * 2.2, seat = CGPoint(x: to.x + cos(a) * crown, y: to.y + sin(a) * crown)
            let from = CGPoint(x: r.midX, y: r.minY + r.height * 0.2), lift = wide * (1.3 + 0.5 * CGFloat(noise(spot.seed, k)))
            let line = Ribbon(curve(from, CGPoint(x: from.x, y: from.y + up * lift), CGPoint(x: seat.x + (from.x < to.x ? -1 : 1) * wide * 0.7, y: seat.y + up * lift * 0.8), seat, 18))
            let p = (spot.t - 0.04) / travel
            if p > 0, p < 1.5 { comet(line, min(1, max(0, p - 0.5)), min(1, smooth(p * 0.9 + 0.1)), width: wide * 0.17, tint: color, opacity: life, light: light, in: &context) }
            if spot.t > travel { bead(seat, wide * 0.21, color, opacity: life, light: light, in: &context) }
        }
        guard joined > 0 else { return }
        // The ring fills as they come, and flares when the last is in.
        let share = joined / Double(count), latest = spots.map(\.t).min() ?? 0, flare = (latest - travel) / 0.4
        var arc = Path()
        arc.addArc(center: to, radius: crown, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * share), clockwise: false)
        var layer = context
        layer.opacity = life
        glow(arc, width: wide * 0.09, tint: tint, light: light, in: &layer)
        for k in 0..<2 {
            let q = (flare - Double(k) * 0.2) / 0.8
            guard q > 0, q < 1 else { continue }
            let r = crown * (1 + 1.5 * out(q))
            ring(CGRect(x: to.x - r, y: to.y - r, width: r * 2, height: r * 2), width: wide * 0.17 * (1 - q), tint: tint, opacity: (1 - q) * life, light: light, round: true, in: &context)
        }
    }

    private static func bead(_ p: CGPoint, _ r: CGFloat, _ color: Color, opacity: Double, light: Light, in context: inout GraphicsContext) {
        var layer = context
        layer.opacity = opacity
        layer.fill(Path(ellipseIn: CGRect(x: p.x - r - 1.5, y: p.y - r - 1.5, width: r * 2 + 3, height: r * 2 + 3)), with: .color(.black.opacity(0.7)))
        layer.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                   with: .radialGradient(Gradient(colors: [.white, color, color]), center: CGPoint(x: p.x - r * 0.35, y: p.y - r * 0.4), startRadius: 0, endRadius: r * 1.5))
    }

    // MARK: Planeswalker and extra turn

    /// A way opens behind the card and closes again.
    static func gate(_ spot: Spot, size: CGFloat, life: Double, tint: Color, light: Light) -> Piece {
        let h = spot.rect.height * size, side = h * 6, t = spot.t + 0.25
        let open = out((t - 0.1) / 0.26) * (1 - smooth((spot.t - 0.26) / 0.16)), there = smooth(t / 0.08) * (1 - smooth((spot.t - 0.4) / 0.1))
        let frame = CGRect(x: spot.rect.midX - side / 2, y: spot.rect.midY - side / 2, width: side, height: side)
        return Piece(frame: frame, shader: light.library.mmGate(.float2(frame.size), .float2(spot.rect.width / side, spot.rect.height / side), .float(0.56 * (0.55 + 0.45 * out(t / 0.2))), .float(open), .float(there), .float(light.bursts ? 1 : 0),
                                                                .float(t), .float(life), .color(tint), .float(spot.seed), .float(light.solid)))
    }

    /// It stands: two rings from the card's own edge.
    static func stands(_ spot: Spot, after: TimeInterval, size: CGFloat, life: Double, tint: Color, light: Light, in context: inout GraphicsContext) {
        let h = spot.rect.height * size
        for k in 0..<2 {
            let q = (spot.t - after - Double(k) * 0.09) / 0.36
            guard q > 0, q < 1 else { continue }
            let r = h * (0.55 + 1.5 * out(q))
            ring(CGRect(x: spot.rect.midX - r, y: spot.rect.midY - r, width: r * 2, height: r * 2), width: h * 0.10 * (1 - q), tint: tint, opacity: (1 - q) * life, light: light, round: true, in: &context)
        }
    }

    /// How long the hand takes to go round.
    static let hour: TimeInterval = 0.58

    static func dial(at c: CGPoint, radius: CGFloat, t: TimeInterval, life: Double, tint: Color, light: Light) -> Piece {
        let side = radius * 2 * 1.75 * CGFloat(0.84 + 0.16 * out(t / 0.18))
        let frame = CGRect(x: c.x - side / 2, y: c.y - side / 2, width: side, height: side)
        return Piece(frame: frame, shader: light.library.mmDial(.float2(frame.size), .float(smooth(t / hour) * 0.9999), .float(t - hour + 0.03), .float(life * smooth(t / 0.1)), .color(tint), .float(5.5),
                                                                .float(light.solid)))
    }

    // MARK: Words

    /// Letters that come down one by one from twice their size, white-hot, and cool into the look's own metal. `start`: when each does.
    static func letters(_ text: String, at middle: CGPoint, width: CGFloat, points: CGFloat, font: (CGFloat) -> Font, face: [Color], hot: Color, t: TimeInterval, land: TimeInterval,
                        start: (Int) -> TimeInterval, opacity: Double, in context: inout GraphicsContext) {
        let room = CGSize(width: 4000, height: 400)
        func wide(_ part: Substring, _ size: CGFloat) -> CGFloat { part.isEmpty ? 0 : context.resolve(Text(String(part)).font(font(size))).measure(in: room).width }
        let whole = wide(text[...], points), size = points * min(1, width / max(1, whole)), scale = size / points
        let set = font(size), left = middle.x - whole * scale / 2
        var drawn = context
        drawn.opacity = opacity
        drawn.addFilter(.shadow(color: .black.opacity(0.95), radius: size * 0.05, y: size * 0.03))
        drawn.addFilter(.shadow(color: .black.opacity(0.7), radius: size * 0.16, y: size * 0.05))
        var glow = context
        glow.blendMode = .plusLighter
        for (index, letter) in text.enumerated() where letter != " " {
            let since = t - start(index), p = since / land
            guard p > 0 else { continue }
            let word = Text(String(letter)).font(set), before = text.prefix(index), to = wide(text.prefix(index + 1), points) * scale
            let half = context.resolve(word).measure(in: room), at = CGPoint(x: left + (wide(before, points) * scale + to) / 2, y: middle.y)
            // Down from above the table, and a little give as it sets.
            let big = p < 1 ? 1 + 1.3 * (1 - out(p)) : 1 + 0.07 * sin(.pi * min(1, (since - land) / 0.14)), heat = 1 - smooth((since - land * 0.7) / 0.34)
            func put(_ style: GraphicsContext.Shading, _ layer: GraphicsContext, _ opacity: Double) {
                var one = layer
                one.opacity *= opacity
                one.translateBy(x: at.x, y: at.y)
                one.scaleBy(x: big, y: big)
                var ready = one.resolve(word)
                ready.shading = style
                one.draw(ready, at: .zero)
            }
            put(.linearGradient(Gradient(colors: face), startPoint: CGPoint(x: 0, y: -half.height * 0.3), endPoint: CGPoint(x: 0, y: half.height * 0.32)), drawn, min(1, p * 2.5))
            guard heat > 0.01 else { continue }
            var halo = glow
            halo.opacity = opacity
            halo.addFilter(.shadow(color: hot, radius: size * 0.22))
            put(.color(Color(red: 1, green: 0.97, blue: 0.86)), halo, heat * min(1, p * 2.5))
        }
    }

    /// The one light over everything: strongest where it comes from.
    static func flash(_ strength: Double, from c: CGPoint, tint: Color, screen: CGSize, light: Light, in context: inout GraphicsContext) {
        guard strength > 0.005 else { return }
        var layer = context
        if !light.bright { layer.blendMode = .plusLighter }
        layer.opacity = strength
        layer.fill(Path(CGRect(origin: .zero, size: screen)), with: .radialGradient(Gradient(colors: [tint, tint.opacity(0.5)]), center: c, startRadius: 0, endRadius: max(screen.width, screen.height) * 0.7))
    }

    /// How often a loop has gone round: the number comes down and a ring runs out from it. `t`: since it last changed.
    static func count(_ number: Int, at c: CGPoint, points: CGFloat, font: (CGFloat) -> Font, face: [Color], tint: Color, t: TimeInterval, light: Light, in context: inout GraphicsContext) {
        let R = points * 1.35
        var layer = context
        layer.fill(Path(ellipseIn: CGRect(x: c.x - R * 1.3, y: c.y - R * 1.3, width: R * 2.6, height: R * 2.6)),
                   with: .radialGradient(Gradient(stops: [.init(color: .black.opacity(0.68), location: 0), .init(color: .black.opacity(0.5), location: 0.6), .init(color: .black.opacity(0), location: 1)]),
                                         center: c, startRadius: 0, endRadius: R * 1.3))
        // Two arcs that chase each other round: they turn a third further with every round.
        let turn = (Double(number) - (1 - out(t / 0.3))) * 120
        for side in 0..<2 {
            var arc = Path()
            arc.addArc(center: c, radius: R, startAngle: .degrees(turn + Double(side) * 180), endAngle: .degrees(turn + Double(side) * 180 + 132), clockwise: false)
            glow(arc, width: points * 0.06, tint: tint, light: light, in: &layer)
        }
        let q = t / 0.36
        if q > 0, q < 1 {
            let r = R * (1 + 0.8 * out(q))
            ring(CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2), width: points * 0.12 * (1 - q), tint: tint, opacity: 1 - q, light: light, round: true, in: &context)
        }
        letters("×\(number)", at: c, width: R * 1.7, points: points, font: font, face: face, hot: tint, t: t, land: 0.1, start: { _ in -0.02 }, opacity: 1, in: &context)
    }

    /// A star: a long thin light up and down and a longer one across, `p` 0 to 1 from nothing to nothing.
    static func star(_ p: Double, at c: CGPoint, tall: CGFloat, tint: Color, light: Light, in context: inout GraphicsContext) {
        guard p > 0, p < 1 else { return }
        let q = CGFloat(sin(p * .pi)), up = CGSize(width: tall * (0.02 + 0.035 * q), height: tall * (1.1 + 0.9 * q)), across = CGSize(width: tall * (1.4 + 1.6 * q), height: tall * 0.022)
        func needle(_ size: CGSize, _ grow: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - size.width / 2 - grow, y: c.y - size.height / 2 - grow, width: size.width + grow * 2, height: size.height + grow * 2)) }
        var layer = context
        layer.opacity = q
        if light.bright { for size in [up, across] { layer.fill(needle(size, 3), with: .color(.black.opacity(0.35))) } } else { layer.blendMode = .plusLighter }
        let r = tall * 0.55
        layer.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                   with: .radialGradient(Gradient(colors: [tint.opacity(0.75), tint.opacity(0.2), tint.opacity(0)]), center: c, startRadius: 0, endRadius: r))
        for size in [up, across] {
            layer.fill(needle(size, tall * 0.012), with: .color(tint.opacity(0.7)))
            layer.fill(needle(size, 0), with: .color(.white))
        }
    }

    /// Two rings that run out one after the other. `t`: since the first set off; both are gone after `rings`.
    static let rings: TimeInterval = 0.9
    static func rings(at c: CGPoint, from: CGFloat, to: CGFloat, t: TimeInterval, tint: Color, light: Light, in context: inout GraphicsContext) {
        for (start, length) in [(0.0, 0.6), (0.14, 0.75)] {
            let q = (t - start) / length
            guard q > 0, q < 1 else { continue }
            let r = from + (to - from) * CGFloat(out(q))
            ring(CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2), width: to * (0.03 * (1 - q) + 0.004), tint: tint, opacity: 1 - q, light: light, round: true, in: &context)
        }
    }

    // MARK: A gold card turns over

    /// What a gold card does in one look only, and of what it is made (docs/MOTION.md, "Each style's own").
    enum Gold { case star, line, gilding, dust, constellation, crack }

    /// `t`: since it began to turn; it stands on its edge at `edge` and lies by about 0.45. Everything is gone after `goldEnds`.
    static let edge: TimeInterval = 0.14, goldEnds: TimeInterval = 1.3
    static func gold(_ kind: Gold, card: CGRect, t: TimeInterval, tint: Color, light: Light, in context: inout GraphicsContext) {
        let c = CGPoint(x: card.midX, y: card.midY), tall = card.height, corner = card.width * 0.05
        // Once round the card from the middle of its head.
        func edgeLine(_ from: Double, _ to: Double) -> Path {
            let box = card.insetBy(dx: -tall * 0.012, dy: -tall * 0.012)
            var round = Path()
            round.move(to: CGPoint(x: box.midX, y: box.minY))
            for (corner1, next) in [(CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.maxX, y: box.midY)), (CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.midX, y: box.maxY)),
                                    (CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.minX, y: box.midY)), (CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.midX, y: box.minY))] {
                round.addArc(tangent1End: corner1, tangent2End: next, radius: corner)
                round.addLine(to: next)
            }
            return round.trimmedPath(from: max(0, from), to: min(1, to))
        }
        func glint(_ p: CGPoint, _ r: CGFloat, _ opacity: Double, _ color: Color, in layer: inout GraphicsContext) {
            guard r > 0.3, opacity > 0.01 else { return }
            var path = Path()
            for k in 0..<8 {
                let a = Double(k) * .pi / 4 - .pi / 2, far = k % 2 == 0 ? r : r * 0.16, at = CGPoint(x: p.x + cos(a) * far, y: p.y + sin(a) * far)
                if k == 0 { path.move(to: at) } else { path.addLine(to: at) }
            }
            path.closeSubpath()
            layer.fill(path, with: .color(color.opacity(opacity)))
        }
        let pale = Color(red: 1, green: 0.97, blue: 0.86)

        switch kind {
        case .star:
            let since = t - edge
            if since > 0, since < 0.3 {
                let r = tall * 1.5
                var layer = context
                if !light.bright { layer.blendMode = .plusLighter }
                layer.opacity = 0.55 * min(1, since / 0.034) * pow(1 - since / 0.3, 2)
                layer.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .radialGradient(Gradient(colors: [tint, tint.opacity(0.4), tint.opacity(0)]), center: c, startRadius: 0, endRadius: r))
            }
            // The star is gone before the rings set off: together they are a gun sight.
            star((since + 0.16) / 0.24, at: c, tall: tall, tint: tint, light: light, in: &context)
            rings(at: c, from: tall * 0.25, to: tall * 1.5, t: since - 0.08, tint: tint, light: light, in: &context)

        case .line:
            // One thin line goes round and is drawn in behind itself.
            let head = smooth((t - edge) / 0.62), tail = smooth((t - edge - 0.3) / 0.62)
            guard head > tail else { return }
            var layer = context
            if light.bright { layer.stroke(edgeLine(tail, head), with: .color(.black.opacity(0.35)), lineWidth: 2.6) }
            layer.stroke(edgeLine(tail, head), with: .color(tint), lineWidth: 1.4)
            layer.stroke(edgeLine(max(tail, head - 0.07), head), with: .color(.white), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

        case .gilding:
            // Leaf laid on the edge from the head down both sides; where it has just been laid it is still bright.
            let p = smooth((t - edge) / 0.5) * 0.5, fade = 1 - smooth((t - 0.95) / 0.3)
            guard p > 0, fade > 0 else { return }
            var layer = context
            layer.opacity = fade
            for (from, to, tip) in [(0.0, p, p), (1 - p, 1.0, 1 - p)] {
                let laid = edgeLine(from, to)
                layer.stroke(laid, with: .color(Color(red: 0.30, green: 0.16, blue: 0.04)), lineWidth: tall * 0.030 + 1.6)
                layer.stroke(laid, with: .linearGradient(Gradient(colors: [pale, tint, Color(red: 0.62, green: 0.38, blue: 0.10), tint]), startPoint: CGPoint(x: card.minX, y: card.minY), endPoint: CGPoint(x: card.maxX, y: card.maxY)), lineWidth: tall * 0.030)
                let wet = tip < 0.5 ? edgeLine(max(0, tip - 0.06), tip) : edgeLine(tip, min(1, tip + 0.06))
                layer.stroke(wet, with: .color(pale.opacity(1 - smooth((t - edge - 0.45) / 0.15))), style: StrokeStyle(lineWidth: tall * 0.036, lineCap: .round))
            }
            for (k, u) in [0.11, 0.34, 0.62, 0.88].enumerated() {
                let since = (t - edge - 0.5 * (u < 0.5 ? u : 1 - u) * 2 - 0.08) / 0.34, at = edgeLine(0, u).currentPoint ?? c
                glint(at, tall * (k % 2 == 0 ? 0.085 : 0.06) * CGFloat(sin(.pi * min(max(since, 0), 1))), fade, pale, in: &context)
            }

        case .dust:
            // It lies down heavily, and warm brass dust falls from under it and off its sides.
            let since = t - 0.3
            guard since > 0 else { return }
            for k in 0..<10 {
                let q = since / (0.45 + 0.3 * noise(9, k))
                guard q < 1 else { continue }
                let side = Double(k) / 9 * 2 - 1, wide = card.width * (0.24 + 0.34 * out(q)), high = wide * 0.62
                let x = card.midX + side * card.width * (0.46 + 0.26 * out(q)), y = card.maxY + tall * (0.01 - 0.07 * noise(9, k, 2) * out(q))
                var puff = context
                puff.opacity = 0.42 * (1 - q)
                puff.fill(Path(ellipseIn: CGRect(x: x - wide / 2, y: y - high / 2, width: wide, height: high)),
                          with: .radialGradient(Gradient(colors: [Color(red: 0.95, green: 0.74, blue: 0.44), Color(red: 0.8, green: 0.52, blue: 0.25).opacity(0)]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: wide / 2))
            }
            for k in 0..<84 {
                let life = 0.55 + 0.4 * noise(7, k, 1), q = (since - 0.28 * noise(7, k, 2)) / life
                guard q > 0, q < 1 else { continue }
                // Two in three from its foot, the rest from its sides.
                let foot = k % 4 != 0, along = noise(7, k, 3), side = noise(7, k, 5) < 0.5 ? -1.0 : 1.0
                let from = foot ? CGPoint(x: card.minX + card.width * along, y: card.maxY) : CGPoint(x: side < 0 ? card.minX : card.maxX, y: card.minY + tall * (0.3 + 0.7 * along))
                let x = from.x + tall * (foot ? (along - 0.5) * 0.35 : side * 0.12) * out(q), y = from.y - tall * 0.05 * sin(.pi * min(1, q * 2)) + tall * 0.42 * q * q, r = tall * (0.003 + 0.009 * pow(noise(7, k, 4), 2))
                let hot = 1 - smooth(q * 1.6)
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color((hot > 0.5 ? pale : tint).opacity(1 - q * q)))
            }

        case .constellation:
            // Stars come out round the card one after another, each joined to the last by a fine line.
            let places: [(Double, Double)] = [(-0.58, -0.30), (-0.20, -0.60), (0.36, -0.56), (0.62, -0.12), (0.56, 0.42), (0.02, 0.60), (-0.55, 0.38)]
            let points = places.map { CGPoint(x: c.x + $0.0 * card.width * 1.12, y: c.y + $0.1 * tall * 0.98) }, fade = 1 - smooth((t - 0.95) / 0.3)
            guard t > 0, fade > 0 else { return }
            var layer = context
            layer.opacity = fade
            for k in points.indices {
                let born = edge + Double(k) * 0.07, p = out((t - born) / 0.18)
                guard p > 0 else { continue }
                if k > 0 {
                    let a = points[k - 1], b = points[k]
                    var line = Path()
                    line.move(to: a); line.addLine(to: CGPoint(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p))
                    layer.stroke(line, with: .color(tint.opacity(0.75)), lineWidth: 1)
                }
                let r = tall * (0.035 + 0.02 * noise(3, k)) * CGFloat(p * (1 + 0.9 * (1 - smooth((t - born) / 0.35))))
                layer.fill(Path(ellipseIn: CGRect(x: points[k].x - r * 1.5, y: points[k].y - r * 1.5, width: r * 3, height: r * 3)),
                           with: .radialGradient(Gradient(colors: [tint.opacity(0.55), tint.opacity(0)]), center: points[k], startRadius: 0, endRadius: r * 1.5))
                glint(points[k], r, 1, pale, in: &layer)
            }

        case .crack:
            // Light out of a crack in the stone that runs behind the card. Drawn behind it.
            let p = out((t - 0.04) / 0.26), left = 1 - smooth((t - 0.6) / 0.55)
            guard p > 0, left > 0 else { return }
            var points: [CGPoint] = []
            for k in 0...14 {
                let u = Double(k) / 14 - 0.5
                points.append(CGPoint(x: c.x + card.width * (u * 1.75 + (noise(5, k) - 0.5) * 0.10), y: c.y - tall * (u * 1.24 + (noise(5, k, 2) - 0.5) * 0.07)))
            }
            let line = Ribbon(points), from = 0.5 - 0.5 * p, to = 0.5 + 0.5 * p
            func half(_ u: Double) -> CGFloat { tall * 0.020 * CGFloat(max(0.02, 1 - abs(u - 0.5) * 2) * left) }
            // Long shafts out of it, to both sides of the break.
            for k in 0..<12 {
                let u = 0.06 + 0.88 * (Double(k) + 0.6 * noise(5, k, 7)) / 12, (at, side) = line.at(u), way: CGFloat = k % 2 == 0 ? 1 : -1, long = tall * (0.42 + 0.4 * noise(5, k, 4)) * CGFloat(p), wide = tall * 0.055
                guard u > from, u < to else { continue }
                let tip = CGPoint(x: at.x + side.dx * way * long, y: at.y + side.dy * way * long)
                var shaft = Path()
                shaft.move(to: CGPoint(x: at.x - side.dy * wide * 0.4, y: at.y + side.dx * wide * 0.4))
                shaft.addLine(to: CGPoint(x: tip.x - side.dy * wide * 1.9, y: tip.y + side.dx * wide * 1.9))
                shaft.addLine(to: CGPoint(x: tip.x + side.dy * wide * 1.9, y: tip.y - side.dx * wide * 1.9))
                shaft.addLine(to: CGPoint(x: at.x + side.dy * wide * 0.4, y: at.y - side.dx * wide * 0.4))
                shaft.closeSubpath()
                context.fill(shaft, with: .linearGradient(Gradient(colors: [tint.opacity(0.6 * left), tint.opacity(0)]), startPoint: at, endPoint: tip))
            }
            context.fill(line.path(from: from, to, scale: 1.9, half: half), with: .color(Color(red: 0.42, green: 0.33, blue: 0.22).opacity(0.9 * left)))
            context.fill(line.path(from: from, to, half: half), with: .color(pale))
        }
    }
}
