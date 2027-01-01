import SwiftUI
import UIKit

/// A commander standing free on a page, out of every frame: its figure alone in the light of the fire. Only where the art gives a whole
/// one: what the art's own edge cuts must lie off the screen or behind the ribbon under it, or the page shows a plate instead.
struct EmberStanding {
    /// Cropped to the figure.
    let image: UIImage
    /// Where its head and its weight are, across the picture.
    let stance: CGFloat
    /// The art's edge cuts it here.
    let left: Bool, right: Bool, top: Bool

    /// Where it stands with its feet at `foot`, as high as `high`: nil when a cut would show. `room` is the screen's width.
    func place(high: CGFloat, foot: CGFloat, room: CGFloat) -> CGRect? {
        guard !top else { return nil }
        let ratio = image.size.width / max(image.size.height, 1)
        for larger in [1, 1.12, 1.25] as [CGFloat] {
            // A wide one (wings, a long tail) may reach over both edges of the screen, but not by half of itself.
            let tall = min(high * larger, room * 1.5 / ratio), wide = tall * ratio
            let x = room / 2 - wide * stance
            if !left || x <= 0, !right || x + wide >= room { return CGRect(x: x, y: foot - tall + (larger > 1 ? tall - high : 0) * 0.6, width: wide, height: tall) }
        }
        return nil
    }

    private final class Box { let value: EmberStanding?; init(_ value: EmberStanding?) { self.value = value } }
    private static let cache: NSCache<NSString, Box> = { let cache = NSCache<NSString, Box>(); cache.countLimit = 5; return cache }()

