import SwiftUI
import UIKit

/// The commander's art cut into leather, or burnt into oak, with no line round it: a deck's box dyed in its colours with brass at its
/// corners, a table's top, the front of a deck's own page. Each is one finished picture, made once at the size it stands, off the main
/// thread. Finished shelf boxes stay on disk, so the cabinet is never plain twice.
enum InnCase {
    enum Kind: String {
        /// `closed` on a shelf, `open` on the counter, `hero` closed and seen up close: its figure stands out from its background.
        /// `table` is a round oak top, `cover` one whole hide.
        case closed, open, hero, table, cover

        /// The picture's height for a width of 1.
        var tall: CGFloat { CGFloat(pixels.1) / CGFloat(pixels.0) }
        /// The plain face in it, as shares.
        fileprivate var front: CGRect {
            switch self {
            case .open: CGRect(x: 0.013, y: 0.455, width: 0.974, height: 0.538)
            case .closed, .hero: CGRect(x: 0.014, y: 0.158, width: 0.97, height: 0.832)
            case .table: CGRect(x: 0.05, y: 0.05, width: 0.9, height: 0.9)
            case .cover: CGRect(x: 0, y: 0, width: 1, height: 1)
            }
        }
        fileprivate var ground: String { switch self { case .open: "inn-case-open"; case .closed, .hero: "inn-case"; case .table: "inn-tabletop"; case .cover: "inn-hide" } }
        fileprivate var metal: String? { switch self { case .open: "inn-case-open-brass"; case .closed, .hero: "inn-case-brass"; default: nil } }
        fileprivate var pixels: (Int, Int) { switch self { case .open: (440, 722); case .closed, .hero: (400, 499); case .table: (420, 420); case .cover: (780, 800) } }
        /// Where the art starts, so a head stands clear of the clasp or of the clock.
        fileprivate var lead: CGFloat { switch self { case .open: 0.03; case .closed, .hero: 0.09; case .table: 0; case .cover: 0.09 } }
        /// The figure cut out by itself, its background quieter.
        fileprivate var figured: Bool { self == .open || self == .hero || self == .cover }
        var close: Bool { self != .closed && self != .table }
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

    /// A finished picture, and the art it was made from: another printing or a picture of your own makes it anew.
    private final class Kept { let image: UIImage, mark: String; init(_ image: UIImage, _ mark: String) { self.image = image; self.mark = mark } }
    private static let cache: NSCache<NSString, Kept> = {
        let cache = NSCache<NSString, Kept>()
        cache.totalCostLimit = 48 << 20
        return cache
    }()

    /// The picture as it was last made. Without a commander, the inn's oak leaf.
    static func kept(_ kind: Kind, colors: [String], art: String?) -> UIImage? { cache.object(forKey: key(kind, Dye.of(colors), art))?.image }

    /// From an earlier day, without waiting for the art.
    static func stored(_ kind: Kind, colors: [String], art: String) async -> UIImage? {
        guard kind == .closed else { return nil }
        return await shelf.read(key(kind, Dye.of(colors), art))
    }

    static func made(_ kind: Kind, colors: [String], art: String?, picture: UIImage?) async -> UIImage? {
        let dye = Dye.of(colors), key = key(kind, dye, art), picture = art == nil ? UIImage(named: "inn-leaf") : picture
        let mark = await maker.mark(picture?.cgImage)
        if let kept = cache.object(forKey: key), kept.mark == mark { return kept.image }
        let cut = if kind.figured, let picture, let art { await HeroFigure.of(picture, name: art) } else { HeroFigure?.none }
        guard !Task.isCancelled else { return nil }
        return await maker.make(kind, dye: dye, art: picture?.cgImage, cut: cut?.figure?.cgImage, focus: cut?.focus ?? 0.5, key: key, mark: mark)
    }

    private static func key(_ kind: Kind, _ dye: Dye, _ art: String?) -> NSString { "\(kind.rawValue)|\(dye.key)|\(art ?? "")" as NSString }
    private static let maker = Maker(), shelf = Shelf()

