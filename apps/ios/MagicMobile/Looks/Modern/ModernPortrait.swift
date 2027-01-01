import SwiftUI
import UIKit

/// A player in Modern: their commander's art in a thin ring the figure steps out of, the life standing on its chest.
struct ModernPortrait: View {
    let model: LookPortraitModel
    @Environment(\.modernDeck) private var deck
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var art: UIImage?
    @State private var cutout: FigureCutout?

    private var commander: String? { model.player.commanders?.compactMap(\.name).first { !$0.isEmpty } }
    private var diameter: CGFloat { model.diameter }

    var body: some View {
        picture
            // Around the picture, never beside it in a stack: a stack grows to the light's size, and the ring grew with it.
            .background { light }
            .overlay { ring }
            .overlay { if let figure = cutout?.figure, !model.out { free(figure) } }
            .overlay(alignment: .bottom) { life }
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
            LinearGradient(colors: [Color(hex: 0x2A313F), Color(hex: 0x12161E)], startPoint: .top, endPoint: .bottom)
            if let commander {
                NativeCardArtworkView(name: commander, variant: .inspection, contentMode: .fill, artOnly: true, settled: { art = $0 }) { _, _ in initial }
                    .frame(width: diameter, height: diameter)
            } else {
                initial
            }
            if let round = cutout?.round { Image(uiImage: round).resizable().interpolation(.high) }
            chest
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .saturation(model.out ? 0 : 1)
        .opacity(model.out ? 0.5 : 1)
    }

    /// The shade the life stands on.
    private var chest: some View {
        LinearGradient(stops: [.init(color: Color(hex: 0x040508, opacity: 0), location: 0.55), .init(color: Color(hex: 0x040508, opacity: 0.8), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }

    private func free(_ figure: UIImage) -> some View {
        let radius = diameter / 2, height = radius * (FigureCutout.reachTop + 1)
        return Image(uiImage: figure).resizable().interpolation(.high)
            .frame(width: diameter * FigureCutout.reachSide, height: height)
            // The ring's part of it keeps the shade under the life.
            .overlay(alignment: .bottom) { chest.frame(width: diameter, height: diameter).clipShape(Circle()) }
            .offset(y: radius - height / 2)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    private var initial: some View {
        Text(String(model.name.prefix(1)).uppercased())
            .font(ModernStyle.font(.serif(.bold), size: diameter * 0.4)).foregroundStyle(ModernStyle.accentFill(0xF2DCAE))
            .padding(.bottom, diameter * 0.36)
    }

    // MARK: Ring and light

    private var edge: (color: Color, width: CGFloat) {
        switch model.mark {
        case .attackable: (Color(hex: 0xFF6A2B), 2.5)
        case .target: (ModernStyle.target, 2.5)
        case .none: model.active ? (Color(hex: ModernStyle.accent(model.viewer ? deck : .blue)), 1.5) : (Color(hex: 0xD2DEF5, opacity: 0.6), 1)
        }
    }
    private var ring: some View { Circle().strokeBorder(edge.color, lineWidth: edge.width).frame(width: diameter + 2 * edge.width, height: diameter + 2 * edge.width) }

    @ViewBuilder private var light: some View {
        if model.mark != .none {
            halo(edge.color.opacity(0.75))
        } else if model.active, !model.out {
            halo((model.viewer ? ModernStyle.glow(deck) : Color(hex: 0x7C97F0)).opacity(0.85))
        } else {
            halo(.black.opacity(0.36))
        }
    }
    private func halo(_ color: Color) -> some View {
        Circle().fill(RadialGradient(stops: [.init(color: color, location: 0.66), .init(color: color.opacity(0.35), location: 0.8), .init(color: color.opacity(0), location: 1)],
                                     center: .center, startRadius: 0, endRadius: diameter * 0.75))
            .frame(width: diameter * 1.5, height: diameter * 1.5)
    }

    // MARK: Life

    private var life: some View {
        let text = model.out ? String(localized: "Out") : "\(model.life)"
        let size = diameter * (model.out ? 0.38 : model.viewer ? 0.567 : 0.62)
        return ModernInk([.init(text: text, color: model.out ? 0xC9C3B8 : model.low ? ModernStyle.danger : ModernStyle.numberInk)],
                         size: ModernInk.fitting(text, size: size, room: diameter * 1.15), outline: 1.25)
            .fixedSize()
            .offset(y: diameter * 0.04)
    }

    private var crown: some View {
        ModernCrown(size: diameter * 0.34)
            .background(Circle().fill(Color(hex: 0x12161D)).overlay(Circle().strokeBorder(ModernStyle.gold, lineWidth: 1)).padding(-diameter * 0.06))
            .offset(x: diameter * 0.52, y: diameter * 0.16)
    }
}
