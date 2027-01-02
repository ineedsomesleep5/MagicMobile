import SwiftUI
import UIKit
import Vision

/// A player: their commander's head and shoulders in an arched brass frame (theirs pewter), all of it inside the arch, the life on a
/// glowing capsule of red on its foot (theirs teal), small enough to leave the face alone.
struct InnPortrait: View {
    let model: LookPortraitModel
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var art: UIImage?
    @State private var head: UIImage?

    private var commander: String? { model.player.commanders?.compactMap(\.name).first { !$0.isEmpty } }
    private var side: CGFloat { model.diameter }
    /// Drawn 50 wide.
    private var unit: CGFloat { side / 50 }
    private var rim: CGFloat { 2.6 * unit }
    private func arch(_ out: CGFloat = 0) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 14.5 * unit + out, bottomLeadingRadius: 9 * unit + out, bottomTrailingRadius: 9 * unit + out,
                               topTrailingRadius: 14.5 * unit + out, style: .circular)
    }

    var body: some View {
        ZStack {
            frame
            picture
        }
        .frame(width: side, height: side)
        // Behind, never beside: a shape without a size of its own would grow to the light's.
        .background { light }
        .overlay(alignment: .bottom) { life.offset(y: 8.6 * unit) }
        .overlay { if model.commanderReady, !model.out { crown } }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: model.active)
        .task(id: art.map(ObjectIdentifier.init)) { await close() }
        .accessibilityHidden(true)
    }

    private func close() async {
        guard let art, let commander else { head = nil; return }
        let made = await InnFace.of(art, name: commander)
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { head = made }
    }

    // MARK: Frame and light

    private var metal: [UInt32] { model.viewer ? [0xFFDB94, 0xE0A04A, 0x9C6224] : [0xE2EBE4, 0xA9B5AB, 0x66716A] }
    private var frame: some View {
        arch(rim).fill(LinearGradient(colors: metal.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: side + 2 * rim, height: side + 2 * rim)
            .background { arch(rim + 1).fill(edge ?? InnStyle.outline).padding(edge == nil ? -1.2 * unit : -3) }
    }
    private var edge: Color? {
        switch model.mark {
        case .attackable: Color(hex: 0xFF7A2E)
        case .target: InnStyle.target
        case .none: nil
        }
    }
    private var light: some View {
        let color: Color = if let edge { edge.opacity(0.9) } else if model.active, !model.out {
            (model.viewer ? InnStyle.hearth : Color(hex: 0x6FD3D8)).opacity(0.85)
        } else { .black.opacity(0.38) }
        return Circle().fill(RadialGradient(stops: [.init(color: color, location: 0.68), .init(color: color.opacity(0.35), location: 0.82), .init(color: color.opacity(0), location: 1)],
                                            center: .center, startRadius: 0, endRadius: side * 0.86))
            .frame(width: side * 1.72, height: side * 1.72)
    }

    // MARK: The picture

    private var picture: some View {
        ZStack {
            Color(hex: InnStyle.outlineInk)
            if let commander {
                // Kept under the close picture: it is where the art comes from.
                NativeCardArtworkView(name: commander, variant: .inspection, contentMode: .fill, artOnly: true, settled: { art = $0 }) { _, _ in initial }
                    .frame(width: side, height: side)
            } else {
                initial
            }
            if let head { Image(uiImage: head).resizable().interpolation(.high).brightness(0.06).contrast(1.06).saturation(1.08).transition(.opacity) }
        }
        .frame(width: side, height: side)
        .clipShape(arch())
        .overlay(arch().strokeBorder(InnStyle.outline, lineWidth: max(1, 0.9 * unit)))
        .saturation(model.out ? 0 : 1)
        .opacity(model.out ? 0.5 : 1)
    }

    /// Above the life.
    private var initial: some View {
        Text(String(model.name.prefix(1)).uppercased())
            .font(InnStyle.font(.title, side * 0.5)).foregroundStyle(InnStyle.second)
            .frame(width: side, height: side * 0.74).frame(height: side, alignment: .top)
    }

    // MARK: Life

    /// A small plate on the foot of the frame, clear of its rounded corners and of the face.
    private var life: some View {
        let text = model.out ? String(localized: "Out") : "\(model.life)"
        let drop: [UInt32] = model.out ? [0x6E665C, 0x3E3831, 0x1E1A16] : model.viewer ? [0xF2592A, 0xC42E12, 0x8A1A0A] : [0x3FB7BE, 0x1C7F8A, 0x0F5560]
        let metal: [UInt32] = model.viewer ? [0xFFD27C, 0xE2A546] : [0xD3DDD5, 0xA9B8AE]
        let low = model.low && !model.out
        return Capsule(style: .circular).fill(RadialGradient(colors: drop.map { Color(hex: $0) }, center: UnitPoint(x: 0.62, y: 0.12), startRadius: 0, endRadius: 24 * unit))
            .overlay { Capsule(style: .circular).inset(by: 1.7 * unit).stroke(LinearGradient(colors: [.white.opacity(0.5), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3)), lineWidth: 0.8 * unit) }
            .overlay(Capsule(style: .circular).strokeBorder(LinearGradient(colors: (low ? [0xFFE27A, 0xFFC21C] : metal).map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom), lineWidth: 1.6 * unit))
            .background { Capsule(style: .circular).fill(low ? Color(hex: 0xFF4A1E) : InnStyle.outline).padding(low ? -2.5 : -1.2 * unit) }
            .overlay { InnInk(text, color: low ? 0xFFE27A : InnStyle.numberInk, size: InnInk.fitting(text, size: (model.out ? 13 : 16.5) * unit, room: 28 * unit)) }
            .frame(width: (text.count > 2 ? 38 : 32) * unit, height: 18 * unit)
            .shadow(color: .black.opacity(0.45), radius: 2.5 * unit, y: 2 * unit)
    }

    /// The commander waits and can be cast.
    private var crown: some View {
        InnCrown().fill(Color(hex: 0x3A1608))
            .frame(width: side * 0.22, height: side * 0.15)
            .frame(width: side * 0.4, height: side * 0.4)
            .background(Circle().fill(InnStyle.brass))
            .background(Circle().fill(InnStyle.outline).padding(-1.5))
            .offset(x: side * 0.52, y: -side * 0.24)
    }
}

