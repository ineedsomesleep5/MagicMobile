import SwiftUI
import UIKit

/// A deck in this world: a leather box dyed in the deck's colours, brass at its corners, the commander's art cut into the hide of its
/// front with no line round it. Each box is one finished picture, made once at the size it stands, off the main thread.
enum InnCase {
    enum Kind: String {
        /// `closed` on a shelf, `open` on the counter, `hero` closed and seen up close: its figure stands out from its background.
        case closed, open, hero

        /// The painting's box, over 100 points of width.
        var tall: CGFloat { self == .open ? 722.0 / 440 : 499.0 / 400 }
        /// The leather front in it, as shares.
        fileprivate var front: CGRect {
            self == .open ? CGRect(x: 0.013, y: 0.455, width: 0.974, height: 0.538) : CGRect(x: 0.014, y: 0.158, width: 0.97, height: 0.832)
        }
        fileprivate var leather: String { self == .open ? "inn-case-open" : "inn-case" }
        fileprivate var metal: String { leather + "-brass" }
        fileprivate var pixels: (Int, Int) { self == .open ? (440, 722) : (400, 499) }
    }

    /// What the hide was dyed with: its colour, what the cut lines burn down to, and what the raised parts shine up to.
    fileprivate struct Dye: Hashable {
        let hide, deep, high: SIMD3<Float>
        let key: String

        static func of(_ colors: [String]) -> Dye {
            let known = Set(colors.map { $0.uppercased() }).intersection(["W", "U", "B", "R", "G"])
            return switch known.count == 1 ? known.first! : known.isEmpty ? "C" : "M" {
            case "W": Dye(hide: [226, 208, 172], deep: [74, 38, 16], high: [250, 236, 204], key: "W")
            case "U": Dye(hide: [36, 74, 128], deep: [6, 14, 32], high: [206, 214, 214], key: "U")
            case "B": Dye(hide: [52, 47, 50], deep: [7, 5, 7], high: [206, 190, 160], key: "B")
            case "R": Dye(hide: [134, 30, 24], deep: [28, 3, 3], high: [248, 196, 122], key: "R")
            case "G": Dye(hide: [38, 88, 52], deep: [5, 18, 9], high: [222, 214, 150], key: "G")
            case "M": Dye(hide: [146, 82, 40], deep: [34, 13, 4], high: [250, 208, 140], key: "M")
            default: Dye(hide: [128, 122, 114], deep: [28, 25, 22], high: [232, 224, 208], key: "C")
            }
        }
    }

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 48 << 20
        return cache
    }()

    /// A box as it was last made. Without a commander, the plain hide.
    static func kept(_ kind: Kind, colors: [String], art: String?) -> UIImage? { cache.object(forKey: key(kind, Dye.of(colors), art)) }

    static func made(_ kind: Kind, colors: [String], art: String?, picture: UIImage?) async -> UIImage? {
        let dye = Dye.of(colors), key = key(kind, dye, art)
        if let kept = cache.object(forKey: key) { return kept }
        let cut = if kind != .closed, let picture, let art { await HeroFigure.of(picture, name: art) } else { HeroFigure?.none }
        guard !Task.isCancelled else { return nil }
        return await maker.make(kind, dye: dye, art: picture?.cgImage, cut: cut?.figure?.cgImage, focus: cut?.focus ?? 0.5, key: key)
    }

    private static func key(_ kind: Kind, _ dye: Dye, _ art: String?) -> NSString { "\(kind.rawValue)|\(dye.key)|\(art ?? "")" as NSString }
    private static let maker = Maker()

    /// One box at a time, so a fast scroll never fills every core.
    private actor Maker {
        /// The leather's light and outline, and the parts that keep their own colour.
        private struct Hide { let light, shape: [UInt8]; let metal: CGImage? }
        private var hides: [Kind: Hide] = [:]

        func make(_ kind: Kind, dye: Dye, art: CGImage?, cut: CGImage?, focus: CGFloat, key: NSString) -> UIImage? {
            if let kept = cache.object(forKey: key) { return kept }
            guard !Task.isCancelled, let hide = hide(kind), let box = draw(kind, hide, dye, art, cut, focus) else { return nil }
            cache.setObject(box, forKey: key, cost: kind.pixels.0 * kind.pixels.1 * 4)
            return box
        }

        private func hide(_ kind: Kind) -> Hide? {
            if let kept = hides[kind] { return kept }
            guard let leather = UIImage(named: kind.leather)?.cgImage else { return nil }
            let (width, height) = kind.pixels
            let bytes = Self.pixels(leather, width, height, in: CGRect(x: 0, y: 0, width: width, height: height))
            var light = [UInt8](repeating: 0, count: width * height), shape = light
            for at in 0..<width * height {
                shape[at] = bytes[at * 4 + 3]
                light[at] = shape[at] == 0 ? 0 : UInt8(min(255, Int(bytes[at * 4]) * 255 / Int(shape[at])))
            }
            let made = Hide(light: light, shape: shape, metal: UIImage(named: kind.metal)?.cgImage)
            hides[kind] = made
            return made
        }

        private static func pixels(_ image: CGImage, _ width: Int, _ height: Int, in frame: CGRect) -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            bytes.withUnsafeMutableBytes { buffer in
                guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                context.interpolationQuality = .high
                // The frame counts from the top.
                context.draw(image, in: CGRect(x: frame.minX, y: CGFloat(height) - frame.maxY, width: frame.width, height: frame.height))
            }
            return bytes
        }

        /// How light each point of the art is, 0 to 1.
        private static func grey(_ bytes: [UInt8]) -> [Float] {
            (0..<bytes.count / 4).map { (0.3 * Float(bytes[$0 * 4]) + 0.59 * Float(bytes[$0 * 4 + 1]) + 0.11 * Float(bytes[$0 * 4 + 2])) / 255 }
        }

        /// The mean round each point, from two passes of a running sum.
        private static func soft(_ values: [Float], _ width: Int, _ height: Int, _ reach: Int) -> [Float] {
            func pass(_ from: [Float], _ count: Int, _ lines: Int, _ step: Int, _ line: Int) -> [Float] {
                var out = from
                for row in 0..<lines {
                    var sum: Float = 0
                    let start = row * line
                    func at(_ index: Int) -> Float { from[start + min(count - 1, max(0, index)) * step] }
                    for index in -reach...reach { sum += at(index) }
                    for index in 0..<count {
                        out[start + index * step] = sum / Float(reach * 2 + 1)
                        sum += at(index + reach + 1) - at(index - reach)
                    }
                }
                return out
            }
            return pass(pass(values, width, height, 1, width), height, width, width, 1)
        }

        private func draw(_ kind: Kind, _ hide: Hide, _ dye: Dye, _ art: CGImage?, _ cut: CGImage?, _ focus: CGFloat) -> UIImage? {
            let (width, height) = kind.pixels
            let x0 = Int(kind.front.minX * CGFloat(width)), y0 = Int(kind.front.minY * CGFloat(height))
            let wide = Int(kind.front.width * CGFloat(width)), tall = Int(kind.front.height * CGFloat(height))
            // Heads start under the clasp, not behind it.
            let lead = Int(CGFloat(tall) * (kind == .open ? 0.03 : 0.09))
            var tone: [Float] = [], cover: [Float] = []
            if let art, art.width > 0, art.height > 0 {
                let scale = max(CGFloat(wide) / CGFloat(art.width), CGFloat(tall - lead) / CGFloat(art.height))
                let size = CGSize(width: CGFloat(art.width) * scale, height: CGFloat(art.height) * scale)
                let frame = CGRect(x: min(0, max(CGFloat(wide) - size.width, CGFloat(wide) / 2 - size.width * focus)), y: CGFloat(lead), width: size.width, height: size.height)
                let raw = Self.grey(Self.pixels(art, wide, tall, in: frame))
                let near = Self.soft(raw, wide, tall, 2), far = Self.soft(Self.soft(raw, wide, tall, wide / 9), wide, tall, wide / 9)
                // Every art uses the hide's whole range, whatever its own light.
                let sorted = stride(from: lead * wide, to: raw.count, by: 37).map { raw[$0] }.sorted()
                let low = sorted[sorted.count / 20], span = max(0.12, sorted[sorted.count * 19 / 20] - low)
                tone = raw.indices.map { at in
                    let level = (raw[at] * 0.7 + near[at] * 0.3 - low) / span, around = (far[at] - low) / span
                    return min(1, max(0, 0.46 + (level - around) * 0.95 + (around - 0.5) * 0.42))
                }
                cover = [Float](repeating: 1, count: raw.count)
                if let cut {
                    let figure = Self.pixels(cut, wide, tall, in: frame)
                    let alpha = Self.soft((0..<raw.count).map { Float(figure[$0 * 4 + 3]) / 255 }, wide, tall, 2)
                    if alpha.reduce(0, +) > Float(raw.count) * 0.06 { cover = alpha.map { 0.42 + 0.58 * $0 } }
                }
            }
            var out = [UInt8](repeating: 0, count: width * height * 4)
            let edge = Float(wide) * 0.15, shine: Float = kind == .closed ? 1.75 : 2.3
            for y in 0..<height {
                for x in 0..<width {
                    let at = y * width + x
                    guard hide.shape[at] > 0 else { continue }
                    let light = Float(hide.light[at]) / 255
                    var color = dye.hide * (0.16 + 1.02 * light)
                    let u = x - x0, v = y - y0
                    if !tone.isEmpty, u > 1, v > 1, u < wide - 2, v < tall - 2 {
                        // The cut fades out before the edge: no line, no frame.
                        let gap = Float(min(min(u, wide - u), min(v - lead, tall - v))), reach = min(1, max(0, (gap - 4) / edge))
                        let here = v * wide + u, strength = reach * reach * (3 - 2 * reach) * cover[here]
                        if strength > 0 {
                            let t = tone[here]
                            // Light falls from the upper left: a slope that rises towards it is lit.
                            let slope = tone[here + wide + 1] + tone[here + 1] - tone[here - wide - 1] - tone[here - 1]
                            let mid = dye.hide * 0.9
                            let mark = t < 0.5 ? dye.deep + (mid - dye.deep) * (t * 2) : mid + (dye.high - mid) * min(1.1, (t - 0.5) * shine)
                            color += (mark * (0.42 + 0.72 * light) * (1 + max(-0.5, min(0.6, slope * 1.5))) - color) * strength
                        }
                    }
                    let alpha = Float(hide.shape[at]) / 255
                    for channel in 0..<3 { out[at * 4 + channel] = UInt8(min(255, max(0, color[channel])) * alpha) }
                    out[at * 4 + 3] = hide.shape[at]
                }
            }
            return out.withUnsafeMutableBytes { buffer in
                guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
                if let metal = hide.metal { context.draw(metal, in: CGRect(x: 0, y: 0, width: width, height: height)) }
                return context.makeImage().map { UIImage(cgImage: $0, scale: 3, orientation: .up) }
            }
        }
    }
}

