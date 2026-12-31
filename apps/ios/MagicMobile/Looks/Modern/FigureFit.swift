import CoreGraphics

/// Where a round portrait stands on a card's art, and whether the figure may step out of its ring: above the ring's middle it is
/// free, below it stays inside. Numbers only, so it can be tested without a picture.
struct FigureFit: Equatable {
    var center: CGPoint
    var radius: CGFloat
    /// Above this height the figure may leave the ring.
    var line: CGFloat
    var steps: Bool

    /// How far the figure may reach past the ring, in radii: beside it stand the hand, the mana and the chat.
    static let side: CGFloat = 0.62, top: CGFloat = 0.45

    /// The figure's shape, row by row from the top; true where it stands.
    struct Mask {
        let width: Int, height: Int
        let filled: [Bool]
        subscript(x: Int, y: Int) -> Bool { x >= 0 && y >= 0 && x < width && y < height && filled[y * width + x] }
    }

    /// `face` in the mask's points, from the top. Nil when there is no figure to speak of.
    static func place(_ mask: Mask, face: CGRect?) -> FigureFit? {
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

        for factor in [1, 1.15, 1.35, 1.6, 1.9] as [CGFloat] {
            let radius = min(size * factor, h / 2, w / 2)
            let center = CGPoint(x: min(max(middle, radius), w - radius), y: min(max(headTop + radius * 1.3, radius), h - radius))
            // The whole head shows, and most of it inside the art.
            guard center.y - radius * (1 + top) <= headTop else { continue }
            if let line = freeLine(mask, center: center, radius: radius) {
                return FigureFit(center: center, radius: radius, line: line, steps: true)
            }
            if radius >= min(h, w) / 2 { break }
        }
        // It would be cut: the plain round art, with the whole head inside the ring.
        // Without a face to go by, the whole height of the art: a guess would show a wing or a cloak.
        let radius = min(face == nil ? h / 2 : size * 1.1, h / 2, w / 2)
        return FigureFit(center: CGPoint(x: min(max(middle, radius), w - radius), y: min(max(headTop + radius * 0.94, radius), h - radius)),
                         radius: radius, line: 0, steps: false)
    }

    /// The lowest height at which the figure can be let out of the ring without any straight cut, nil when there is none or when
    /// nothing would stand outside.
    private static func freeLine(_ mask: Mask, center: CGPoint, radius: CGFloat) -> CGFloat? {
        let left = Int((center.x - radius * (1 + side)).rounded()), right = Int((center.x + radius * (1 + side)).rounded())
        let roof = Int((center.y - radius * (1 + top)).rounded())
        func outside(_ y: Int) -> Int {
            let dy = CGFloat(y) - center.y, half = abs(dy) < radius ? (radius * radius - dy * dy).squareRoot() : 0
            return (max(0, left)...min(mask.width - 1, right)).reduce(0) { $0 + (mask[$1, y] && abs(CGFloat($1) - center.x) > half + 1 ? 1 : 0) }
        }
        let start = Int(center.y), end = Int(center.y - radius * 0.6)
        guard let line = stride(from: start, through: end, by: -1).first(where: { outside($0) <= 1 }) else { return nil }
        // Cut by the room above or beside it, or by the picture's own edge.
        let columns = max(0, left)...min(mask.width - 1, right)
        guard !columns.contains(where: { mask[$0, max(roof, 1)] }) else { return nil }
        let rows = max(roof, 0)...max(line, 0)
        guard !rows.contains(where: { mask[max(left, 1), $0] || mask[min(right, mask.width - 2), $0] }) else { return nil }
        let free = rows.reduce(0) { $0 + outside($1) }
        return CGFloat(free) > radius * radius * 0.04 ? CGFloat(line) : nil
    }
}
