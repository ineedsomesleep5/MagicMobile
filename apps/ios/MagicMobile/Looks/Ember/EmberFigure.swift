import Accelerate
import SwiftUI
import UIKit

/// A card's art made ready for its plate: the picture behind the glass and, when the shared check lets it out (`FigureFit`), the figure
/// that stands over the plate's upper edge, with moonlight on one side and firelight on the other. Made once for each picture, on a thread
/// of its own (Vision never runs on Swift's shared ones, see ArtFocus).
struct EmberFigure {
    typealias Window = EmberWindow

    let back: CGImage
    let figure: CGImage?
    /// A figure that steps out is drawn this much larger than the helper fits it, from its highest point down.
    static let closer: CGFloat = 1.12

    private final class Box { let value: EmberFigure; init(_ value: EmberFigure) { self.value = value } }
    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.totalCostLimit = 18 << 20
        return cache
    }()

    private actor Worker {
        private nonisolated let queue = ArtQueue.make("ember")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

        func make(_ art: CGImage, gaze: CGPoint?, window: Window, cut: Bool, fine: Bool, key: NSString) -> EmberFigure? {
            if let kept = cache.object(forKey: key) { return kept.value }
            guard !Task.isCancelled, let made = autoreleasepool(invoking: { EmberFigure.make(art, gaze: gaze, window: window, cut: cut, fine: fine) }) else { return nil }
            cache.setObject(Box(made), forKey: key, cost: made.cost)
            return made
        }
    }
    /// Cutting waits for nobody, and nobody's plain art waits for the cutting.
    private static let cutter = Worker(), framer = Worker()
    private var cost: Int { back.bytesPerRow * back.height + (figure.map { $0.bytesPerRow * $0.height } ?? 0) }

    private static func key(_ picture: String, _ window: Window, _ cut: Bool, _ fine: Bool) -> NSString { "\(picture)|\(window.rawValue)|\(cut)\(fine)" as NSString }
    static func kept(_ picture: String, window: Window, cut: Bool, fine: Bool = false) -> EmberFigure? { cache.object(forKey: key(picture, window, cut, fine))?.value }
    static func of(_ art: UIImage, picture: String, window: Window, cut: Bool, fine: Bool = false) async -> EmberFigure? {
        guard let image = art.cgImage else { return nil }
        if let kept = kept(picture, window: window, cut: cut, fine: fine) { return kept }
        return await (cut ? cutter : framer).make(image, gaze: ArtFocus.head(art), window: window, cut: cut, fine: fine, key: key(picture, window, cut, fine))
    }

    // MARK: Making

    static func make(_ art: CGImage, gaze: CGPoint?, window: Window, cut: Bool, fine: Bool) -> EmberFigure? {
        let whole = CGSize(width: art.width, height: art.height), room = window.rect
        let gaze = gaze ?? (cut ? ArtFocus.gaze(art) : nil)
        var head = gaze, near: CGFloat = 1
        if cut, let lifted = FigureCutout.lift(art, gaze: gaze) {
            let mask = lifted.mask, scale = whole.width / CGFloat(mask.width)
            // The ribbon covers the window's foot, so the frame may be anything from a square to the strip above the ribbon.
            for aspect in [room.width / room.height, 1.6, 1] as [CGFloat] {
                guard let stand = EmberStand.find(mask, face: lifted.face, gaze: gaze, aspect: aspect) else { continue }
                // Units to a point of the art, and where the art's corner lies.
                let half = room.width / 2 / aspect, k = half / (stand.radius * scale) * closer, roof = room.minY - half * EmberStand.over
                let place = CGRect(x: room.midX - stand.center.x * scale * k, y: roof + (room.minY + half - roof) * closer - stand.center.y * scale * k, width: whole.width * k, height: whole.height * k)
                // The art shows darkly behind its own figure.
                // Both are the same art at the same place: one behind the frame, one over it.
                if let back = picture(art, EmberPlacement(art: place), window: window.back, scale: window == .arch ? 2.5 : 1.5, tone: .behind), let figure = lit(lifted.figure, EmberPlacement(art: place), stage: window.stage, shown: stand.shown, wide: mask.width, scale: fine ? 4.4 : 2.9) { return EmberFigure(back: back, figure: figure) }
            }
            let fill = FigureFit.cover(whole.width / whole.height, window: room.size, head: nil).height
            if let face = lifted.face {
                head = CGPoint(x: face.midX / CGFloat(mask.width), y: face.midY / CGFloat(mask.height))
                near = 21 / (face.height / CGFloat(mask.height) * fill)
            } else if let rows = mask.rows {
                near = 82 / (CGFloat(rows.count) / CGFloat(mask.height) * fill)
            }
        }
        // A small figure in a wide view comes nearer, with its head where it was; in an arch it may come nearer still.
        let all = window.back, band: CGFloat = window == .arch ? 0.36 : 0.3, most: CGFloat = window == .arch ? 2 : 1.6
        var place = FigureFit.cover(whole.width / whole.height, window: all.size, head: head, band: band)
        if near > 1 || window == .arch, let head {
            let k = min(most, max(near, window == .arch ? 1.25 : 1)), size = CGSize(width: place.width * k, height: place.height * k)
            place = CGRect(x: min(0, max(all.width - size.width, all.width / 2 - head.x * size.width)), y: min(0, max(all.height - size.height, all.height * (band + 0.12) - head.y * size.height)), width: size.width, height: size.height)
        }
        return picture(art, EmberPlacement(art: place.offsetBy(dx: all.minX, dy: all.minY)), window: all, scale: window == .land ? 5 : window == .arch ? (fine ? 4 : 2.5) : fine ? 4.5 : 3, tone: .whole).map { EmberFigure(back: $0, figure: nil) }
    }

    private enum Tone {
        case whole, behind, front
        /// Exponent, strength and offset for red, green and blue, and how much colour.
        var curve: (power: Float, gain: [Float], lift: Float, color: Float) {
            switch self {
            case .whole: (0.85, [1.2, 1.18, 1.18], 0, 1.25)
            case .behind: (1, [0.62, 0.62, 0.68], 0, 1.25)
            case .front: (0.83, [1.28, 1.26, 1.24], -0.02, 1.36)
            }
        }
    }

    private static func canvas(_ width: Int, _ height: Int) -> CGContext? {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.interpolationQuality = .high
        return context
    }

    private static func picture(_ art: CGImage, _ place: EmberPlacement, window: CGRect, scale: CGFloat, tone: Tone) -> CGImage? {
        let layer = EmberPlacement.Layer(box: window, scale: scale), rect = layer.rect(place)
        guard let cg = canvas(layer.wide, layer.tall) else { return nil }
        if rect.maxY < CGFloat(layer.tall) - 0.5, let top = art.cropping(to: CGRect(x: 0, y: 0, width: art.width, height: 2)) {
            // The art ends below the window's top: its last rows go on upwards.
            cg.draw(top, in: CGRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: CGFloat(layer.tall) - rect.maxY + 2))
        }
        cg.draw(art, in: rect)
        grade(cg, tone)
        return cg.makeImage()
    }

    /// Brighter and richer the way the design's tiles are: the art stands on a dark table.
    private static func grade(_ cg: CGContext, _ tone: Tone) {
        guard let data = cg.data else { return }
        var pixels = vImage_Buffer(data: data, height: vImagePixelCount(cg.height), width: vImagePixelCount(cg.width), rowBytes: cg.bytesPerRow)
        let curve = tone.curve, s = curve.color, one: Float = 256
        func table(_ gain: Float) -> [UInt8] { (0..<256).map { UInt8(max(0, min(255, (pow(Float($0) / 255, curve.power) * gain + curve.lift) * 255))) } }
        let clear = tone == .front
        if clear { vImageUnpremultiplyData_RGBA8888(&pixels, &pixels, vImage_Flags(kvImageNoFlags)) }
        func part(_ weight: Float, own: Bool) -> Int16 { Int16((((1 - s) * weight) + (own ? s : 0)) * one) }
        let r: Float = 0.213, g: Float = 0.715, b: Float = 0.072
        let matrix: [Int16] = [part(r, own: true), part(r, own: false), part(r, own: false), 0, part(g, own: false), part(g, own: true), part(g, own: false), 0,
                               part(b, own: false), part(b, own: false), part(b, own: true), 0, 0, 0, 0, 256]
        vImageMatrixMultiply_ARGB8888(&pixels, &pixels, matrix, 256, nil, nil, vImage_Flags(kvImageNoFlags))
        vImageTableLookUp_ARGB8888(&pixels, &pixels, table(curve.gain[0]), table(curve.gain[1]), table(curve.gain[2]), (0..<256).map { UInt8($0) }, vImage_Flags(kvImageNoFlags))
        if clear { vImagePremultiplyData_RGBA8888(&pixels, &pixels, vImage_Flags(kvImageNoFlags)) }
    }

    /// What may be seen of the figure, two points wider than its shape so its soft edge stays whole.
    private static func veil(_ shown: [Bool], _ columns: Int) -> CGImage? {
        let rows = shown.count / max(columns, 1)
        guard let cg = canvas(columns, rows), let data = cg.data?.bindMemory(to: UInt8.self, capacity: columns * rows * 4) else { return nil }
        for y in 0..<rows { for x in 0..<columns where shown[y * columns + x] {
            for v in max(0, y - 2)...min(rows - 1, y + 2) { for u in max(0, x - 2)...min(columns - 1, x + 2) { data[(v * columns + u) * 4 + 3] = 255 } }
        } }
        return cg.makeImage()
    }

    /// The figure of a plate, free of everything that stays behind its frame.
    private static func lit(_ figure: CGImage, _ place: EmberPlacement, stage: CGRect, shown: [Bool], wide columns: Int, scale: CGFloat) -> CGImage? {
        let layer = EmberPlacement.Layer(box: stage, scale: scale), rect = layer.rect(place)
        guard let plain = canvas(layer.wide, layer.tall) else { return nil }
        plain.draw(figure, in: rect)
        if let veil = veil(shown, columns) { plain.setBlendMode(.destinationIn); plain.draw(veil, in: rect) }
        return lights(plain, scale: scale, .table)
    }

    /// Any cut figure as it stands free on a page: `line` is how many of its points make one of the page's.
    static func lit(_ figure: CGImage, width: Int, line scale: CGFloat) -> CGImage? {
        let tall = max(1, width * figure.height / max(figure.width, 1))
        guard let plain = canvas(width, tall) else { return nil }
        plain.draw(figure, in: CGRect(x: 0, y: 0, width: width, height: tall))
        return lights(plain, scale: scale, .neon)
    }

    /// Moonlight from the upper right and the fire from the lower left on the table; on a page cyan on one edge, magenta on the other.
    private enum Light {
        case table, neon
        var rim: CGFloat { self == .table ? 1.15 : 2.6 }
        var edges: [(color: UInt32, reach: CGSize, strength: CGFloat)] {
            switch self {
            case .table: [(0x9FE4FF, CGSize(width: -1.5, height: -1.3), 0.9), (0xFF9A4A, CGSize(width: 1.3, height: 0.8), 0.8)]
            case .neon: [(0x6FF6FF, CGSize(width: 5, height: -2.5), 0.95), (0xFF5AA6, CGSize(width: -5, height: -1.7), 0.95)]
            }
        }
    }

    /// Its colours, its two lights, a dark line round it and its shadow.
    private static func lights(_ plain: CGContext, scale: CGFloat, _ light: Light) -> CGImage? {
        let wide = plain.width, tall = plain.height, all = CGRect(x: 0, y: 0, width: wide, height: tall)
        grade(plain, .front)
        guard let shape = plain.makeImage(), let out = canvas(wide, tall) else { return nil }

        /// One colour where the figure is, less where it still is when moved: the edge that looks at the light.
        func edge(_ color: UInt32, _ dx: CGFloat, _ dy: CGFloat) -> CGImage? {
            guard let cg = canvas(wide, tall) else { return nil }
            cg.draw(shape, in: all)
            cg.setBlendMode(.sourceIn); cg.setFillColor(EmberStyle.cg(color)); cg.fill(all)
            cg.setBlendMode(.destinationOut)
            // Twice, a little apart, for a soft inner side.
            for reach in [1, 0.55] as [CGFloat] { cg.setAlpha(reach == 1 ? 0.75 : 1); cg.draw(shape, in: all.offsetBy(dx: dx * scale * reach, dy: dy * scale * reach)) }
            return cg.makeImage()
        }
        guard let silhouette = canvas(wide, tall) else { return nil }
        silhouette.draw(shape, in: all)
        silhouette.setBlendMode(.sourceIn); silhouette.setFillColor(EmberStyle.cg(EmberStyle.ink)); silhouette.fill(all)
        guard let dark = silhouette.makeImage() else { return nil }
        if light == .table {
            out.saveGState()
            out.setShadow(offset: CGSize(width: 1 * scale, height: -2.5 * scale), blur: 5 * scale, color: EmberStyle.cg(0x060208, 0.8))
            out.draw(dark, in: all)
            out.restoreGState()
        }
        for step in 0..<12 {
            let angle = CGFloat(step) * .pi / 6
            out.draw(dark, in: all.offsetBy(dx: cos(angle) * light.rim * scale, dy: sin(angle) * light.rim * scale))
        }
        out.draw(shape, in: all)
        out.setBlendMode(.sourceAtop)
        for one in light.edges { if let lit = edge(one.color, one.reach.width, one.reach.height) { out.setAlpha(one.strength); out.draw(lit, in: all) } }
        return out.makeImage()
    }
}

private extension FigureFit.Mask {
    /// The rows the figure stands in.
    var rows: ClosedRange<Int>? {
        let filled = (0..<height).filter { y in (0..<width).contains { self[$0, y] } }
        return filled.first.flatMap { first in filled.last.map { first...$0 } }
    }
}
