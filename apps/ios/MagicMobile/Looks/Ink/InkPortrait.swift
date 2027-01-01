import SwiftUI

/// A player in Ink: their commander in a slashed panel, the life total on a plate of the side's colour over its foot.
struct InkPortrait: View {
    let model: LookPortraitModel
    @Environment(\.inkTint) private var deck
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var art: UIImage?
    @State private var cutout: FigureCutout?
    @State private var figure: InkFigure?

    fileprivate static let aspect: CGFloat = 96.0 / 52
    private var size: CGFloat { model.diameter }
    private var panel: CGSize { CGSize(width: size * 1.5, height: size * 1.5 / Self.aspect) }
    private var side: UInt32 { model.viewer ? InkStyle.accent(deck) : InkStyle.cold }
    private var edge: UInt32 {
        switch model.mark {
        case .none: side
        case .attackable: InkStyle.destroy
        case .target: InkStyle.bone
        }
    }
    private var commander: String? { model.player.commanders?.compactMap(\.name).first { !$0.isEmpty } }

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
            ZStack {
                InkHalo(color: InkStyle.ink, blur: 4).opacity(0.7).offset(x: 4, y: 5)
                if model.mark != .none { InkHalo(color: edge, blur: 6) }
                InkPanel().fill(Color(hex: edge))
                InkPanel(inset: border).fill(Color(hex: InkStyle.ink))
                picture.clipShape(InkPanel(inset: border + 1))
                if let figure { steps(figure) }
            }
            .frame(width: panel.width, height: panel.height)
            .saturation(model.out ? 0 : 1)
            .opacity(model.out ? 0.6 : 1)
            life.offset(y: size * 0.68)
            if model.commanderReady {
                InkMark(kind: .crown, color: side, width: size * 0.42).offset(x: panel.width * 0.42, y: -size * 0.16)
            }
        }
        .frame(width: size, height: size)
        .task(id: art.map(ObjectIdentifier.init)) { await cut() }
        .accessibilityHidden(true)
    }

    /// A figure that steps out is drawn this much larger than the helper fits it, from its highest point down: the head is what one sees.
    static let closer: CGFloat = 1.3
    /// How far the helper's figure reaches over the panel's upper edge; its picture ends with the panel's foot.
    private var over: CGFloat { panel.height * FigureFit.Shape.panel(aspect: Self.aspect).top / 2 }
    private var border: CGFloat { model.active || model.mark != .none ? 4 : 3 }

    // MARK: The picture

    private func cut() async {
        guard let art, let commander else { cutout = nil; figure = nil; return }
        let made = await FigureCutout.of(art, name: commander, shape: .panel(aspect: Self.aspect))
        var edged: InkFigure?
        if let cut = made?.figure { edged = await InkFigure.edged(cut) }
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { cutout = made; figure = edged }
    }

    /// Head and shoulders: the upper middle of the art, closer than the card shows it.
    private var picture: some View {
        ZStack {
            Color(hex: InkStyle.ink)
            if let commander {
                ArtWindow(focus: 0.2) {
                    NativeCardArtworkView(name: commander, variant: .inspection, contentMode: .fill, artOnly: true, settled: { art = $0 }) { _, _ in initial }
                }
                .scaleEffect(1.3, anchor: UnitPoint(x: 0.5, y: 0.15))
            } else {
                initial
            }
            if let round = cutout?.round {
                Image(uiImage: round).resizable().interpolation(.high).scaleEffect(figure == nil ? 1 : Self.closer, anchor: UnitPoint(x: 0.5, y: -over / panel.height))
            }
        }
        .frame(width: panel.width, height: panel.height)
    }

    /// Over the panel's upper edge the figure is free and has an ink edge; the panel's sides and foot still hold it.
    private func steps(_ figure: InkFigure) -> some View {
        let tall = panel.height + over
        func layer(_ image: UIImage) -> some View {
            Image(uiImage: image).resizable().interpolation(.high).frame(width: panel.width, height: tall)
                .scaleEffect(Self.closer, anchor: .top).offset(y: -over / 2)
                .frame(width: panel.width, height: panel.height)
        }
        return ZStack {
            layer(figure.edge).clipShape(InkOver(reach: over + 4, whole: false))
            layer(figure.picture).clipShape(InkOver(reach: over + 4, whole: true, inset: border + 1))
        }
        .frame(width: panel.width, height: panel.height)
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    private var initial: some View {
        Text(verbatim: String(model.name.prefix(1)).uppercased())
            .font(InkStyle.font(.display, size * 0.36))
            .foregroundStyle(Color(hex: InkStyle.bone))
            // Over the life.
            .padding(.bottom, size * 0.24)
    }

    private var life: some View {
        let ink = Color(hex: InkStyle.ink), fill = model.out ? 0x98A1AB : model.low ? InkStyle.destroy : side
        return Text(verbatim: model.out ? String(localized: "Out") : "\(model.life)")
            .font(InkStyle.font(.display, size * 0.48))
            .foregroundStyle(ink)
            .lineLimit(1).minimumScaleFactor(0.5)
            .contentTransition(.numericText(value: Double(model.life)))
            .animation(.easeOut(duration: 0.3), value: model.life)
            .frame(width: size * 0.76).fixedSize(horizontal: false, vertical: true)
            .frame(width: size * 0.9, height: size * 0.46)
            .background(InkSlab(cut: 6, rise: 2).fill(Color(hex: fill)))
            .rotationEffect(.degrees(-3))
    }
}

