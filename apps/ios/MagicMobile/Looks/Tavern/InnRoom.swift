import SwiftUI
import UIKit

/// The inn itself: the hearth, the rainy window, and the sign on its chains. Drawn on 390 by 844; `lift` hides that much of the
/// beam behind the status bar where a phone is short.
struct InnRoom: View {
    let width: CGFloat
    var lift: CGFloat = 0

    static func zoom(_ width: CGFloat) -> CGFloat { width / 390 }
    /// The sign's box in the painting.
    static let sign = CGRect(x: 30, y: 85, width: 330, height: 335)

    var body: some View {
        Image("inn-room").resizable()
            .frame(width: width, height: width * 844 / 390)
            .offset(y: -lift)
            .accessibilityHidden(true)
    }
}

/// The board inside the sign's frame, without the two iron straps that hold it.
struct InnSignShape: Shape {
    func path(in rect: CGRect) -> Path {
        let k = rect.width / InnRoom.sign.width
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * k, y: rect.minY + y * k) }
        return Path { path in
            path.move(to: at(25.75, 70))
            path.addCurve(to: at(48, 47), control1: at(25.75, 55.5), control2: at(33.5, 47.5))
            path.addLine(to: at(75, 47.5))
            path.addCurve(to: at(113, 31), control1: at(95, 46.5), control2: at(102.5, 38))
            path.addCurve(to: at(163, 17.5), control1: at(127.5, 21), control2: at(142.5, 17.5))
            path.addCurve(to: at(212.5, 31), control1: at(183.5, 17.5), control2: at(198, 21))
            path.addCurve(to: at(250.5, 47.5), control1: at(223, 38.5), control2: at(232.5, 46.5))
            path.addLine(to: at(281.5, 47))
            path.addCurve(to: at(303.75, 70), control1: at(296, 47.5), control2: at(303.75, 55.5))
            path.addLine(to: at(303.75, 275))
            path.addCurve(to: at(285, 291.5), control1: at(303.75, 286.5), control2: at(297, 291))
            path.addCurve(to: at(220, 309.5), control1: at(260, 293), control2: at(240, 304))
            path.addCurve(to: at(163, 314.75), control1: at(200, 314.5), control2: at(185, 314.75))
            path.addCurve(to: at(105, 307), control1: at(140, 314.75), control2: at(122.5, 313))
            path.addCurve(to: at(47.5, 291.75), control1: at(85, 299), control2: at(72.5, 292))
            path.addCurve(to: at(25.75, 275), control1: at(31.5, 291.5), control2: at(25.75, 286.5))
            path.closeSubpath()
            for x in [46.6, 269.2] as [CGFloat] {
                path.addRoundedRect(in: CGRect(origin: at(x, 44), size: CGSize(width: 13.6 * k, height: 26 * k)), cornerSize: CGSize(width: 3 * k, height: 3 * k))
            }
        }
    }
}

/// A picture painted on the sign. With its figure cut out, the head may step out over the carved frame.
struct InnSignArt: View {
    enum Source: Equatable {
        /// A picture the app ships, with the point it is about.
        case asset(String, focus: CGFloat)
        case card(String)

        var name: String { switch self { case .asset(let name, _): name; case .card(let name): name } }
    }

    let source: Source
    /// In a game a card may be a token, with a picture of its own.
    var played: ZoneCard? = nil
    /// The sign's box, 330 by 335 at the painting's own size.
    let zoom: CGFloat
    /// The whole board, or its upper part with room for words under it.
    var whole = false
    /// The head's way over the frame: its shift with the page and its strength while pages slide.
    var over: (_ figure: AnyView?) -> Void = { _ in }
    @State private var arrived: UIImage?
    @State private var figure: HeroFigure?

