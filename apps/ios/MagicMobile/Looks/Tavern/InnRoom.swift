import SwiftUI
import UIKit

/// The inn itself: the hearth, the rainy window, and the sign on its two hooks. Drawn on 390 by 844; `lift` hides that much of the
/// beam behind the status bar where a phone is short. The fire, its light on the stones and the candles on the far table are alive
/// (Inn3D.swift); the painting under them is a cold hearth and a bare table.
struct InnRoom: View {
    let width: CGFloat
    var lift: CGFloat = 0
    /// The fire burns; after a defeat it is out.
    var lit = true

    static func zoom(_ width: CGFloat) -> CGFloat { width / 390 }
    /// The sign's box in the painting.
    static let sign = CGRect(x: 30, y: 85, width: 330, height: 335)

    var body: some View {
        let zoom = Self.zoom(width)
        ZStack(alignment: .topLeading) {
            Image("inn-room").resizable().frame(width: width, height: width * 844 / 390)
            if lit {
                Inn3DGlow(.hearth, picture: Inn3DLight.hearth).frame(width: 156.67 * zoom, height: 156.67 * zoom).offset(y: 333.33 * zoom).blendMode(.plusLighter)
                Inn3D(.hearth, zoom: zoom).offset(x: 14 * zoom, y: 384 * zoom)
                ForEach([CGPoint(x: 228, y: 449.5), CGPoint(x: 286.2, y: 452.5)], id: \.x) { spot in
                    Inn3DGlow(.pair, picture: Inn3DLight.halo, strength: 0.62).frame(width: 74 * zoom, height: 17 * zoom).offset(x: (spot.x - 37) * zoom, y: (spot.y - 8) * zoom).blendMode(.plusLighter)
                }
                Inn3D(.pair, zoom: zoom).offset(x: 215.6 * zoom, y: 418.3 * zoom)
            }
        }
        .frame(width: width, height: width * 844 / 390, alignment: .topLeading)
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
        let head = figure?.head ?? ArtFocus.head(self.art)
        let focus: CGFloat = if let head { head.x } else if case .asset(_, let focus) = source { focus } else { 0.5 }
        // Its head in the middle, where the frame is highest, a little closer when it sits at the side; the board covered from side to side.
        let full = max(least.width, least.height * ratio)
        let wide = full * FigureFit.nearer(focus, art: full, left: 24 * zoom, right: 305 * zoom, middle: 164 * zoom, closer: 1.4), tall = wide / ratio
        let left = min(24 * zoom, max(305 * zoom - wide, 164 * zoom - wide * focus))
        // A figure that starts low comes up until its head meets the frame.
        var rise: CGFloat = 0
        if let mask = figure?.mask, let first = Self.head(mask) { rise = min(max(0, tall - (whole ? 312 : 220) * zoom), max(0, first * tall - (whole ? 22 : 7) * zoom)) }
        else if let head { rise = min(max(0, tall - least.height), max(0, head.y * tall - 84 * zoom)) }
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