    /// The shelf boxes on disk, one small picture each, named after the deck's commander and the art it shows.
    private actor Shelf {
        private let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("inn-boxes-2", isDirectory: true)
        private lazy var names: [String: String] = {
            guard let folder else { return [:] }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            return Dictionary(files.compactMap { file in file.split(separator: "-").first.map { (String($0), file) } }, uniquingKeysWith: { $1 })
        }()

        func read(_ key: NSString) -> UIImage? {
            let name = Maker.hash(Array((key as String).utf8))
            guard let file = names[name], let folder, let image = UIImage(contentsOfFile: folder.appendingPathComponent(file).path)?.preparingForDisplay() else { return nil }
            let mark = file.dropFirst(name.count + 1).replacingOccurrences(of: ".heic", with: "")
            cache.setObject(Kept(image, mark), forKey: key, cost: Int(image.size.width * image.size.height * image.scale * image.scale) * 4)
            return image
        }

        func write(_ image: UIImage, key: NSString, mark: String) {
            let name = Maker.hash(Array((key as String).utf8)), old = names[name]
            guard let folder, let data = image.heicData() else { return }
            if let old { try? FileManager.default.removeItem(at: folder.appendingPathComponent(old)) }
            names[name] = "\(name)-\(mark).heic"
            try? data.write(to: folder.appendingPathComponent("\(name)-\(mark).heic"), options: .atomic)
        }
    }

