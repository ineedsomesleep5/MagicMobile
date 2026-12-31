import SwiftUI
import UIKit

/// A player in Observatory: their commander steps out of an engraved dial. Round the glass stand forty marks, lit as far as the
/// player still lives; the number stands at its foot.
struct ObservatoryPortrait: View {
    let model: LookPortraitModel
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var art: UIImage?
    @State private var cutout: FigureCutout?

    private var commander: String? { model.player.commanders?.compactMap(\.name).first { !$0.isEmpty } }
    /// The dial hangs over the frame on every side; the board's clock and voice rings then run in its dark inner rim.
    private var dial: CGFloat { model.diameter * 1.4 }
    private var glass: CGFloat { dial * 0.58 }
    private var well: CGFloat { dial * 0.722 }

    var body: some View {
        ZStack {
            light
            Image("observatory-dial").resizable().interpolation(.high).frame(width: dial, height: dial)
            ring
            Circle().fill(RadialGradient(colors: [Color(hex: model.viewer ? 0x7A5A3A : 0x2C4F9E), Color(hex: ObservatoryStyle.night)], center: UnitPoint(x: 0.5, y: 0.34),
                                         startRadius: 0, endRadius: well * 0.6))
                .frame(width: well, height: well)
            marks
            picture
            if let figure = cutout?.figure, !model.out { free(figure) }
        }
        .frame(width: model.diameter, height: model.diameter)
        .overlay { life }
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

    // MARK: The picture

    private var picture: some View {
        ZStack {
            if let commander {
                NativeCardArtworkView(name: commander, variant: .inspection, contentMode: .fill, artOnly: true, settled: { art = $0 }) { _, _ in initial }
                    .frame(width: glass, height: glass)
            } else {
                initial
            }
            if let round = cutout?.round { Image(uiImage: round).resizable().interpolation(.high) }
            chest
        }
        .frame(width: glass, height: glass)
        .clipShape(Circle())
        .saturation(model.out ? 0 : 1)
        .opacity(model.out ? 0.5 : 1)
    }

    /// The shade the life stands on.
    private var chest: some View {
        LinearGradient(stops: [.init(color: Color(hex: 0x040820, opacity: 0), location: 0.6), .init(color: Color(hex: 0x040820, opacity: 0.7), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }

    private func free(_ figure: UIImage) -> some View {
        let radius = glass / 2, height = radius * (FigureCutout.reachTop + 1)
        return Image(uiImage: figure).resizable().interpolation(.high)
            .frame(width: glass * FigureCutout.reachSide, height: height)
            // The glass's part of it keeps the shade under the life.
            .overlay(alignment: .bottom) { chest.frame(width: glass, height: glass).clipShape(Circle()) }
            .offset(y: radius - height / 2)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    private var initial: some View {
        Text(String(model.name.prefix(1)).uppercased())
            .font(ObservatoryStyle.font(.title, size: glass * 0.56)).foregroundStyle(ObservatoryStyle.title)
            .padding(.bottom, glass * 0.16)
    }

    // MARK: The dial

    private var marks: some View {
        ZStack {
            ObservatoryMarks(from: 0, to: 40).stroke(Color(hex: 0x33426F), lineWidth: dial * 0.024)
            ObservatoryMarks(from: 0, to: model.out ? 0 : min(40, max(0, model.life)))
                .stroke(Color(hex: model.low ? ObservatoryStyle.loss : model.viewer ? 0xFFD98A : 0xA8D0FF), lineWidth: dial * 0.024)
        }
        .frame(width: dial * 0.7, height: dial * 0.7)
    }

    private var edge: Color? {
        switch model.mark {
        case .attackable: Color(hex: 0xFF6B4A)
        case .target: .white
        case .none: model.active && !model.out ? Color(hex: model.viewer ? 0xFFD98A : 0xA9CCFF) : nil
        }
    }
    @ViewBuilder private var ring: some View {
        if let edge { Circle().strokeBorder(edge, lineWidth: model.mark == .none ? 1.2 : 2.5).frame(width: dial + 3, height: dial + 3) }
    }

    private var light: some View {
        let color = edge ?? Color(hex: 0x020516), strength = edge == nil ? 0.7 : 0.8
        return Circle().fill(RadialGradient(stops: [.init(color: color.opacity(strength), location: 0.74), .init(color: color.opacity(strength * 0.35), location: 0.86),
                                                    .init(color: color.opacity(0), location: 1)], center: .center, startRadius: 0, endRadius: dial * 0.66))
            .frame(width: dial * 1.32, height: dial * 1.32)
            .offset(y: edge == nil ? 3 : 0)
    }

    // MARK: Life

    private var life: some View {
        let text = model.out ? String(localized: "Out") : "\(model.life)"
        let size = ObservatoryInk.fitting(text, size: dial * (model.out ? 0.26 : 0.4), room: dial * 0.86)
        return ObservatoryInk(text, color: model.out ? 0xC3CDF0 : model.low ? ObservatoryStyle.loss : model.viewer ? 0xFFF0CB : 0xEAF3FF, size: size, outline: 1.75)
            .fixedSize()
            .offset(y: dial * 0.39)
    }

    private var crown: some View {
        ObservatoryCrown(width: dial * 0.27)
            .padding(dial * 0.06)
            .background(Circle().fill(Color(hex: ObservatoryStyle.night)).overlay(Circle().strokeBorder(ObservatoryStyle.brassBright, lineWidth: 1)))
            .offset(x: dial * 0.46, y: dial * 0.1)
    }
}

/// The marks round the glass, from the top, clockwise.
private struct ObservatoryMarks: Shape {
    let from: Int, to: Int

    func path(in rect: CGRect) -> Path {
        let outer = rect.width / 2, inner = outer * 0.87
        return Path { path in
            for index in from..<max(from, to) {
                let angle = (-90 + (CGFloat(index) + 0.5) * 9) * .pi / 180
                path.move(to: CGPoint(x: rect.midX + inner * cos(angle), y: rect.midY + inner * sin(angle)))
                path.addLine(to: CGPoint(x: rect.midX + outer * cos(angle), y: rect.midY + outer * sin(angle)))
            }
        }
    }
}
