import SwiftUI
import UIKit

/// A player in Arcana: their commander in a foil ring, stepping out of it, with the life in front of the chest. The embroidered sun
/// behind yours and the moon behind theirs belong to the table.
struct ArcanaPortrait: View {
    let model: LookPortraitModel
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var art: UIImage?
    @State private var cutout: FigureCutout?

    private var commander: String? { model.player.commanders?.compactMap(\.name).first { !$0.isEmpty } }
    private var diameter: CGFloat { model.diameter }

    var body: some View {
        ZStack {
            light
            ring
            picture
            if let figure = cutout?.figure, !model.out { free(figure) }
        }
        .frame(width: diameter, height: diameter)
        .overlay(alignment: .bottom) { life }
        .overlay { if model.commanderReady, !model.out { ArcanaEmblem(kind: .sunCoin, size: diameter * 0.42).offset(x: diameter * 0.55, y: diameter * 0.14) } }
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
            RadialGradient(colors: [Color(hex: model.viewer ? 0x5A6FB8 : 0x7288C8), Color(hex: model.viewer ? 0x1B2A66 : 0x1C2A60)], center: UnitPoint(x: 0.5, y: 0.3),
                           startRadius: 0, endRadius: diameter * 0.7)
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
        LinearGradient(stops: [.init(color: Color(hex: ArcanaStyle.night, opacity: 0), location: 0.5), .init(color: Color(hex: ArcanaStyle.night, opacity: 0.6), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }

    private func free(_ figure: UIImage) -> some View {
        let radius = diameter / 2, height = radius * (FigureCutout.reachTop + 1)
        return Image(uiImage: figure).resizable().interpolation(.high)
            .frame(width: diameter * FigureCutout.reachSide, height: height)
            .overlay(alignment: .bottom) { chest.frame(width: diameter, height: diameter).clipShape(Circle()) }
            .offset(y: radius - height / 2)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    private var initial: some View {
        ArcanaStyle.words(String(model.name.prefix(1)).uppercased(), .title, diameter * 0.44)
            .foregroundStyle(Color(hex: ArcanaStyle.cloth)).padding(.bottom, diameter * 0.2)
    }

    // MARK: Ring and light

    private var marked: UInt32? {
        switch model.mark {
        case .none: nil
        case .attackable: ArcanaStyle.chosen
        case .target: ArcanaStyle.ivory
        }
    }

    /// Foil, and round it the colour of what you may do to this player.
    private var ring: some View {
        ZStack {
            if let marked { Circle().fill(Color(hex: marked)).frame(width: diameter + 9, height: diameter + 9) }
            Image(uiImage: ArcanaArt.disc((diameter + 4).rounded(), scale: scale)).resizable().frame(width: diameter + 4, height: diameter + 4).saturation(model.out ? 0 : 1)
        }
    }

    private var light: some View {
        let color = marked.map { Color(hex: $0, opacity: 0.8) }
            ?? (model.active && !model.out ? Color(hex: model.viewer ? 0xFFC860 : 0xA9C4FF, opacity: 0.8) : Color(hex: ArcanaStyle.shade, opacity: 0.6))
        return Circle().fill(RadialGradient(stops: [.init(color: color, location: 0.66), .init(color: color.opacity(0.35), location: 0.8), .init(color: color.opacity(0), location: 1)],
                                            center: .center, startRadius: 0, endRadius: diameter * 0.75))
            .frame(width: diameter * 1.5, height: diameter * 1.5)
    }

    // MARK: Life

    private var life: some View {
        let text = model.out ? String(localized: "Out") : "\(model.life)"
        let size = diameter * (model.out ? 0.38 : model.viewer ? 0.617 : 0.66)
        let color: UInt32 = model.out ? 0xB9C2DC : model.low ? ArcanaStyle.hurt : model.viewer ? ArcanaStyle.sunlight : ArcanaStyle.moonlight
        return ArcanaWords(runs: [.init(text: text, color: color)], face: .number, size: ArcanaArt.fitting(text, .number, size, room: diameter * 1.25), outline: 5)
            .fixedSize()
            // Theirs ends above the ring's foot: on a full board their lands and the edges of a pile begin right under it.
            .offset(y: diameter * (model.viewer ? 0.06 : -0.04))
    }
}