    /// One box at a time, so a fast scroll never fills every core.
    private actor Maker {
        /// The ground's light and outline, its own colours where it isn't dyed, and the parts that keep theirs.
        private struct Hide { let light, shape: [UInt8]; let wood: [UInt8]?; let metal: CGImage? }
        private var hides: [Kind: Hide] = [:]

        static func hash(_ bytes: [UInt8]) -> String { String(bytes.reduce(0xcbf29ce484222325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100000001b3 }, radix: 36) }

        /// A few dots of the art tell one printing from another.
        func mark(_ art: CGImage?) -> String {
            guard let art else { return "none" }
            return Self.hash(Self.pixels(art, 12, 9, in: CGRect(x: 0, y: 0, width: 12, height: 9)).map { $0 >> 3 })
        }

        func make(_ kind: Kind, dye: Dye, art: CGImage?, cut: CGImage?, focus: CGFloat, key: NSString, mark: String) async -> UIImage? {
            if let kept = cache.object(forKey: key), kept.mark == mark { return kept.image }
            guard !Task.isCancelled, let hide = hide(kind), let box = draw(kind, hide, dye, art, cut, focus) else { return nil }
            cache.setObject(Kept(box, mark), forKey: key, cost: kind.pixels.0 * kind.pixels.1 * 4)
            if kind == .closed { await shelf.write(box, key: key, mark: mark) }
            return box
        }

        private func hide(_ kind: Kind) -> Hide? {
            if let kept = hides[kind] { return kept }
            guard let ground = UIImage(named: kind.ground)?.cgImage else { return nil }
            let (width, height) = kind.pixels
            let bytes = Self.pixels(ground, width, height, in: CGRect(x: 0, y: 0, width: width, height: kind == .cover ? width : height), tiles: kind == .cover)
            var light = [UInt8](repeating: 0, count: width * height), shape = light
            for at in 0..<width * height {
                shape[at] = bytes[at * 4 + 3]
                guard shape[at] > 0 else { continue }
                var value = Float(bytes[at * 4]) / Float(shape[at])
                if kind == .cover {
                    // The lantern hangs at the upper right of the hide.
                    let x = Float(at % width) / Float(width), y = Float(at / width) / Float(height)
                    let far = ((x - 0.72) * (x - 0.72) + (y - 0.24) * (y - 0.24) * 0.8).squareRoot()
                    value *= max(0.34, 1.16 - far * 0.95)
                }
                light[at] = UInt8(min(255, max(0, value * 255)))
            }
            let made = Hide(light: light, shape: shape, wood: kind == .table ? bytes : nil, metal: kind.metal.flatMap { UIImage(named: $0)?.cgImage })
            hides[kind] = made
            return made
        }

        private static func pixels(_ image: CGImage, _ width: Int, _ height: Int, in frame: CGRect, tiles: Bool = false) -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            bytes.withUnsafeMutableBytes { buffer in
                guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                context.interpolationQuality = .high
                // The frame counts from the top.
                context.draw(image, in: CGRect(x: frame.minX, y: CGFloat(height) - frame.maxY, width: frame.width, height: frame.height), byTiling: tiles)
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
            let lead = Int(CGFloat(tall) * kind.lead)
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
            let edge = Float(wide) * 0.15, shine: Float = kind.close ? 2.3 : 1.75
            for y in 0..<height {
                for x in 0..<width {
                    let at = y * width + x
                    guard hide.shape[at] > 0 else { continue }
                    let light = Float(hide.light[at]) / 255
                    var color = dye.hide * (0.16 + 1.02 * light)
                    if let wood = hide.wood { color = SIMD3(Float(wood[at * 4]), Float(wood[at * 4 + 1]), Float(wood[at * 4 + 2])) }
                    let u = x - x0, v = y - y0
                    if !tone.isEmpty, u > 1, v > 1, u < wide - 2, v < tall - 2 {
                        // The cut fades out before the edge: no line, no frame.
                        let gap: Float = if kind == .table {
                            Float(wide) / 2 - (pow(Float(u - wide / 2), 2) + pow(Float(v - tall / 2), 2)).squareRoot()
                        } else { Float(min(min(u, wide - u), min(v - lead, tall - v))) }
                        let reach = min(1, max(0, (gap - 4) / edge)), here = v * wide + u
                        var strength = reach * reach * (3 - 2 * reach) * cover[here]
                        // Words stand on the foot of a cover.
                        if kind == .cover { strength *= 1 - 0.75 * min(1, max(0, (Float(v) / Float(tall) - 0.5) / 0.3)) }
                        if strength > 0 {
                            let t = tone[here]
                            // Light falls from the upper left: a slope that rises towards it is lit.
                            let slope = tone[here + wide + 1] + tone[here + 1] - tone[here - wide - 1] - tone[here - 1]
                            let mid = hide.wood == nil ? dye.hide * 0.9 : color * 0.95
                            let deep = hide.wood == nil ? dye.deep : color * 0.16, high = hide.wood == nil ? dye.high : color * 0.55 + SIMD3(150, 104, 52)
                            let mark = t < 0.5 ? deep + (mid - deep) * (t * 2) : mid + (high - mid) * min(1.1, (t - 0.5) * shine)
                            let lit = (hide.wood == nil ? 0.42 + 0.72 * light : 1) * (1 + max(-0.5, min(0.6, slope * 1.5)))
                            color += (mark * lit - color) * strength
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

/// Art cut into a box, a table's top or a hide, as wide as it is told. Until its art has come it shows the inn's oak leaf; a picture of
/// your own or another printing is cut anew as soon as it is chosen.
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
        return InnCase.kept(kind, colors: colors, art: nil) ?? (made?.key == "" ? made?.box : nil)
    }

    var body: some View {
        ZStack {
            if let box { Image(uiImage: box).resizable().interpolation(.high).id(ObjectIdentifier(box)).transition(.opacity) }
        }
        .frame(width: width, height: tall)
        .background(alignment: .bottom) {
            if kind != .table && kind != .cover {
                // It stands on the board, and its shadow falls away from the fire.
                Ellipse().fill(RadialGradient(colors: [.black.opacity(0.9), .black.opacity(0.55), .black.opacity(0)], center: .center, startRadius: 0, endRadius: width * 0.6))
                    .frame(width: width * 1.2, height: width * 1.2).scaleEffect(y: 0.17).offset(x: width * 0.05, y: width * 0.585)
            }
        }
        .background {
            if let commander, let key {
                NativeCardArtworkView(name: commander, variant: kind.close ? .inspection : .board, contentMode: .fill, artOnly: true, art: art, settled: { arrived = $0 }) { _, _ in Color.clear }
                    .frame(width: 1, height: 1).clipped().opacity(0).id(key)
            }
        }
        .task(id: "\(key ?? "")|\(colors)|\(arrived.map { "\(ObjectIdentifier($0))" } ?? "")") {
            if let key, arrived == nil, InnCase.kept(kind, colors: colors, art: key) == nil, let stored = await InnCase.stored(kind, colors: colors, art: key) {
                made = (key, stored)
                return
            }
            if box == nil, let plain = await InnCase.made(kind, colors: colors, art: nil, picture: nil), !Task.isCancelled { made = ("", plain) }
            guard let key, let arrived, let done = await InnCase.made(kind, colors: colors, art: key, picture: arrived), !Task.isCancelled, done !== box else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { made = (key, done) }
        }
        .accessibilityHidden(true)
    }
}