/// A deck's box as wide as it is told, standing on whatever is under it.
struct InnCaseView: View {
    let kind: InnCase.Kind
    let commander: String?
    let colors: [String]
    var art: CardArtSelection = .active
    let width: CGFloat
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var made: (key: String, box: UIImage)?

    private var tall: CGFloat { width * kind.tall }
    private var key: String? { commander.map { "\($0)|\(art)" } }
    private var box: UIImage? {
        if let key { if made?.key == key { return made?.box }; if let kept = InnCase.kept(kind, colors: colors, art: key) { return kept } }
        return InnCase.kept(kind, colors: colors, art: nil)
    }

    var body: some View {
        ZStack {
            if let box { Image(uiImage: box).resizable().interpolation(.high).id(ObjectIdentifier(box)).transition(.opacity) }
        }
        .frame(width: width, height: tall)
        .background(alignment: .bottom) {
            // It stands on the board, and its shadow falls away from the fire.
            Ellipse().fill(RadialGradient(colors: [.black.opacity(0.9), .black.opacity(0.55), .black.opacity(0)], center: .center, startRadius: 0, endRadius: width * 0.6))
                .frame(width: width * 1.2, height: width * 1.2).scaleEffect(y: 0.17).offset(x: width * 0.05, y: width * 0.585)
        }
        .background {
            if let commander, let key, InnCase.kept(kind, colors: colors, art: key) == nil {
                NativeCardArtworkView(name: commander, variant: kind == .closed ? .board : .inspection, contentMode: .fill, artOnly: true, art: art, settled: { arrived = $0 }) { _, _ in Color.clear }
                    .frame(width: 1, height: 1).clipped().opacity(0).id(key)
            }
        }
        .task(id: "\(key ?? "")|\(colors)|\(arrived.map { "\(ObjectIdentifier($0))" } ?? "")") {
            if box == nil, let plain = await InnCase.made(kind, colors: colors, art: nil, picture: nil), !Task.isCancelled { made = ("", plain) }
            guard let key, let arrived, let done = await InnCase.made(kind, colors: colors, art: key, picture: arrived), !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { made = (key, done) }
        }
        .accessibilityHidden(true)
    }
}
