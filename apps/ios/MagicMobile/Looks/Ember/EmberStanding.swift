import SwiftUI
import UIKit

/// A commander standing free on a page, out of every frame: its figure alone in the night's two lights. Only where the art gives a whole
/// one whose head is known: what the art's own edge cuts must lie off the screen or behind the words under it (`EmberScene.place`).
struct EmberStanding {
    /// Cropped to the figure.
    let image: UIImage
    /// Where its head is, and where the art's edge cuts it.
    let stance: EmberStance
    /// Where it lies in the art, in shares from the upper left.
    let place: CGRect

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

    /// `plain` leaves the figure as the art has it, without the two lights and the dark line round it.
    static func make(_ art: CGImage, gaze: CGPoint?, plain: Bool = false, lifted given: (figure: CGImage, mask: FigureFit.Mask, face: CGRect?)? = nil) -> EmberStanding? {
        let gaze = gaze ?? ArtFocus.gaze(art)
        guard let lifted = given ?? FigureCutout.lift(art, gaze: gaze), lifted.face != nil || gaze != nil else { return nil }
        let mask = lifted.mask, w = mask.width, h = mask.height, body = mask.body()
        let all = mask.filled.reduce(0) { $0 + ($1 ? 1 : 0) }, main = body.reduce(0) { $0 + ($1 ? 1 : 0) }
        // A head the cutting has lost (a flame, a hood of smoke): the eye goes where nothing stands.
        if lifted.face == nil, let gaze {
            let x = Int(gaze.x * CGFloat(w)), y = Int(gaze.y * CGFloat(h)), near = max(2, w / 40)
            guard (-1...1).contains(where: { dy in (-1...1).contains { mask[x + $0 * near, y + dy * near] } }) else { return nil }
        }
        // One solid thing of some size, with an edge one can tell.
        guard main > w * h / 16, main < w * h * 3 / 4, CGFloat(main) > CGFloat(all) * 0.9 else { return nil }
        var known = 0, faint = 0, x0 = w, x1 = 0, y0 = h, y1 = 0, left = 0, right = 0, top: [Int] = []
        for y in 0..<h { for x in 0..<w where body[y * w + x] {
            x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
            if x < 2 { left += 1 }; if x > w - 3 { right += 1 }; if y == 1 { top.append(x) }
            for (dx, dy) in [(1, 0), (-1, 0), (0, -1)] where !mask[x + dx, y + dy] {
                if let change = mask.difference((x - 2 * dx, y - 2 * dy), (x + 2 * dx, y + 2 * dy)) { known += 1; if change < 12 { faint += 1 } }
            }
        } }
        guard known > 0, CGFloat(faint) / CGFloat(known) < 0.36, y1 - y0 > h / 3 else { return nil }
        // A broad beast cut at its side, whose head is only a guess: on an upright page half of it, and maybe the real head, would be gone.
        if lifted.face == nil, left > h / 40 || right > h / 40, (x1 - x0) * 4 > (y1 - y0) * 5 { return nil }
        let wide = CGFloat(x1 - x0 + 1), tall = CGFloat(y1 - y0 + 1), scale = CGFloat(art.width) / CGFloat(w), pad: CGFloat = 4
        let crop = CGRect(x: (CGFloat(x0) - pad) * scale, y: (CGFloat(y0) - pad) * scale, width: (wide + 2 * pad) * scale, height: (tall + pad) * scale).intersection(CGRect(x: 0, y: 0, width: art.width, height: art.height))
        guard let cut = lifted.figure.cropping(to: crop.integral), let lit = plain ? cut : EmberFigure.lit(cut, width: min(cut.width, 1300), line: CGFloat(min(cut.width, 1300) * cut.height / cut.width) / 470) else { return nil }
        let scaled = CGFloat(lit.width) / crop.width * scale
        let tips = tips(top, of: w), head = lifted.face.map { $0.insetBy(dx: -$0.width * 0.2, dy: -$0.height * 0.3).offsetBy(dx: 0, dy: -$0.height * 0.12) }
            ?? CGRect(x: ((gaze?.x ?? 0.5) - 0.07) * CGFloat(w), y: ((gaze?.y ?? 0.3) - 0.1) * CGFloat(h), width: 0.14 * CGFloat(w), height: 0.2 * CGFloat(h)), clear = head.insetBy(dx: -head.width * 0.3, dy: -head.height * 0.3)
        // A wing or a blade that leaves the art away from the head fades into the dark; a cut by the head stays a cut.
        let fades = top.count > w / 40, soft = fades && top.count < w * 2 / 5 && !tips.contains { $0.intersects(clear) }
        let image = soft ? faded(lit, tips.map { CGRect(x: $0.minX * scaled - crop.minX / scale * scaled, y: $0.minY * scaled, width: $0.width * scaled, height: $0.height * scaled) }) : lit
        let box = CGRect(x: head.minX * scale - crop.minX, y: head.minY * scale - crop.minY, width: head.width * scale, height: head.height * scale).intersection(CGRect(origin: .zero, size: crop.size))
        guard !box.isNull, !box.isEmpty else { return nil }
        let share = CGRect(x: box.minX / crop.width, y: box.minY / crop.height, width: box.width / crop.width, height: box.height / crop.height)
        return EmberStanding(image: UIImage(cgImage: image), stance: EmberStance(size: CGSize(width: image.width, height: image.height), head: share, left: left > h / 40, right: right > h / 40, top: fades && !soft),
                             place: CGRect(x: crop.minX / CGFloat(art.width), y: crop.minY / CGFloat(art.height), width: crop.width / CGFloat(art.width), height: crop.height / CGFloat(art.height)))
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

// MARK: On a page

/// A slanted picture plate with a thin edge and a hard shadow of its colour: a deck, an event, a way to play, a commander who can't be cut
/// out. Cyan when chosen. Its art keeps the character's head in view.
struct EmberArtPanel<Over: View>: View {
    var commander: String? = nil
    /// A picture shipped with the app instead.
    var shipped: ArenaHomeArt? = nil
    /// A card as it was in the game.
    var card: ZoneCard? = nil
    var colors: [String] = []
    let size: CGSize
    var on = false
    var slant: CGFloat = 10
    var art: CardArtSelection = .active
    var line: CGFloat = 2.2
    /// The picture alone, for a frame that is there already.
    var bare = false
    @ViewBuilder var over: () -> Over

    var body: some View {
        let shape = EmberPlateShape(slant: slant), edge = EmberStyle.edge(on), large = size.width > 150
        ZStack {
            if on, !bare { EmberGlow(outline: .plate(slant: slant), size: size, kind: .glow(blur: large ? 16 : 12, spread: 2), color: edge.opacity(0.7)) }
            if !bare { shape.fill(on ? edge : Color(hex: 0x9A2260)).offset(x: size.width > 70 ? 4 : 2, y: size.width > 70 ? 5 : 2.5) }
            if !bare { shape.stroke(Color(hex: EmberStyle.ink), lineWidth: line + 2.8) }
            picture.frame(width: size.width, height: size.height)
                .overlay(Color(hex: 0x2A0F4A, opacity: on ? 0 : 0.22))
                .overlay(LinearGradient(stops: [.init(color: Color(hex: EmberStyle.ink, opacity: 0), location: 0.45), .init(color: Color(hex: EmberStyle.ink, opacity: size.width > 70 ? 0.92 : 0.3), location: 1)], startPoint: .top, endPoint: .bottom))
                .clipShape(shape).background(shape.fill(Color(hex: EmberStyle.night)))
            if !bare { shape.stroke(edge, lineWidth: line) }
        }
        .frame(width: size.width, height: size.height)
        .overlay { over() }
    }

    @ViewBuilder private var picture: some View {
        let variant: CardImageCacheVariant = size.width > 90 ? .inspection : .board
        if let card {
            ArtWindow(focus: 0.25) { NativeCardArtworkView(card: card, variant: variant, contentMode: .fill, artOnly: true) { _, _ in ArenaColorGlass(colors: colors) } }
        } else if let shipped {
            ArenaFocusedArt(art: shipped)
        } else if let commander {
            ArenaArt(name: commander, colors: colors, variant: variant, focus: 0.2, art: art)
        } else {
            EmberStyle.blend([0x33134F, EmberStyle.night])
        }
    }
}
extension EmberArtPanel where Over == EmptyView {
    init(commander: String? = nil, shipped: ArenaHomeArt? = nil, card: ZoneCard? = nil, colors: [String] = [], size: CGSize, on: Bool = false, slant: CGFloat = 10, art: CardArtSelection = .active, line: CGFloat = 2.2, bare: Bool = false) {
        self.init(commander: commander, shipped: shipped, card: card, colors: colors, size: size, on: on, slant: slant, art: art, line: line, bare: bare, over: { EmptyView() })
    }
}

/// The name on a panel's foot, with a line under it where there is one.
struct EmberPanelWords: View {
    let title: String
    var sub: String? = nil
    var on = false
    var size: CGFloat = 22
    let room: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            EmberLabel(text: title, size: size, room: room)
            if let sub { EmberLine(text: sub, size: 15, face: .label, fill: .plain(on ? EmberStyle.cyan : EmberStyle.pale)) }
        }
        .padding(.leading, 9).padding(.bottom, 9).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}

/// A commander as large as the page allows, drawn once at the one place its `scene` gives it: two flat shapes of cyan and magenta behind
/// it, light of both on its edges. Where the art can't be cut out, or nobody knows its head, the art stands in a slanted panel instead.
struct EmberHero: View {
    let commander: String?
    let colors: [String]
    let scene: EmberScene
    var art: CardArtSelection = .active
    var shipped: ArenaHomeArt? = nil
    /// A card as it was in the game, where the art is that one's.
    var card: ZoneCard? = nil
    /// Magenta leads: whoever stands against you.
    var against = false
    var reach: CGFloat = 7
    /// Its cut foot fades away over the scene's foot; off where the page clips it.
    var sinks = true
    /// A slanted frame it stands in: free above its head where the art gives the whole figure, held by it everywhere else.
    var frame: CGRect? = nil
    /// Where it comes in from, and when.
    var from = CGSize.zero
    var pace = EmberTime.quick
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var found: (name: String, figure: EmberStanding?)?
    @State private var waits = false
    /// No picture came: a dark shape with the name's first letter stands there instead.
    @State private var empty = false

