import SwiftUI
import UIKit

/// A player: their commander in an arched brass frame (theirs pewter), the figure stepping out over its upper edge, the life on a
/// glowing drop of red below (theirs teal).
struct InnPortrait: View {
    let model: LookPortraitModel
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var art: UIImage?
    @State private var cutout: FigureCutout?

    private var commander: String? { model.player.commanders?.compactMap(\.name).first { !$0.isEmpty } }
    private var side: CGFloat { model.diameter }
    /// Drawn 56 wide.
    private var unit: CGFloat { side / 56 }
    private var rim: CGFloat { 3 * unit }
    private func arch(_ out: CGFloat = 0) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 15 * unit + out, bottomLeadingRadius: 10 * unit + out, bottomTrailingRadius: 10 * unit + out,
                               topTrailingRadius: 15 * unit + out, style: .continuous)
    }

    var body: some View {
        ZStack {
            light
            frame
            picture
            if let figure = cutout?.figure, !model.out { free(figure) }
        }
        .frame(width: side, height: side)
        .overlay(alignment: .bottom) { life.offset(y: 8 * unit) }
        .overlay { if model.commanderReady, !model.out { crown } }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: model.active)
        .task(id: art.map(ObjectIdentifier.init)) { await cut() }
        .accessibilityHidden(true)
    }

    private func cut() async {
        guard let art, let commander else { cutout = nil; return }
        let made = await FigureCutout.of(art, name: commander)
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { cutout = made }
    }

    // MARK: Frame and light

    private var metal: [UInt32] { model.viewer ? [0xFFE09A, 0xC98A34, 0x7A4716] : [0xD8E6E0, 0x7E8A80, 0x3E4640] }
    private var frame: some View {
        arch(rim).fill(LinearGradient(colors: metal.map { Color(hex: $0) }, startPoint: model.viewer ? .topLeading : .topTrailing, endPoint: model.viewer ? .bottomTrailing : .bottomLeading))
            .padding(-rim)
            .background { arch(rim + 1).fill(edge ?? InnStyle.outline).padding(-rim - (edge == nil ? 1 : 3)) }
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
        } else { .black.opacity(0.55) }
        return Circle().fill(RadialGradient(stops: [.init(color: color, location: 0.68), .init(color: color.opacity(0.35), location: 0.82), .init(color: color.opacity(0), location: 1)],
                                            center: .center, startRadius: 0, endRadius: side * 0.86))
            .frame(width: side * 1.72, height: side * 1.72)
    }

    // MARK: The picture

    private var picture: some View {
        ZStack {
            Color(hex: InnStyle.outlineInk)
            if let commander {
                NativeCardArtworkView(name: commander, variant: .inspection, contentMode: .fill, artOnly: true, settled: { art = $0 }) { _, _ in initial }
                    .frame(width: side, height: side)
            } else {
                initial
            }
            // The same square of the art the figure was cut from, so the two join without a seam.
            if let round = cutout?.round { Image(uiImage: round).resizable().interpolation(.high) }
        }
        .frame(width: side, height: side)
        .clipShape(arch())
        .overlay(arch().strokeBorder(InnStyle.outline, lineWidth: 1))
        .saturation(model.out ? 0 : 1)
        .opacity(model.out ? 0.5 : 1)
    }

    private func free(_ figure: UIImage) -> some View {
        let radius = side / 2, height = radius * (FigureCutout.reachTop + 1)
        return Image(uiImage: figure).resizable().interpolation(.high)
            .frame(width: side * FigureCutout.reachSide, height: height)
            .offset(y: radius - height / 2)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    private var initial: some View {
        Text(String(model.name.prefix(1)).uppercased())
            .font(InnStyle.font(.title, side * 0.46)).foregroundStyle(InnStyle.second)
            .padding(.bottom, side * 0.24)
    }

    // MARK: Life

    private var life: some View {
        let text = model.out ? String(localized: "Out") : "\(model.life)"
        let drop: [UInt32] = model.out ? [0x6E665C, 0x3E3831, 0x1E1A16] : model.viewer ? [0xF2592A, 0xB0240E, 0x6A0F06] : [0x3FB7BE, 0x15707C, 0x0A3E48]
        let low = model.low && !model.out
        return Capsule().fill(RadialGradient(colors: drop.map { Color(hex: $0) }, center: UnitPoint(x: model.viewer ? 0.35 : 0.65, y: 0.2), startRadius: 0, endRadius: 50 * unit))
            .overlay(Capsule().strokeBorder(Color(hex: low ? 0xFFD23C : model.viewer ? 0xE9B352 : 0xB9C6BE), lineWidth: 2 * unit))
            .background { Capsule().fill(low ? Color(hex: 0xFF4A1E) : InnStyle.outline).padding(low ? -2.5 : -1.2) }
            .overlay { InnInk(text, color: low ? 0xFFE27A : InnStyle.numberInk, size: InnInk.fitting(text, size: (model.out ? 19 : 27) * unit, room: 54 * unit)) }
            .frame(width: 62 * unit, height: 31 * unit)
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