    private var box: CGSize { CGSize(width: InnRoom.sign.width * zoom, height: InnRoom.sign.height * zoom) }
    private var art: UIImage? {
        if case .asset(let name, _) = source { return UIImage(named: name) }
        return arrived
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let art {
                picture(art, art)
            } else if case .card(let name) = source {
                Group {
                    if let played {
                        NativeCardArtworkView(card: played, variant: .inspection, contentMode: .fill, artOnly: true, settled: { arrived = $0 }) { _, _ in Color.clear }
                    } else {
                        NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fill, artOnly: true, settled: { arrived = $0 }) { _, _ in Color.clear }
                    }
                }
                .frame(width: plain.width, height: plain.height).clipped().offset(x: plain.minX, y: plain.minY)
            }
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        .mask {
            // Under the words the picture sinks into the painted wood.
            if whole { Color.black } else {
                let foot = min(0.76, (art.map { place($0.size, figure: figure) } ?? plain).maxY / box.height)
                LinearGradient(stops: [.init(color: .black, location: foot - 0.26), .init(color: .black.opacity(0.55), location: foot - 0.11), .init(color: .clear, location: foot - 0.01)], startPoint: .top, endPoint: .bottom)
            }
        }
        .task(id: art.map(ObjectIdentifier.init)) {
            guard let art else { return }
            let made = await HeroFigure.of(art, name: source.name)
            guard !Task.isCancelled else { return }
            figure = made
            over(step(art, made))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    // MARK: Its place

    private var plain: CGRect { place(CGSize(width: 1.37, height: 1), figure: nil) }

    private func place(_ art: CGSize, figure: HeroFigure?) -> CGRect {
        let ratio = art.height > 0 ? art.width / art.height : 1.37
        // From just over the frame's ornament down.
        let top = 4 * zoom, least = CGSize(width: 306 * zoom, height: (whole ? 312 : 246) * zoom)
        let wide = max(least.width, least.height * ratio), tall = wide / ratio
        let focus: CGFloat = if let figure { figure.focus } else if case .asset(_, let focus) = source { focus } else { 0.5 }
        // Its figure in the middle, the board covered from side to side.
        let left = min(24 * zoom, max(305 * zoom - wide, 164 * zoom - wide * focus))
        // A figure that starts low comes up until its head meets the frame.
        var rise: CGFloat = 0
        if let mask = figure?.mask, let first = Self.head(mask) { rise = min(max(0, tall - (whole ? 312 : 220) * zoom), max(0, first * tall - 7 * zoom)) }
        return CGRect(x: left, y: top - rise, width: wide, height: tall)
    }

    /// The figure's highest row, as a share of the art.
    private static func head(_ mask: FigureFit.Mask) -> CGFloat? {
        (0..<mask.height).first { y in (0..<mask.width).reduce(0) { $0 + (mask[$1, y] ? 1 : 0) } > 2 }.map { CGFloat($0) / CGFloat(mask.height) }
    }

    private func picture(_ image: UIImage, _ art: UIImage) -> some View {
        let frame = place(art.size, figure: figure)
        return Image(uiImage: image).resizable().interpolation(.high).frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY)
    }

    /// The figure where it rises over the frame, when that is its head alone: a wing or a sword across the chains looks like a mistake,
    /// and so does a head the picture itself cuts off.
    private func step(_ art: UIImage, _ made: HeroFigure?) -> AnyView? {
        guard let made, let cut = made.figure, let mask = made.mask, let first = Self.head(mask), first > 0.012 else { return nil }
        let frame = place(art.size, figure: made)
        let rows = max(0, Int(-frame.minY / frame.height * CGFloat(mask.height)))...max(0, min(mask.height - 1, Int((46 * zoom - frame.minY) / frame.height * CGFloat(mask.height))))
        guard rows.lowerBound < rows.upperBound else { return nil }
        let filled = (0..<mask.width).filter { x in rows.contains { mask[x, $0] } }
        guard let left = filled.first, let right = filled.last else { return nil }
        func across(_ x: Int) -> CGFloat { (frame.minX + CGFloat(x) / CGFloat(mask.width) * frame.width) / zoom }
        guard across(left) > 74, across(right) < 254 else { return nil }
        return AnyView(
            Image(uiImage: cut).resizable().interpolation(.high).frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY)
                .frame(width: box.width, height: 76 * zoom, alignment: .topLeading).clipped()
                .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
                // It ends inside the board, where the same picture lies under it.
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.66), .init(color: .clear, location: 0.98)], startPoint: .top, endPoint: .bottom) }
                .frame(width: box.width, height: box.height, alignment: .top)
                .allowsHitTesting(false).accessibilityHidden(true))
    }
}

