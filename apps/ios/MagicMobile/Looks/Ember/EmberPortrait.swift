import SwiftUI
import UIKit

/// The arch of a player's seat, in a box of 112 by 124.
struct EmberArch: Shape {
    static let frame = EmberPath.make("M8 116V50Q8 8 56 6Q104 8 104 50V116L96 120H16Z"), glass = EmberPath.make("M17 110V51Q17 17 56 15Q95 17 95 51V110Z")
    static let box = CGSize(width: 112, height: 124)

    func path(in rect: CGRect) -> Path {
        Path(Self.frame).applying(CGAffineTransform(a: rect.width / Self.box.width, b: 0, c: 0, d: rect.height / Self.box.height, tx: rect.minX, ty: rect.minY))
    }
}

/// A commander in the arch, one picture: brass round it, and its figure steps out at the top when the shared check says the art allows it,
/// as out of a plate (`EmberFigure`, `EmberStand`).
enum EmberSeatPicture {
    /// How far the picture reaches past the arch's box, in its units.
    static let over = UIEdgeInsets(top: 26, left: 24, bottom: 4, right: 24)

    static func paint(_ art: EmberFigure?, initial: String, mine: Bool, width: CGFloat, scale: CGFloat) -> UIImage {
        let unit = width / EmberArch.box.width, size = CGSize(width: (EmberArch.box.width + over.left + over.right) * unit, height: (EmberArch.box.height + over.top + over.bottom) * unit)
        return EmberPictures.draw(size, scale: scale) { cg in
            cg.interpolationQuality = .high
            cg.scaleBy(x: unit, y: unit); cg.translateBy(x: over.left, y: over.top)
            func draw(_ image: CGImage, _ rect: CGRect) {
                cg.saveGState(); cg.translateBy(x: rect.minX, y: rect.maxY); cg.scaleBy(x: 1, y: -1); cg.draw(image, in: CGRect(origin: .zero, size: rect.size)); cg.restoreGState()
            }
            let metal = mine ? EmberStyle.brass : [0xE6F4F4, 0x8FB2B8, 0x2F4E58] as [UInt32]
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 3 * unit), blur: 6 * unit, color: EmberStyle.cg(0x03010A, 0.8))
            cg.ember(stroke: EmberArch.frame, EmberStyle.ink, 4)
            cg.restoreGState()
            cg.ember(fill: EmberArch.frame, metal, [0, 0.45, 1], from: CGPoint(x: 20, y: 6), to: CGPoint(x: 60, y: 120))
            cg.ember(stroke: EmberPath.make("M12.5 113V50Q12.5 13 56 10.5Q99.5 13 99.5 50V113"), mine ? 0xFFF6D0 : 0xF2FFFF, 1.4, 0.8)
            cg.saveGState()
            cg.addPath(EmberArch.glass); cg.clip()
            cg.ember(fill: EmberArch.glass, mine ? 0x5A1C16 : 0x0F4450)
            if let art {
                draw(art.back, place(EmberFigure.Window.arch.back))
            } else {
                cg.ember(fill: EmberLetters.line(initial, size: 58, middle: CGPoint(x: 56, y: 78)), EmberStyle.warmNumber)
            }
            cg.ember(fill: EmberArch.glass, [EmberStyle.ink, EmberStyle.ink, EmberStyle.ink], [0, 0.6, 1], alpha: [0, 0, 0.95], from: CGPoint(x: 0, y: 40), to: CGPoint(x: 0, y: 108))
            cg.restoreGState()
            cg.ember(stroke: EmberArch.glass, EmberStyle.ink, 2.6)
            if let figure = art?.figure {
                // Free above, held by the arch below its shoulders.
                let room = CGMutablePath(); room.addRect(CGRect(x: -24, y: -26, width: 160, height: edge + 26.5)); room.addPath(EmberArch.glass)
                cg.saveGState(); cg.addPath(room); cg.clip()
                draw(figure, place(EmberFigure.Window.arch.stage))
                cg.restoreGState()
            }
        }
    }

    /// The line a figure steps over, and where a plate's units lie in the arch.
    private static let edge: CGFloat = 36
    private static func place(_ rect: CGRect) -> CGRect {
        let k: CGFloat = 78 / 92
        return CGRect(x: 17 + (rect.minX - 14) * k, y: edge + (rect.minY - 32) * k, width: rect.width * k, height: rect.height * k)
    }

    private actor Painter {
        private nonisolated let queue = ArtQueue.make("ember.seat")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }
        func paint(_ art: EmberFigure, mine: Bool, width: CGFloat, scale: CGFloat) -> UIImage {
            autoreleasepool { EmberSeatPicture.paint(art, initial: "", mine: mine, width: width, scale: scale) }
        }
    }
    private static let painter = Painter()
    static func make(_ art: EmberFigure, mine: Bool, width: CGFloat, scale: CGFloat) async -> UIImage {
        await painter.paint(art, mine: mine, width: width, scale: scale)
    }
}