    private var name: String? { shipped.map { $0.card ?? $0.asset } ?? commander }

    var body: some View {
        let picture = shipped.flatMap { $0.card == nil ? UIImage(named: $0.asset) : nil } ?? arrived
        ZStack(alignment: .topLeading) {
            if let name, let picture {
                if let known = found?.name == name ? found : EmberStanding.kept(picture, name: name).map({ (name: name, figure: $0) }) {
                    Group {
                        if let figure = known.figure, let place = scene.place(figure.stance) { stand(figure, place) } else { panel }
                    }
                    .emberFly(x: from.width, y: from.height, at: 0.05, for: 0.42, pace: pace).id(name)
                }
            } else if name == nil { panel }
            // A picture that is late finds its plate there already; the page never has a hole. Here but not cut out yet, it stands in its frame.
            if waits, found == nil, frame == nil, picture != nil {
                panel.transition(.opacity)
            } else if waits, found == nil, frame == nil {
                let box = scene.panel
                ZStack {
                    EmberPlate(slant: 16, edge: EmberStyle.edge(!against), line: 3, drop: Color(hex: against ? EmberStyle.cyan : EmberStyle.magenta))
                    EmberPlateShape(slant: 16, inset: 1).fill(EmberStyle.blend([0x3A1666, EmberStyle.night]))
                    if empty { EmberUnknown(size: CGSize(width: min(box.width * 0.82, box.height * 0.7), height: box.height), letter: String((name ?? "?").prefix(1))).frame(height: box.height * 0.84, alignment: .top).frame(height: box.height, alignment: .bottom).clipShape(EmberPlateShape(slant: 16, inset: 1)).transition(.opacity) }
                }
                .frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY).transition(.opacity)
            }
        }
        .frame(width: scene.size.width, height: scene.size.height, alignment: .topLeading)
        .task {
            // One that is kept comes at once, and a plate before it would only flicker.
            try? await Task.sleep(for: .milliseconds(90))
            if !Task.isCancelled { waits = true }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { empty = true } }
        }
        .background {
            if let card {
                NativeCardArtworkView(card: card, variant: .inspection, contentMode: .fill, artOnly: true, settled: { arrived = $0 }) { _, _ in Color.clear }.frame(width: 1, height: 1).clipped().opacity(0)
            } else if let wanted = shipped?.card ?? (shipped == nil ? commander : nil) {
                NativeCardArtworkView(name: wanted, variant: .inspection, contentMode: .fill, artOnly: true, art: art, settled: { arrived = $0 }) { _, _ in Color.clear }
                    .frame(width: 1, height: 1).clipped().opacity(0).id(wanted)
            }
        }
        .task(id: "\(name ?? "")|\(picture.map { "\(ObjectIdentifier($0))" } ?? "")") {
            guard let name, let picture else { return }
            let figure = await EmberStanding.of(picture, name: name)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.14)) { found = (name, figure) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func stand(_ standing: EmberStanding, _ place: CGRect) -> some View {
        let figure = Image(uiImage: standing.image).resizable().interpolation(.high)
        return ZStack {
            figure.renderingMode(.template).foregroundStyle(Color(hex: against ? EmberStyle.magenta : 0x12C4D8)).offset(x: -reach * 1.7, y: -reach * 0.5)
            figure.renderingMode(.template).foregroundStyle(Color(hex: against ? 0x12C4D8 : EmberStyle.magenta)).offset(x: reach * 1.7, y: reach * 0.7)
            figure
        }
        .frame(width: place.width, height: place.height).offset(x: place.minX, y: place.minY)
        .frame(width: scene.size.width, height: scene.size.height, alignment: .topLeading)
        .mask(alignment: .topLeading) {
            VStack(spacing: 0) {
                Color.black
                if sinks { LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 46) }
            }
            .frame(width: scene.size.width + 200, height: 200 + (sinks ? scene.foot : scene.size.height + 100)).offset(x: -100, y: -200)
        }
        .mask(alignment: .topLeading) {
            if let frame {
                Path { path in
                    if !standing.stance.left, !standing.stance.right { path.addRect(CGRect(x: -40, y: -60, width: scene.size.width + 80, height: frame.minY + 90)) }
                    path.addPath(EmberPlateShape(slant: 18).path(in: frame.insetBy(dx: 1.5, dy: 1.5)))
                }
            } else { Color.black.padding(-400) }
        }
    }

    @ViewBuilder private var panel: some View {
        if let frame {
            // The art fills the frame that is there, its head in the part no word covers: a second frame inside it read as a small square (Caleb, 2027-01-01).
            EmberArtPanel(commander: commander, shipped: shipped, card: card, colors: colors, size: frame.insetBy(dx: 1.5, dy: 1.5).size, on: !against, slant: 18, art: art, bare: true)
                .environment(\.artEye, CGPoint(x: (scene.free.midX - frame.minX) / frame.width, y: max(0.2, (scene.free.minY + scene.free.height * 0.45 - frame.minY) / frame.height)))
                .offset(x: frame.minX + 1.5, y: frame.minY + 1.5)
        } else { plate }
    }

    private var plate: some View {
        let box = scene.panel
        return EmberArtPanel(commander: commander, shipped: shipped, card: card, colors: colors, size: box.size, on: !against, slant: 16, art: art, line: 3).offset(x: box.minX, y: box.minY)
    }
}