/// The commander pressed into the deck box in gold leaf: what is light in the art takes the gold, the hide shows through the rest.
/// With a cut-out only the figure is printed, else the whole picture. Made once for each art, off the main thread.
enum InnPrint {
    private final class Box { let value: UIImage; init(_ value: UIImage) { self.value = value } }
    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.countLimit = 4
        return cache
    }()

    /// The last print of this commander, for a page that opens again.
    static func kept(_ name: String) -> UIImage? { cache.object(forKey: name as NSString)?.value }

    static func of(_ art: UIImage, name: String) async -> UIImage? {
        let figure = await HeroFigure.of(art, name: name)
        guard let picture = art.cgImage else { return nil }
        let cut = figure?.figure?.cgImage, focus = figure?.focus ?? 0.5
        let made = await Task.detached(priority: .utility) { press(picture, cut: cut, focus: focus) }.value
        if let made { cache.setObject(Box(made), forKey: name as NSString) }
        return made
    }

    /// White where the gold goes, clear elsewhere, 98 by 84 at 3x.
    static func press(_ art: CGImage, cut: CGImage?, focus: CGFloat) -> UIImage? {
        let whole = CIImage(cgImage: art), size = whole.extent.size
        guard size.width > 0, size.height > 0 else { return nil }
        let wide = min(size.width, size.height * 98 / 84), tall = min(size.height, wide * 84 / 98)
        let window = CGRect(x: min(max(0, size.width * focus - wide / 2), size.width - wide), y: size.height - tall, width: wide, height: tall)
        let blur = whole.clampedToExtent().applyingGaussianBlur(sigma: size.width * 0.05).cropped(to: whole.extent)
        let grey = whole.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        let ground = blur.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        // What is lighter than its surroundings stands up and catches the gold.
        let mixed = grey.applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: 3.1, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 3.1, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: 3.1, w: 0)])
            .applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: ground.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: -1.25, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: -1.25, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: -1.25, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0)])])
            .applyingFilter("CIColorClamp")
        var leaf = mixed.applyingFilter("CIMaskToAlpha")
        if let cut {
            let figure = CIImage(cgImage: cut)
            leaf = leaf.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: figure])
        }
        let scale = 294 / wide
        let out = leaf.cropped(to: window).transformed(by: CGAffineTransform(translationX: -window.minX, y: -window.minY)).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return CIContext(options: [.cacheIntermediates: false]).createCGImage(out, from: CGRect(x: 0, y: 0, width: 294, height: (tall * scale).rounded(.down))).map { UIImage(cgImage: $0, scale: 3, orientation: .up) }
    }
}

/// The leather deck box, 163 points high at its full size, with your commander printed on its front.
struct InnDeckBox: View {
    let commander: String?
    let height: CGFloat
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var made: (name: String, print: UIImage)?

    private var k: CGFloat { height / 163 }
    private var print: UIImage? { commander.flatMap { made?.name == $0 ? made?.print : InnPrint.kept($0) } }

    var body: some View {
        // The painting has 11 points of air above the box and 7 below.
        Image("inn-box").resizable().frame(width: 146.67 * k, height: 180 * k)
            .overlay(alignment: .topLeading) {
                if let print {
                    LinearGradient(stops: [.init(color: Color(hex: 0xFFF7D8), location: 0), .init(color: Color(hex: 0xF6C868), location: 0.45), .init(color: Color(hex: 0xB8762A), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .mask { Image(uiImage: print).resizable().scaledToFill().frame(width: 90 * k, height: 78 * k).clipped() }
                        .mask { RoundedRectangle(cornerRadius: 14 * k).padding(4 * k).shadow(color: .black, radius: 4 * k) }
                        .frame(width: 90 * k, height: 78 * k).offset(x: 24.5 * k, y: 82 * k)
                        .transition(.opacity)
                }
            }
            .background(alignment: .bottom) {
                Ellipse().fill(RadialGradient(colors: [.black.opacity(0.75), .black.opacity(0)], center: .center, startRadius: 0, endRadius: 74 * k))
                    .frame(width: 160 * k, height: 160 * k).scaleEffect(y: 0.2).offset(x: 4 * k, y: 70 * k)
            }
            .background {
                if let commander {
                    NativeCardArtworkView(name: commander, variant: .inspection, contentMode: .fill, artOnly: true, settled: { arrived = $0 }) { _, _ in Color.clear }
                        .frame(width: 1, height: 1).clipped().opacity(0).id(commander)
                }
            }
            .task(id: arrived.map(ObjectIdentifier.init)) {
                guard let arrived, let commander, let print = await InnPrint.of(arrived, name: commander), !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { made = (commander, print) }
            }
            .frame(width: 146.67 * k, height: height, alignment: .center).offset(y: -2 * k)
            .accessibilityHidden(true)
    }
}