/// Anybody's commander in the arch, `width` across: plain framed art first, the figure when it is ready.
struct EmberSeatFace: View {
    let commander: String?
    let initial: String
    let mine: Bool
    let width: CGFloat
    var art: CardArtSelection = .active
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var shown: (name: String, image: UIImage)?

    private var key: String { "seat|\(commander ?? "")|\(art.hashValue)|\(mine)|\((width * 2).rounded())|\(scale)" }
    private var high: CGFloat { width * EmberArch.box.height / EmberArch.box.width }

    var body: some View {
        let unit = width / EmberArch.box.width, over = EmberSeatPicture.over
        Image(uiImage: EmberPictures.find(key) ?? (shown?.name == commander ? shown?.image : nil)
              ?? EmberPictures.kept("seat-empty|\(commander == nil ? initial : "")|\(mine)|\(width)|\(scale)") { EmberSeatPicture.paint(nil, initial: commander == nil ? initial : "", mine: mine, width: width, scale: scale) })
            .resizable()
            .frame(width: width + (over.left + over.right) * unit, height: high + (over.top + over.bottom) * unit)
            .offset(y: (over.bottom - over.top) / 2 * unit)
            .frame(width: width, height: high)
            .background {
                if let commander {
                    NativeCardArtworkView(name: commander, variant: .inspection, contentMode: .fill, artOnly: true, art: art, settled: { arrived = $0 }) { _, _ in Color.clear }
                        .frame(width: 1, height: 1).clipped().opacity(0).id(commander)
                }
            }
            .task(id: "\(key)|\(arrived.map { "\(ObjectIdentifier($0))" } ?? "")") { await draw() }
            .accessibilityHidden(true)
    }

    private func draw() async {
        guard let commander, let arrived, let picture = arrived.cgImage else { return }
        let key = key, mine = mine, width = width, scale = scale, name = FigureCutout.key(picture, name: commander) as String, fine = width > 90
        func show(_ figure: EmberFigure, last: Bool) async {
            let made = await EmberSeatPicture.make(figure, mine: mine, width: width, scale: scale)
            guard !Task.isCancelled, self.commander == commander else { return }
            if last { EmberPictures.keep(made, key) }
            withAnimation(reduceMotion || figure.figure == nil ? nil : .easeOut(duration: 0.25)) { shown = (commander, made) }
        }
        if EmberFigure.kept(name, window: .arch, cut: true, fine: fine) == nil, let framed = await EmberFigure.of(arrived, picture: name, window: .arch, cut: false, fine: fine) { await show(framed, last: false) }
        guard !Task.isCancelled, let figure = await EmberFigure.of(arrived, picture: name, window: .arch, cut: true, fine: fine) else { return }
        await show(figure, last: true)
    }
}

/// A player: their commander in the arch, the life on a plate across its foot, red for you and teal for them.
struct EmberPortrait: View {
    let model: LookPortraitModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    private var commander: String? { model.player.commanders?.compactMap(\.name).first { !$0.isEmpty } }
    /// The arch is 96 of its box's 112 wide.
    private var width: CGFloat { model.diameter * 112 / 96 }
    private var unit: CGFloat { model.diameter / 96 }