    private actor Worker {
        private nonisolated let queue = ArtQueue.make("ember.standing")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }
        func make(_ art: CGImage, gaze: CGPoint?, key: NSString) -> EmberStanding? {
            if let kept = cache.object(forKey: key) { return kept.value }
            let made = autoreleasepool { EmberStanding.make(art, gaze: gaze) }
            cache.setObject(Box(made), forKey: key)
            return made
        }
    }
    private static let worker = Worker()

    /// Nil while nobody has looked; a nil inside once the art is known to give none.
    static func kept(_ art: UIImage, name: String) -> EmberStanding?? {
        guard let image = art.cgImage, let box = cache.object(forKey: FigureCutout.key(image, name: name)) else { return nil }
        return .some(box.value)
    }
    static func of(_ art: UIImage, name: String) async -> EmberStanding? {
        guard let picture = art.cgImage else { return nil }
        return await worker.make(picture, gaze: ArtFocus.head(art), key: FigureCutout.key(picture, name: name))
    }

    static func make(_ art: CGImage, gaze: CGPoint?) -> EmberStanding? {
        let gaze = gaze ?? ArtFocus.gaze(art)
        guard let lifted = FigureCutout.lift(art, gaze: gaze) else { return nil }
        let mask = lifted.mask, w = mask.width, h = mask.height, body = mask.body()
        let all = mask.filled.reduce(0) { $0 + ($1 ? 1 : 0) }, main = body.reduce(0) { $0 + ($1 ? 1 : 0) }
        // A head the cutting has lost (a flame, a hood of smoke): the eye goes where nothing stands.
        if lifted.face == nil, let gaze {
            let x = Int(gaze.x * CGFloat(w)), y = Int(gaze.y * CGFloat(h)), near = max(2, w / 40)
            guard (-1...1).contains(where: { dy in (-1...1).contains { mask[x + $0 * near, y + dy * near] } }) else { return nil }
        }
        // One solid thing of some size, with an edge one can tell.
        guard main > w * h / 16, main < w * h * 3 / 4, CGFloat(main) > CGFloat(all) * 0.9 else { return nil }
        var known = 0, faint = 0, x0 = w, x1 = 0, y0 = h, y1 = 0, left = 0, right = 0, top: [Int] = [], weight = 0
        for y in 0..<h { for x in 0..<w where body[y * w + x] {
            x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y); weight += x
            if x < 2 { left += 1 }; if x > w - 3 { right += 1 }; if y == 1 { top.append(x) }
            for (dx, dy) in [(1, 0), (-1, 0), (0, -1)] where !mask[x + dx, y + dy] {
                if let change = mask.difference((x - 2 * dx, y - 2 * dy), (x + 2 * dx, y + 2 * dy)) { known += 1; if change < 12 { faint += 1 } }
            }
        } }
        guard known > 0, CGFloat(faint) / CGFloat(known) < 0.36, y1 - y0 > h / 3 else { return nil }
        let wide = CGFloat(x1 - x0 + 1), tall = CGFloat(y1 - y0 + 1), scale = CGFloat(art.width) / CGFloat(w), pad: CGFloat = 4
        let crop = CGRect(x: (CGFloat(x0) - pad) * scale, y: (CGFloat(y0) - pad) * scale, width: (wide + 2 * pad) * scale, height: (tall + pad) * scale).intersection(CGRect(x: 0, y: 0, width: art.width, height: art.height))
        guard let cut = lifted.figure.cropping(to: crop.integral), let lit = EmberFigure.lit(cut, width: min(cut.width, 1300), line: CGFloat(min(cut.width, 1300)) / 330) else { return nil }
        let head = lifted.face.map { $0.midX } ?? gaze.map { $0.x * CGFloat(w) } ?? CGFloat(weight / main)
        let middle = (head * 0.55 + CGFloat(weight / main) * 0.45) * scale
        let scaled = CGFloat(lit.width) / crop.width * scale
        let tips = tips(top, of: w), clear = lifted.face.map { $0.insetBy(dx: -$0.width * 0.5, dy: -$0.height * 0.8) } ?? gaze.map { CGRect(x: ($0.x - 0.1) * CGFloat(w), y: ($0.y - 0.16) * CGFloat(h), width: 0.2 * CGFloat(w), height: 0.3 * CGFloat(h)) }
        // A wing or a blade that leaves the art away from the head fades into the dark; a cut by the head stays a cut.
        let fades = top.count > w / 40, soft = fades && top.count < w * 2 / 5 && clear.map { clear in !tips.contains { $0.intersects(clear) } } == true
        let image = soft ? faded(lit, tips.map { CGRect(x: $0.minX * scaled - crop.minX / scale * scaled, y: $0.minY * scaled, width: $0.width * scaled, height: $0.height * scaled) }) : lit
        return EmberStanding(image: UIImage(cgImage: image), stance: min(0.9, max(0.1, (middle - crop.minX) / crop.width)), left: left > h / 40, right: right > h / 40, top: fades && !soft)
    }

    /// Where the figure leaves the art at its top, each place with the room its fading needs.
    private static func tips(_ columns: [Int], of width: Int) -> [CGRect] {
        var runs: [ClosedRange<Int>] = []
        for x in columns { if let last = runs.last, x - last.upperBound < width / 16 { runs[runs.count - 1] = last.lowerBound...x } else { runs.append(x...x) } }
        return runs.map { run in
            let reach = CGFloat(run.count) / 2 * 1.5 + CGFloat(width) * 0.05
            return CGRect(x: CGFloat(run.lowerBound + run.upperBound) / 2 - reach, y: -CGFloat(width) * 0.13, width: 2 * reach, height: CGFloat(width) * 0.26)
        }
    }
    private static func faded(_ image: CGImage, _ tips: [CGRect]) -> CGImage {
        let size = CGSize(width: image.width, height: image.height), format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            UIImage(cgImage: image).draw(at: .zero)
            cg.setBlendMode(.destinationOut)
            guard let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.black.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 0.3, 1]) else { return }
            for tip in tips {
                cg.saveGState(); cg.translateBy(x: tip.midX, y: tip.midY); cg.scaleBy(x: tip.width / 2, y: tip.height / 2)
                cg.drawRadialGradient(fade, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: []); cg.restoreGState()
            }
        }.cgImage ?? image
    }
}

/// A commander on the stage: the figure itself, or a large plate with its art where the art can't be cut. Fills its frame; `foot` is the
/// line its feet stand on, from the top, and the ribbon hides what the art's lower edge cuts.
struct EmberHero: View {
    let commander: String?
    let colors: [String]
    let size: CGSize
    let foot: CGFloat
    /// How much room the figure has over the foot.
    let high: CGFloat
    var art: CardArtSelection = .active
    var shipped: String? = nil
    /// A card as it was in the game, where the art is that one's.
    var card: ZoneCard? = nil
    var pool = true
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var found: (name: String, figure: EmberStanding?)?

    private var name: String? { shipped ?? commander }

