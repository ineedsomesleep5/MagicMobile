import Accelerate
import SwiftUI
import UIKit

/// The commander's art cut into leather, or burnt into oak, with no line round it: a deck's box dyed in its colours with brass at its
/// corners, a table's top, the front of a deck's own page. Each is one finished picture, made once at the size it stands, off the main
/// thread. Until it is made the same box stands there in bare leather, dyed on the spot. Finished boxes stay on disk.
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

    /// The box or hide before anything is cut into it, for the first frame: a millisecond's work, so it is made where it is asked for.
    static func bare(_ kind: Kind, colors: [String]) -> UIImage? {
        let dye = Dye.of(colors), key = "bare|\(kind.rawValue)|\(dye.key)" as NSString
        if let kept = cache.object(forKey: key) { return kept.image }
        guard let hide = Hide.of(kind), let image = Press.finish(Press.dyed(hide, dye), hide) else { return nil }
        cache.setObject(Kept(image, ""), forKey: key, cost: hide.width * hide.height * 4)
        return image
    }

    /// From an earlier day, without waiting for the art.
    static func stored(_ kind: Kind, colors: [String], art: String) async -> UIImage? {
        let key = key(kind, Dye.of(colors), art)
        guard kind != .table, let (file, mark) = await shelf.find(key), let image = UIImage(contentsOfFile: file.path)?.preparingForDisplay() else { return nil }
        cache.setObject(Kept(image, mark), forKey: key, cost: Int(image.size.width * image.size.height * image.scale * image.scale) * 4)
        return image
    }

    static func made(_ kind: Kind, colors: [String], art: String?, picture: UIImage?) async -> UIImage? {
        let dye = Dye.of(colors), key = key(kind, dye, art), focus = art == nil ? 0.5 : ArtFocus.head(picture)?.x ?? 0.5
        var picture = (art == nil ? UIImage(named: "inn-leaf") : picture)?.cgImage
        let mark = Press.mark(picture)
        if let kept = cache.object(forKey: key), kept.mark == mark { return kept.image }
        if art != nil, let whole = picture { picture = await cutter.wordless(whole) }
        let cut = if kind.figured, let picture, let art { await cutter.cut(picture, key: "\(art)|\(mark)" as NSString) } else { Cut?.none }
        guard !Task.isCancelled else { return nil }
        return await maker.make(kind, dye: dye, art: picture, cut: cut, focus: focus, key: key, mark: mark)
    }

    private static func key(_ kind: Kind, _ dye: Dye, _ art: String?) -> NSString { "\(kind.rawValue)|\(dye.key)|\(art ?? "")" as NSString }
    private static let maker = Maker(), cutter = Cutter(), shelf = Shelf(), keeper = Keeper()

    /// Finished boxes on disk, one small picture each, named after the deck's commander and the art it shows.
    private actor Shelf {
        private let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("inn-boxes-3", isDirectory: true)
        private lazy var names: [String: String] = {
            guard let folder else { return [:] }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            return Dictionary(files.compactMap { file in file.split(separator: "-").first.map { (String($0), file) } }, uniquingKeysWith: { $1 })
        }()

        func find(_ key: NSString) -> (URL, mark: String)? {
            let name = Press.hash(Array((key as String).utf8))
            guard let file = names[name], let folder else { return nil }
            return (folder.appendingPathComponent(file), file.dropFirst(name.count + 1).replacingOccurrences(of: ".heic", with: ""))
        }

        func write(_ data: Data, key: NSString, mark: String) {
            let name = Press.hash(Array((key as String).utf8)), old = names[name]
            guard let folder else { return }
            if let old { try? FileManager.default.removeItem(at: folder.appendingPathComponent(old)) }
            names[name] = "\(name)-\(mark).heic"
            try? data.write(to: folder.appendingPathComponent("\(name)-\(mark).heic"), options: .atomic)
        }
    }

    /// Packing a box for the disk takes longer than making it: nobody waits for that.
    private actor Keeper {
        func keep(_ image: UIImage, key: NSString, mark: String) async {
            guard let data = image.heicData() else { return }
            await shelf.write(data, key: key, mark: mark)
        }
    }

    /// The commander alone, and where in the art it stands. The open box and the deck's page share one.
    private final class Cut { let figure: CGImage?, focus: CGFloat; init(_ figure: CGImage?, _ focus: CGFloat) { self.figure = figure; self.focus = focus } }
    private actor Cutter {
        private nonisolated let queue = ArtQueue.make("box")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

        private let cuts: NSCache<NSString, Cut> = { let cuts = NSCache<NSString, Cut>(); cuts.countLimit = 6; return cuts }()

        /// A player's own art may carry a title: pressed into leather it is cut off at both sides, so the picture beside it is taken alone.
        func wordless(_ art: CGImage) -> CGImage {
            FigureFit.band(beside: ArtFocus.lettering(art)).flatMap { art.cropping(to: CGRect(x: 0, y: $0.lowerBound * CGFloat(art.height), width: CGFloat(art.width), height: ($0.upperBound - $0.lowerBound) * CGFloat(art.height)).integral) } ?? art
        }

        func cut(_ art: CGImage, key: NSString) -> Cut {
            if let kept = cuts.object(forKey: key) { return kept }
            let gaze = ArtFocus.gaze(art), lifted = autoreleasepool { FigureCutout.lift(art, gaze: gaze) }
            let face = lifted?.face.flatMap { face in lifted.map { face.midX / CGFloat($0.mask.width) } }
            let cut = Cut(lifted?.figure, face ?? gaze?.x ?? 0.5)
            cuts.setObject(cut, forKey: key)
            return cut
        }
    }

    /// One box at a time, so a fast scroll never fills every core.
    private actor Maker {
        func make(_ kind: Kind, dye: Dye, art: CGImage?, cut: Cut?, focus: CGFloat, key: NSString, mark: String) -> UIImage? {
            if let kept = cache.object(forKey: key), kept.mark == mark { return kept.image }
            guard !Task.isCancelled, let hide = Hide.of(kind), let box = autoreleasepool(invoking: { Press.draw(kind, hide, dye, art, cut?.figure, cut?.focus ?? focus) }) else { return nil }
            cache.setObject(Kept(box, mark), forKey: key, cost: hide.width * hide.height * 4)
            if kind != .table, art != nil, !key.hasSuffix("|") { Task.detached(priority: .background) { await keeper.keep(box, key: key, mark: mark) } }
            return box
        }
    }

    /// The ground's light and outline, its own colours where it isn't dyed, and the parts that keep theirs.
    private final class Hide {
        let width: Int, height: Int, light: [UInt8], shape: [UInt8], wood: [UInt8]?, metal: CGImage?

        private static let known = NSCache<NSString, Hide>()
        static func of(_ kind: Kind) -> Hide? {
            if let hide = known.object(forKey: kind.ground as NSString) { return hide }
            guard let hide = Hide(kind) else { return nil }
            known.setObject(hide, forKey: kind.ground as NSString)
            return hide
        }

        private init?(_ kind: Kind) {
            guard let ground = UIImage(named: kind.ground)?.cgImage else { return nil }
            let (width, height) = kind.pixels
            let count = width * height, whole = kind == .cover
            var bytes = Press.pixels(ground, width, height, in: CGRect(x: 0, y: 0, width: width, height: whole ? width : height), tiles: whole)
            wood = kind == .table ? bytes : nil
            metal = kind.metal.flatMap { UIImage(named: $0)?.cgImage }
            var light = [UInt8](repeating: 0, count: count), shape = light
            Press.image(&bytes, width, height, 4) { all in
                Press.image(&shape, width, height, 1) { _ = vImageExtractChannel_ARGB8888(&all, &$0, 3, 0) }
                _ = vImageUnpremultiplyData_RGBA8888(&all, &all, 0)
                Press.image(&light, width, height, 1) { _ = vImageExtractChannel_ARGB8888(&all, &$0, 0, 0) }
            }
            if whole {
                // The lantern hangs at the upper right of the hide.
                let length = vDSP_Length(width)
                var across = [Float](repeating: 0, count: width), far = across, value = across
                var start: Float = -0.72, step = 1 / Float(width)
                vDSP_vramp(&start, &step, &across, 1, length)
                vDSP_vsq(across, 1, &across, 1, length)
                light.withUnsafeMutableBufferPointer { light in
                    for y in 0..<height {
                        let row = light.baseAddress! + y * width, down = Float(y) / Float(height) - 0.24
                        var add = down * down * 0.8, fall: Float = -0.95, most: Float = 1.16, least: Float = 0.34, top: Float = 2, low: Float = 0, high: Float = 255, count = Int32(width)
                        vDSP_vsadd(across, 1, &add, &far, 1, length)
                        vvsqrtf(&value, far, &count)
                        vDSP_vsmsa(value, 1, &fall, &most, &far, 1, length)
                        vDSP_vclip(far, 1, &least, &top, &far, 1, length)
                        vDSP_vfltu8(row, 1, &value, 1, length)
                        vDSP_vmul(value, 1, far, 1, &value, 1, length)
                        vDSP_vclip(value, 1, &low, &high, &value, 1, length)
                        vDSP_vfixu8(value, 1, row, 1, length)
                    }
                }
            }
            (self.width, self.height, self.light, self.shape) = (width, height, light, shape)
        }
    }

    /// The work itself, a row at a time through Accelerate: as fast in a debug build as in the shop's.
    private enum Press {
        static func hash(_ bytes: [UInt8]) -> String { String(bytes.reduce(0xcbf29ce484222325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100000001b3 }, radix: 36) }

        /// A few dots of the art tell one printing from another.
        static func mark(_ art: CGImage?) -> String {
            guard let art else { return "none" }
            return hash(pixels(art, 12, 9, in: CGRect(x: 0, y: 0, width: 12, height: 9)).map { $0 >> 3 })
        }

        static func image(_ bytes: inout [UInt8], _ width: Int, _ height: Int, _ channels: Int, _ work: (inout vImage_Buffer) -> Void) {
            bytes.withUnsafeMutableBytes {
                var buffer = vImage_Buffer(data: $0.baseAddress, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width * channels)
                work(&buffer)
            }
        }

        static func pixels(_ image: CGImage, _ width: Int, _ height: Int, in frame: CGRect, tiles: Bool = false) -> [UInt8] {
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

        /// The ground in its dye, nothing cut into it and no brass yet.
        static func dyed(_ hide: Hide, _ dye: Dye) -> [UInt8] {
            let width = hide.width, height = hide.height
            var out = hide.wood ?? [UInt8](repeating: 0, count: width * height * 4)
            if hide.wood == nil {
                let count = width * height
                var light = hide.light, shape = hide.shape, planes = [UInt8](repeating: 0, count: 3 * count)
                planes.withUnsafeMutableBytes { planes in
                    var three = (0..<3).map {
                        vImage_Buffer(data: planes.baseAddress! + $0 * count, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width)
                    }
                    image(&light, width, height, 1) { light in
                        for channel in 0..<3 {
                            let table = (0..<256).map { UInt8(min(255, dye.hide[channel] * (0.16 + 1.02 * Float($0) / 255))) }
                            _ = vImageTableLookUp_Planar8(&light, &three[channel], table, 0)
                        }
                    }
                    var (red, green, blue) = (three[0], three[1], three[2])
                    image(&shape, width, height, 1) { alpha in
                        // Its first place is named for alpha; what goes in first comes out first.
                        image(&out, width, height, 4) { _ = vImageConvert_Planar8toARGB8888(&red, &green, &blue, &alpha, &$0, 0) }
                    }
                }
            }
            image(&out, width, height, 4) { _ = vImagePremultiplyData_RGBA8888(&$0, &$0, 0) }
            return out
        }

        /// With its brass on, as a picture.
        static func finish(_ bytes: [UInt8], _ hide: Hide) -> UIImage? {
            var bytes = bytes
            return bytes.withUnsafeMutableBytes { buffer in
                guard let context = CGContext(data: buffer.baseAddress, width: hide.width, height: hide.height, bitsPerComponent: 8, bytesPerRow: hide.width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
                if let metal = hide.metal { context.draw(metal, in: CGRect(x: 0, y: 0, width: hide.width, height: hide.height)) }
                return context.makeImage().map { UIImage(cgImage: $0, scale: 3, orientation: .up) }
            }
        }

        /// One channel of four, 0 to `scale` x 255.
        private static func plane(_ bytes: [UInt8], _ channel: Int, _ scale: Float) -> [Float] {
            let count = vDSP_Length(bytes.count / 4)
            var out = [Float](repeating: 0, count: bytes.count / 4), scale = scale
            bytes.withUnsafeBufferPointer { vDSP_vfltu8($0.baseAddress! + channel, 4, &out, 1, count) }
            vDSP_vsmul(out, 1, &scale, &out, 1, count)
            return out
        }

        /// The mean round each point, from two passes of a running sum. Past an edge its last point goes on.
        private static func soft(_ values: [Float], _ width: Int, _ height: Int, _ reach: Int) -> [Float] {
            let length = vDSP_Length(width), window = reach * 2 + 1
            var share = 1 / Float(window), across = values, out = values
            var line = [Float](repeating: 0, count: width + window)
            let sum = UnsafeMutablePointer<Float>.allocate(capacity: width)
            sum.initialize(repeating: 0, count: width)
            defer { sum.deallocate() }
            values.withUnsafeBufferPointer { from in
                across.withUnsafeMutableBufferPointer { across in
                    for y in 0..<height {
                        let row = from.baseAddress! + y * width
                        var first = row[0], last = row[width - 1]
                        line.withUnsafeMutableBufferPointer { line in
                            let start = line.baseAddress!
                            vDSP_vfill(&first, start, 1, vDSP_Length(reach))
                            (start + reach).update(from: row, count: width)
                            vDSP_vfill(&last, start + reach + width, 1, vDSP_Length(reach))
                            vDSP_vswsum(start, 1, across.baseAddress! + y * width, 1, length, vDSP_Length(window))
                        }
                    }
                }
            }
            across.withUnsafeBufferPointer { from in
                out.withUnsafeMutableBufferPointer { out in
                    func row(_ y: Int) -> UnsafePointer<Float> { from.baseAddress! + min(height - 1, max(0, y)) * width }
                    share *= share
                    for y in -reach...reach { vDSP_vadd(sum, 1, row(y), 1, sum, 1, length) }
                    for y in 0..<height {
                        vDSP_vsmul(sum, 1, &share, out.baseAddress! + y * width, 1, length)
                        vDSP_vadd(sum, 1, row(y + reach + 1), 1, sum, 1, length)
                        vDSP_vsub(row(y - reach), 1, sum, 1, sum, 1, length)
                    }
                }
            }
            return out
        }

        /// The art as depth, 0 deep to 1 high: every art uses the hide's whole range, whatever its own light.
        private static func depth(_ art: CGImage, _ wide: Int, _ tall: Int, _ lead: Int, in frame: CGRect) -> [Float] {
            let bytes = pixels(art, wide, tall, in: frame), count = vDSP_Length(wide * tall)
            var raw = plane(bytes, 0, 0.3 / 255)
            vDSP_vadd(raw, 1, plane(bytes, 1, 0.59 / 255), 1, &raw, 1, count)
            vDSP_vadd(raw, 1, plane(bytes, 2, 0.11 / 255), 1, &raw, 1, count)
            let near = soft(raw, wide, tall, 2), far = soft(soft(raw, wide, tall, wide / 9), wide, tall, wide / 9)
            var some = [Float](repeating: 0, count: (raw.count - lead * wide + 36) / 37), zero: Float = 0, one: Float = 1
            raw.withUnsafeBufferPointer { vDSP_vsadd($0.baseAddress! + lead * wide, 37, &zero, &some, 1, vDSP_Length(some.count)) }
            vDSP_vsort(&some, vDSP_Length(some.count), 1)
            let low = some[some.count / 20], span = max(0.12, some[some.count * 19 / 20] - low)
            // 0.46 + (level - around) * 0.95 + (around - 0.5) * 0.42, level being raw * 0.7 + near * 0.3.
            var own = 0.665 / span, close = 0.285 / span, wider = -0.53 / span, base = 0.25 - 0.42 * low / span
            vDSP_vsmsma(raw, 1, &own, near, 1, &close, &raw, 1, count)
            vDSP_vsma(far, 1, &wider, raw, 1, &raw, 1, count)
            vDSP_vsadd(raw, 1, &base, &raw, 1, count)
            vDSP_vclip(raw, 1, &zero, &one, &raw, 1, count)
            return raw
        }

        /// How much of the cut shows: the figure whole, its background quieter. Nil when there is no figure to speak of.
        private static func standing(_ figure: CGImage, _ wide: Int, _ tall: Int, in frame: CGRect) -> [Float]? {
            var alpha = soft(plane(pixels(figure, wide, tall, in: frame), 3, 1 / 255), wide, tall, 2), mean: Float = 0, more: Float = 0.58, least: Float = 0.42
            vDSP_meanv(alpha, 1, &mean, vDSP_Length(alpha.count))
            guard mean > 0.06 else { return nil }
            vDSP_vsmsa(alpha, 1, &more, &least, &alpha, 1, vDSP_Length(alpha.count))
            return alpha
        }

        static func draw(_ kind: Kind, _ hide: Hide, _ dye: Dye, _ art: CGImage?, _ cut: CGImage?, _ focus: CGFloat) -> UIImage? {
            var out = dyed(hide, dye)
            guard let art, art.width > 0, art.height > 0 else { return finish(out, hide) }
            let (width, height) = (hide.width, hide.height)
            let x0 = Int(kind.front.minX * CGFloat(width)), y0 = Int(kind.front.minY * CGFloat(height))
            let wide = Int(kind.front.width * CGFloat(width)), tall = Int(kind.front.height * CGFloat(height))
            let lead = Int(CGFloat(tall) * kind.lead)
            let scale = max(CGFloat(wide) / CGFloat(art.width), CGFloat(tall - lead) / CGFloat(art.height))
            let size = CGSize(width: CGFloat(art.width) * scale, height: CGFloat(art.height) * scale)
            let frame = CGRect(x: min(0, max(CGFloat(wide) - size.width, CGFloat(wide) / 2 - size.width * focus)), y: CGFloat(lead), width: size.width, height: size.height)
            let tone = depth(art, wide, tall, lead, in: frame), cover = cut.flatMap { standing($0, wide, tall, in: frame) }

            let length = vDSP_Length(wide), shine: Float = kind.close ? 2.3 : 1.75, round = kind == .table, wood = hide.wood != nil
            var zero: Float = 0, one: Float = 1, two: Float = 2, most: Float = 255, over: Float = 1.1
            // For each point of a row: its distance from the sides (or from the middle, squared), its light, slope, and four shares:
            // what stays of the ground, what is cut, how far the cut rises to the hide's own colour and how far beyond it.
            let rows = UnsafeMutablePointer<Float>.allocate(capacity: 10 * wide)
            rows.initialize(repeating: 0, count: 10 * wide)
            defer { rows.deallocate() }
            let side = rows, part = rows + wide, light = part + wide, slope = light + wide, stays = slope + wide, cutIn = stays + wide, rise = cutIn + wide
            let shines = rise + wide, value = shines + wide, alpha = value + wide
            vDSP_vramp(&zero, &one, side, 1, length)
            if round {
                var middle = -Float(wide / 2)
                vDSP_vsadd(side, 1, &middle, side, 1, length)
                vDSP_vsq(side, 1, side, 1, length)
            } else {
                var back: Float = -1, whole = Float(wide)
                vDSP_vsmsa(side, 1, &back, &whole, part, 1, length)
                vDSP_vmin(side, 1, part, 1, side, 1, length)
            }
            tone.withUnsafeBufferPointer { tone in out.withUnsafeMutableBufferPointer { out in hide.light.withUnsafeBufferPointer { lights in hide.shape.withUnsafeBufferPointer { shapes in
                for v in 2..<tall - 2 {
                    let at = (y0 + v) * width + x0, here = tone.baseAddress! + v * wide
                    // The cut fades out before the edge: no line, no frame.
                    var per = 1 / (Float(wide) * 0.15), start = -4 * per
                    if round {
                        var down = Float(v - tall / 2), count = Int32(wide), back = -per
                        down *= down
                        start += Float(wide) / 2 * per
                        vDSP_vsadd(side, 1, &down, value, 1, length)
                        vvsqrtf(part, value, &count)
                        vDSP_vsmsa(part, 1, &back, &start, part, 1, length)
                    } else {
                        var gap = Float(min(v - lead, tall - v)), none = -Float(wide)
                        guard gap > 4 else { continue }
                        vDSP_vclip(side, 1, &none, &gap, part, 1, length)
                        vDSP_vsmsa(part, 1, &per, &start, part, 1, length)
                    }
                    vDSP_vclip(part, 1, &zero, &one, part, 1, length)
                    var bend: Float = -2, three: Float = 3
                    vDSP_vsmsa(part, 1, &bend, &three, value, 1, length)
                    vDSP_vmul(part, 1, value, 1, value, 1, length)
                    vDSP_vmul(part, 1, value, 1, part, 1, length)
                    if let cover { cover.withUnsafeBufferPointer { vDSP_vmul(part, 1, $0.baseAddress! + v * wide, 1, part, 1, length) } }
                    // Words stand on the foot of a cover.
                    if kind == .cover { var words = 1 - 0.75 * min(1, max(0, (Float(v) / Float(tall) - 0.5) / 0.3)); vDSP_vsmul(part, 1, &words, part, 1, length) }

                    // Light falls from the upper left: a slope that rises towards it is lit. The row's ends are never cut.
                    let inner = vDSP_Length(wide - 2)
                    vDSP_vadd(here + wide + 2, 1, here + 2, 1, slope + 1, 1, inner)
                    vDSP_vadd(here - wide, 1, here, 1, value + 1, 1, inner)
                    vDSP_vsub(value, 1, slope, 1, slope, 1, length)
                    var steep: Float = 1.5, shade: Float = -0.5, glow: Float = 0.6
                    vDSP_vsmul(slope, 1, &steep, slope, 1, length)
                    vDSP_vclip(slope, 1, &shade, &glow, slope, 1, length)
                    vDSP_vsadd(slope, 1, &one, slope, 1, length)
                    vDSP_vfltu8(lights.baseAddress! + at, 1, light, 1, length)
                    vDSP_vmul(part, 1, slope, 1, cutIn, 1, length)
                    if !wood {
                        var gain: Float = 0.72 / 255, floor: Float = 0.42
                        vDSP_vsmsa(light, 1, &gain, &floor, value, 1, length)
                        vDSP_vmul(cutIn, 1, value, 1, cutIn, 1, length)
                    }
                    vDSP_vsmul(here, 1, &two, rise, 1, length)
                    vDSP_vclip(rise, 1, &zero, &one, rise, 1, length)
                    vDSP_vmul(rise, 1, cutIn, 1, rise, 1, length)
                    var beyond = shine, half = -0.5 * shine
                    vDSP_vsmsa(here, 1, &beyond, &half, shines, 1, length)
                    vDSP_vclip(shines, 1, &zero, &over, shines, 1, length)
                    vDSP_vmul(shines, 1, cutIn, 1, shines, 1, length)
                    var minus: Float = -1
                    vDSP_vsmsa(part, 1, &minus, &one, stays, 1, length)
                    if !wood {
                        var gain: Float = 1.02 / 255, floor: Float = 0.16
                        vDSP_vsmsa(light, 1, &gain, &floor, value, 1, length)
                        vDSP_vmul(stays, 1, value, 1, stays, 1, length)
                    } else {
                        // Burnt wood is a darker or a lighter shade of itself.
                        var deep: Float = 0.16, mid: Float = 0.79, high: Float = -0.4
                        vDSP_vsma(cutIn, 1, &deep, stays, 1, stays, 1, length)
                        vDSP_vsma(rise, 1, &mid, stays, 1, stays, 1, length)
                        vDSP_vsma(shines, 1, &high, stays, 1, stays, 1, length)
                    }
                    vDSP_vfltu8(shapes.baseAddress! + at, 1, alpha, 1, length)
                    var unit: Float = 1 / 255
                    vDSP_vsmul(alpha, 1, &unit, alpha, 1, length)
                    for channel in 0..<3 {
                        if wood {
                            var high: Float = [150, 104, 52][channel]
                            hide.wood!.withUnsafeBufferPointer { vDSP_vfltu8($0.baseAddress! + at * 4 + channel, 4, value, 1, length) }
                            vDSP_vmul(value, 1, stays, 1, value, 1, length)
                            vDSP_vsma(shines, 1, &high, value, 1, value, 1, length)
                        } else {
                            var ground = dye.hide[channel], deep = dye.deep[channel], mid = ground * 0.9 - deep, high = dye.high[channel] - ground * 0.9
                            vDSP_vsmsma(stays, 1, &ground, cutIn, 1, &deep, value, 1, length)
                            vDSP_vsma(rise, 1, &mid, value, 1, value, 1, length)
                            vDSP_vsma(shines, 1, &high, value, 1, value, 1, length)
                        }
                        vDSP_vclip(value, 1, &zero, &most, value, 1, length)
                        vDSP_vmul(value, 1, alpha, 1, value, 1, length)
                        vDSP_vfixu8(value, 1, out.baseAddress! + at * 4 + channel, 4, length)
                    }
                }
            } } } }
            return finish(out, hide)
        }
    }
}

/// Art cut into a box, a table's top or a hide, as wide as it is told. From the first frame it stands there in bare leather, and the finished
/// one fades in over it; the inn's oak leaf stands for no commander, or for art that doesn't come. A picture of your own or another
/// printing is cut anew as soon as it is chosen.
struct InnCaseView: View {
    let kind: InnCase.Kind
    let commander: String?
    let colors: [String]
    var art: CardArtSelection = .active
    let width: CGFloat
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var made: (key: String, box: UIImage)?
    /// The finished box is still fading in over the bare one.
    @State private var settling = false

    private var tall: CGFloat { width * kind.tall }
    private var leaf: String { "leaf|\(commander ?? "")|\(colors)" }
    private var key: String? { commander.map { "\($0)|\(art)" } }
    private var box: UIImage? {
        if let key, made?.key != key, let kept = InnCase.kept(kind, colors: colors, art: key) { return kept }
        if key == nil, let kept = InnCase.kept(kind, colors: colors, art: nil) { return kept }
        return made?.key == key ?? leaf || made?.key == leaf ? made?.box : nil
    }

    var body: some View {
        ZStack {
            if box == nil || settling, let bare = InnCase.bare(kind, colors: colors) { Image(uiImage: bare).resizable().interpolation(.high) }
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
            guard let key else { return show(leaf, await InnCase.made(kind, colors: colors, art: nil, picture: nil)) }
            if let arrived { return show(key, await InnCase.made(kind, colors: colors, art: key, picture: arrived)) }
            guard InnCase.kept(kind, colors: colors, art: key) == nil else { return }
            if let stored = await InnCase.stored(kind, colors: colors, art: key) { return show(key, stored) }
            // Most art is here in a moment: bare leather until then, no leaf that comes and goes.
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { show(leaf, await InnCase.made(kind, colors: colors, art: nil, picture: nil)) }
        }
        .accessibilityHidden(true)
    }

    private func show(_ key: String, _ done: UIImage?) {
        // Not `box`: that finds a new picture as soon as it is kept, before this view has drawn it.
        guard let done, !Task.isCancelled, done !== made?.box else { return }
        guard !reduceMotion else { made = (key, done); return }
        settling = true
        withAnimation(.easeOut(duration: 0.25)) { made = (key, done) } completion: { settling = false }
    }
}