    var body: some View {
        EmberSeatFace(commander: commander, initial: String(model.name.prefix(1)).uppercased(), mine: model.viewer, width: width)
            .background { light }
            .saturation(model.out ? 0 : 1).opacity(model.out ? 0.6 : 1)
            .overlay(alignment: .bottom) { life.offset(y: 20 * unit) }
            .overlay(alignment: .topTrailing) { if model.commanderReady, !model.out { crown.offset(x: 6 * unit, y: -6 * unit) } }
            .offset(y: -12 * unit)
            .frame(width: model.diameter, height: model.diameter)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: model.active)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var light: some View {
        let box = CGSize(width: width, height: width * EmberArch.box.height / EmberArch.box.width), signals = LookSignals.current
        switch model.mark {
        case .attackable, .target:
            let color = model.mark == .target ? signals.target : signals.attacking
            EmberGlow(outline: .arch, size: box, kind: .glow(blur: 13, spread: 4), color: color)
            EmberGlow(outline: .arch, size: box, kind: .rim(3), color: color)
        case .none:
            EmberGlow(outline: .arch, size: box, kind: .glow(blur: 14, spread: 3), color: Color(hex: model.viewer ? 0xFF9A3C : 0x3FC4E8, opacity: 0.8)).opacity(model.active ? 1 : 0)
        }
    }

    private var life: some View {
        let size = CGSize(width: 92 * unit, height: 50 * unit), mine = model.viewer
        return ZStack {
            Image(uiImage: EmberPictures.kept("life|\(mine)|\(model.out)|\(Int(size.width * 2))") { Self.plate(mine: mine, out: model.out, unit: unit) })
            if model.out {
                EmberLine(text: String(localized: "Out"), size: 25 * unit, edge: 0.12, align: .center).frame(width: 74 * unit)
            } else {
                EmberInk(text: "\(model.life)", size: 37 * unit, fill: model.low ? .plain(0xFFD63A) : .number, edge: 0.095, room: 70 * unit)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private static func plate(mine: Bool, out: Bool, unit: CGFloat) -> UIImage {
        EmberPictures.draw(CGSize(width: 96 * unit, height: 54 * unit), scale: 3) { cg in
            cg.scaleBy(x: unit, y: unit); cg.translateBy(x: 2, y: 2)
            let rim = EmberPath.make("M12 10Q46 4 80 10Q92 24 80 40Q46 48 12 40Q0 24 12 10Z"), face = EmberPath.make("M15 14Q46 8.5 77 14Q86 24.5 77 36Q46 43 15 36Q6 24.5 15 14Z")
            cg.ember(stroke: rim, EmberStyle.ink, 3.6)
            cg.ember(fill: rim, EmberStyle.brass, [0, 0.45, 1], from: CGPoint(x: 0, y: 6), to: CGPoint(x: 0, y: 46))
            cg.ember(fill: face, out ? [0x8A8F9C, 0x4D525E, 0x23262E] : mine ? [0xFF7A55, 0xD42A1C, 0x7C0E12] : [0x5BD6E0, 0x17808C, 0x08353F], from: CGPoint(x: 0, y: 10), to: CGPoint(x: 0, y: 40))
            cg.ember(stroke: face, EmberStyle.ink, 1.2)
            cg.ember(fill: EmberPath.make("M15 14Q46 8.5 77 14Q81 18 81 22Q46 15 11 22Q11 18 15 14Z"), 0xFFFFFF, 0.3)
        }
    }

    /// Your commander can be cast: its crown, lit.
    private var crown: some View {
        Image(uiImage: EmberPictures.kept("crown|\(Int(unit * 100))") {
            EmberPictures.draw(CGSize(width: 56 * unit, height: 46 * unit), scale: 3) { cg in
                cg.scaleBy(x: unit, y: unit)
                cg.setShadow(offset: .zero, blur: 9 * unit, color: EmberStyle.cg(0xFFB23E))
                cg.beginTransparencyLayer(auxiliaryInfo: nil)
                EmberTile.crown(cg, at: CGPoint(x: 28, y: 33), size: 1.25)
                cg.endTransparencyLayer()
            }
        })
    }
}