    var body: some View {
        let picture = shipped.flatMap { UIImage(named: $0) } ?? arrived
        ZStack(alignment: .topLeading) {
            if let name, let picture {
                let known = found?.name == name ? found : EmberStanding.kept(picture, name: name).map { (name: name, figure: $0) }
                if let known {
                    if let figure = known.figure, let place = figure.place(high: high, foot: foot, room: size.width) {
                        if pool { Ellipse().fill(RadialGradient(colors: [Color(hex: 0x0A0408, opacity: 0.8), Color(hex: 0x0A0408, opacity: 0)], center: .center, startRadius: 0, endRadius: size.width * 0.38))
                            .frame(width: size.width * 0.76, height: 46).offset(x: size.width * 0.12, y: foot - 30) }
                        Image(uiImage: figure.image).resizable().interpolation(.high).frame(width: place.width, height: place.height).offset(x: place.minX, y: place.minY).transition(.opacity)
                    } else {
                        plate(name).transition(.opacity)
                    }
                }
            } else if name == nil { plate("") }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background {
            if let card {
                NativeCardArtworkView(card: card, variant: .inspection, contentMode: .fill, artOnly: true, settled: { arrived = $0 }) { _, _ in Color.clear }.frame(width: 1, height: 1).clipped().opacity(0)
            } else if let commander, shipped == nil {
                NativeCardArtworkView(name: commander, variant: .inspection, contentMode: .fill, artOnly: true, art: art, settled: { arrived = $0 }) { _, _ in Color.clear }
                    .frame(width: 1, height: 1).clipped().opacity(0).id(commander)
            }
        }
        .task(id: "\(name ?? "")|\(arrived.map { "\(ObjectIdentifier($0))" } ?? "")") {
            guard let name, let picture = shipped.flatMap({ UIImage(named: $0) }) ?? arrived else { return }
            let figure = await EmberStanding.of(picture, name: name)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { found = (name, figure) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func plate(_ name: String) -> some View {
        let wide = min(size.width * 0.66, high * 0.8), tall = wide * 1.25
        return EmberPageTile(name: "", commander: name.isEmpty || shipped != nil ? nil : name, shipped: shipped, colors: colors, width: wide, art: art, gold: true, bare: true)
            .offset(x: (size.width - wide) / 2, y: foot - tall + 6 - max(0, high - tall - 30) * 0.5)
    }
}

/// A plate on a page: a deck, an event, a way to play. Its art is a card's or a picture shipped with the app, and a line of its own stands
/// in the foot. 1.25 times as high as wide.
struct EmberPageTile<Foot: View>: View {
    let name: String
    var commander: String? = nil
    var shipped: String? = nil
    var colors: [String] = []
    let width: CGFloat
    var art: CardArtSelection = .active
    var gold = false
    var bare = false
    /// A long list shows its art in the plate alone.
    var cuts = true
    /// A card in a deck: named as on the table, with how many there are.
    var card = false
    var legendary = false
    var count = 1
    @ViewBuilder var foot: () -> Foot
    @Environment(\.displayScale) private var scale
    @State private var arrived: UIImage?

    var body: some View {
        var face = EmberTile.Face(size: CGSize(width: (width * 2).rounded() / 2, height: (width * 2.5).rounded() / 2), scale: scale)
        face.page = true; face.bare = bare; face.name = name; face.commander = gold; face.crowned = false
        face.card = card; face.legendary = legendary; face.count = count
        face.tint = LookTint(colors: Set(colors))
        let unit = width / 112
        return EmberTileFace(face: face, size: CGSize(width: width, height: width * 1.25), art: shipped.flatMap { UIImage(named: $0) } ?? arrived, cuts: cuts, subject: "\(shipped ?? commander ?? "")|\(art.hashValue)")
            .overlay(alignment: .bottom) { foot().frame(width: 84 * unit, height: 23 * unit).padding(.bottom, 9.5 * unit) }
            .background {
                if let commander, shipped == nil {
                    NativeCardArtworkView(name: commander, variant: width > 90 ? .inspection : .board, contentMode: .fill, artOnly: true, art: art, settled: { arrived = $0 }) { _, _ in Color.clear }
                        .frame(width: 1, height: 1).clipped().opacity(0).id(commander)
                }
            }
    }
}

extension EmberPageTile where Foot == EmptyView {
    init(name: String, commander: String? = nil, shipped: String? = nil, colors: [String] = [], width: CGFloat, art: CardArtSelection = .active, gold: Bool = false, bare: Bool = false, cuts: Bool = true) {
        self.init(name: name, commander: commander, shipped: shipped, colors: colors, width: width, art: art, gold: gold, bare: bare, cuts: cuts, foot: { EmptyView() })
    }
}