/// Head and shoulders out of a card's art, square, for the arch: the head stands in the upper half, where the life leaves room, with
/// the picture's own background round it. Made once for each picture, off the main thread.
enum InnFace {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 12
        return cache
    }()
    private actor Worker {
        private nonisolated let queue = ArtQueue.make("face")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

        func make(_ art: CGImage, key: NSString) -> UIImage? {
            if let kept = cache.object(forKey: key) { return kept }
            guard let made = autoreleasepool(invoking: { art.cropping(to: InnFace.square(art)).map { InnFace.small($0) } }) else { return nil }
            cache.setObject(made, forKey: key)
            return made
        }
    }
    private static let worker = Worker()

    static func of(_ art: UIImage, name: String) async -> UIImage? {
        guard let picture = art.cgImage else { return nil }
        return await worker.make(picture, key: FigureCutout.key(picture, name: name) as NSString)
    }

    /// In the art's own points, from the top.
    static func square(_ art: CGImage) -> CGRect {
        let w = CGFloat(art.width), h = CGFloat(art.height)
        // Nothing found: the upper middle, where most art has its head.
        var middle = w / 2, top = h * 0.06, side = h * 0.72
        let gaze = ArtFocus.gaze(art)
        if let lifted = FigureCutout.lift(art, gaze: gaze) {
            let scale = w / CGFloat(lifted.mask.width), mask = lifted.mask
            func crown(_ x: CGFloat, from: CGFloat) -> CGFloat? { (max(0, Int(from))..<mask.height).first { mask[Int(x), $0] }.map { CGFloat($0) * scale } }
            if let face = lifted.face {
                // Hair, horns or a hat belong to the head, up to one face above it.
                let above = crown(face.midX, from: face.minY - face.height) ?? face.minY * scale
                middle = face.midX * scale
                top = min(above, (face.minY - face.height * 0.12) * scale)
                side = max((face.maxY * scale - top) * 1.62, h * 0.34)
            } else if let gaze {
                return near(gaze, art)
            } else if let fit = FigureFit.place(mask, face: nil) {
                middle = fit.center.x * scale
                top = crown(fit.center.x, from: 0) ?? top
                side = h * 0.52
            }
        } else if let share = FigureCutout.face(art, gaze: gaze) {
            let face = CGRect(x: share.minX * w, y: share.minY * h, width: share.width * w, height: share.height * h)
            middle = face.midX; top = face.minY - face.height * 0.3; side = max(face.height * 2.25, h * 0.34)
        } else if let gaze {
            return near(gaze, art)
        }
        side = min(side, w, h)
        return CGRect(x: min(max(middle - side / 2, 0), w - side), y: min(max(top - side * 0.05, 0), h - side), width: side, height: side).integral
    }

    /// A beast: where the eye goes, in the middle of what the life leaves free.
    private static func near(_ gaze: CGPoint, _ art: CGImage) -> CGRect {
        let w = CGFloat(art.width), h = CGFloat(art.height), side = min(h * 0.66, w)
        let window = CGRect(x: min(max(gaze.x * w - side / 2, 0), w - side), y: min(max(gaze.y * h - side * 0.4, 0), h - side), width: side, height: side)
        return FigureFit.clear(window, lettering: ArtFocus.lettering(art), gaze: gaze, least: h * 0.34, width: w, height: h).integral
    }

    /// As large as a 100 point portrait needs.
    private static func small(_ image: CGImage) -> UIImage {
        let side = CGFloat(min(300, image.width)), format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            context.cgContext.interpolationQuality = .high
            UIImage(cgImage: image).draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        }
    }
}