/// A figure and the same figure in ink, a little larger, to stand behind it. Made once for each picture.
struct InkFigure: Sendable {
    let picture: UIImage, edge: UIImage

    static func edged(_ figure: UIImage) async -> InkFigure {
        await Task.detached(priority: .userInitiated) { draw(figure) }.value
    }

    static func draw(_ cut: UIImage) -> InkFigure {
        let figure = alone(cut)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let whole = CGRect(origin: .zero, size: figure.size), line = figure.size.width * 0.011
        let edge = UIGraphicsImageRenderer(size: figure.size, format: format).image { context in
            for step in 0..<16 {
                let angle = CGFloat(step) * .pi / 8
                figure.draw(in: whole.offsetBy(dx: cos(angle) * line, dy: sin(angle) * line))
            }
            UIColor(Color(hex: InkStyle.ink)).setFill()
            context.fill(whole, blendMode: .sourceIn)
        }
        return InkFigure(picture: figure, edge: edge)
    }

    /// Over the panel's edge stands one figure: the piece in the middle. Whoever else the cut holds (a follower, a raised arm of the
    /// crowd) stays in the panel's picture, or scraps of them would hang over its corners.
    private static func alone(_ cut: UIImage) -> UIImage {
        guard let image = cut.cgImage else { return cut }
        let wide = image.width, tall = image.height, count = wide * tall
        guard wide > 8, tall > 8,
              let context = CGContext(data: nil, width: wide, height: tall, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return cut }
        context.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: tall))
        guard let bytes = context.data?.bindMemory(to: UInt8.self, capacity: count * 4) else { return cut }
        // The panel's slanted edge and its border in this picture, as `InkPortrait` lays it over the panel.
        let w = CGFloat(wide), k = w / 96, top = CGFloat(tall) - w / InkPortrait.aspect, closer = InkPortrait.closer
        func over(_ x: Int, _ y: Int) -> Bool {
            let across = (CGFloat(x) - w / 2) * closer + w / 2
            return CGFloat(y) * closer < top + 5 * k * (1 - (across - 8 * k) / (w - 8 * k)) + 6 * k
        }
        var piece = [Int32](repeating: 0, count: count), stack: [Int] = [], best: (piece: Int32, weight: CGFloat) = (0, 0), next: Int32 = 0
        for start in 0..<count where piece[start] == 0 && bytes[start * 4 + 3] > 100 && over(start % wide, start / wide) {
            next += 1
            var weight: CGFloat = 0
            piece[start] = next
            stack.append(start)
            while let at = stack.popLast() {
                let x = at % wide, y = at / wide
                weight += max(0, 1 - abs(CGFloat(x) - w / 2) / (w * 0.3))
                for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where nx >= 0 && ny >= 0 && nx < wide && ny < tall {
                    let to = ny * wide + nx
                    if piece[to] == 0, bytes[to * 4 + 3] > 100, over(nx, ny) { piece[to] = next; stack.append(to) }
                }
            }
            if weight > best.weight { best = (next, weight) }
        }
        guard best.piece > 0 else { return cut }
        // The soft pixels round the piece belong to it.
        for y in 0..<tall {
            for x in 0..<wide where over(x, y) && piece[y * wide + x] != best.piece && bytes[(y * wide + x) * 4 + 3] > 0 {
                let near = piece[y * wide + x] == 0 && (max(0, y - 2)...min(tall - 1, y + 2)).contains { row in
                    (max(0, x - 2)...min(wide - 1, x + 2)).contains { piece[row * wide + $0] == best.piece }
                }
                if !near { for part in 0..<4 { bytes[(y * wide + x) * 4 + part] = 0 } }
            }
        }
        return context.makeImage().map { UIImage(cgImage: $0) } ?? cut
    }
}

/// The room over the panel's slanted upper edge; `whole` takes the panel's own inside with it.
private struct InkOver: Shape {
    let reach: CGFloat
    let whole: Bool
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let k = rect.width / 96, left = rect.minX + 8 * k, edge = whole ? inset + 0.5 : 0
        // The edge carried on past both sides of the panel: a wing or a raised arm may reach over them.
        let past = rect.width * 0.16, rise = 5 * k / (rect.width - 8 * k)
        var path = Path { path in
            path.addLines([CGPoint(x: rect.minX - past, y: rect.minY - reach), CGPoint(x: rect.maxX + past, y: rect.minY - reach),
                           CGPoint(x: rect.maxX + past, y: rect.minY + edge - past * rise), CGPoint(x: rect.maxX, y: rect.minY + edge),
                           CGPoint(x: left, y: rect.minY + 5 * k + edge), CGPoint(x: rect.minX - past, y: rect.minY + 5 * k + edge + (past + 8 * k) * rise)])
            path.closeSubpath()
        }
        if whole { path.addPath(InkPanel(inset: inset).path(in: rect)) }
        return path
    }
}

/// The portrait's panel, cut on both sides: (8,5) (w,0) (w-9,h-5) (0,h) on a panel 96 wide.
private struct InkPanel: Shape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let k = rect.width / 96, i = inset
        return Path { path in
            path.addLines([CGPoint(x: rect.minX + 8 * k + i, y: rect.minY + 5 * k + i), CGPoint(x: rect.maxX - i * 1.2, y: rect.minY + i),
                           CGPoint(x: rect.maxX - 9 * k - i, y: rect.maxY - 5 * k - i), CGPoint(x: rect.minX + i * 1.2, y: rect.maxY - i)])
            path.closeSubpath()
        }
    }
}
