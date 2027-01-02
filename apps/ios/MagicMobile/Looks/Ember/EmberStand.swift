import CoreGraphics

/// Where a figure stands in a plate. The shared check (`FigureFit`) keeps a whole figure inside when a wing, a staff or a cloak would be
/// cut over the frame. A plate has an edge those can go behind, so here the head alone steps in front of it and everything else beyond the
/// window's upper edge stays behind. The head itself must pass the shared measure: whole, in one piece, with a clear edge.
struct EmberStand {
    var center: CGPoint
    /// Half the window's height, in the mask's points.
    var radius: CGFloat
    /// What may be seen: all below the window's upper edge, the head's piece above it.
    var shown: [Bool]

    static let over = FigureFit.Shape.panel(aspect: 1).top

    static func find(_ mask: FigureFit.Mask, face: CGRect?, gaze: CGPoint?, aspect: CGFloat) -> EmberStand? {
        let w = CGFloat(mask.width), h = CGFloat(mask.height), shape = FigureFit.Shape.panel(aspect: aspect), body = mask.body()
        guard mask.filled.count == mask.width * mask.height, let first = body.firstIndex(of: true).map({ $0 / mask.width }), let last = body.lastIndex(of: true).map({ $0 / mask.width }) else { return nil }
        let share = CGFloat(body.reduce(0) { $0 + ($1 ? 1 : 0) }) / (w * h)
        guard share > 0.03, share < 0.8 else { return nil }

        let middle: CGFloat, top: CGFloat, size: CGFloat
        if let face {
            middle = face.midX
            size = max(face.height * 1.45, h * 0.24)
            top = CGFloat((max(0, Int(face.minY - face.height * 1.2))...max(0, Int(face.midY))).first { mask[Int(middle), $0] } ?? Int(face.minY))
        } else if let gaze {
            // A beast: the head is where the eye goes, and nothing of it may stand higher beside that point than a head is tall.
            let x = Int(gaze.x * w), y = Int(gaze.y * h)
            guard mask[x, y] else { return nil }
            var row = y
            while row > first, mask[x, row - 1] { row -= 1 }
            middle = gaze.x * w; top = CGFloat(row)
            size = max(CGFloat(last - first) * 0.3, CGFloat(y - row) * 1.6, h * 0.24)
        } else { return nil }

        let most = min(h / 2, w / 2 / aspect)
        for factor in [1, 1.15, 1.35, 1.6, 1.9] as [CGFloat] {
            let radius = min(size * factor, most)
            let center = CGPoint(x: min(max(middle, radius * aspect), w - radius * aspect), y: min(max(top + radius * shape.drop, radius), h - radius))
            let line = Int((center.y - radius).rounded()), roof = Int((center.y - radius * (1 + over)).rounded())
            if CGFloat(roof) <= top, line > max(roof, 0), let shown = piece(mask, at: Int(middle), line: line, roof: roof, left: Int(center.x - radius * aspect), right: Int(center.x + radius * aspect)) {
                let alone = FigureFit.Mask(width: mask.width, height: mask.height, filled: shown, colors: mask.colors)
                if FigureFit.step(alone, body: body, center: center, radius: radius, line: CGFloat(line), middle: middle, shape: shape).good {
                    return EmberStand(center: center, radius: radius, shown: shown)
                }
            }
            if radius >= most { break }
        }
        return nil
    }

    /// The mask with only the head's piece above the line, nil when that piece itself would be cut.
    private static func piece(_ mask: FigureFit.Mask, at middle: Int, line: Int, roof: Int, left: Int, right: Int) -> [Bool]? {
        let w = mask.width
        var shown = mask.filled, stack: [Int] = []
        for at in 0..<line * w { shown[at] = false }
        // The head's column first, then the nearest beside it.
        guard let start = [0, -2, 2, -4, 4].map({ middle + $0 }).first(where: { mask[$0, line - 1] }) else { return nil }
        stack.append((line - 1) * w + start); shown[(line - 1) * w + start] = true
        while let at = stack.popLast() {
            let x = at % w, y = at / w
            guard y > max(roof, 1), x > max(left, 1), x < min(right, w - 2) else { return nil }
            for next in [at - 1, at + 1, at - w, at + w] where next < line * w && mask.filled[next] && !shown[next] { shown[next] = true; stack.append(next) }
        }
        return shown
    }
}
