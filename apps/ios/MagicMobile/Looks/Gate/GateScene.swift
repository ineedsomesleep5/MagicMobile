import SwiftUI
import UIKit

/// A picture for a large gate.
struct GatePicture {
    let name: String
    let art: UIImage
    /// Where its figure stands, and the figure alone.
    let hero: HeroFigure?
    var ratio: CGFloat { art.size.height > 0 ? art.size.width / art.size.height : 1.37 }
}

/// A card's picture for a large gate, loaded by the app's one route (the player's own choice of picture included), with its figure cut
/// out where the phone can do that. `content` gets nil until it is there.
struct GateArt<Content: View>: View {
    let name: String?
    var card: ZoneCard?
    var art: CardArtSelection = .active
    @ViewBuilder let content: (GatePicture?) -> Content
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var shown: GatePicture?

    var body: some View {
        content(shown?.name == name ? shown : nil)
            .background {
                if let name { loader(name).frame(width: 1, height: 1).clipped().opacity(0).id(name) }
            }
            .task(id: arrived.map(ObjectIdentifier.init)) {
                guard let art = arrived, let name else { return }
                let hero = await HeroFigure.of(art, name: name)
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { shown = GatePicture(name: name, art: art, hero: hero) }
            }
    }

    @ViewBuilder private func loader(_ name: String) -> some View {
        if let card {
            NativeCardArtworkView(card: card, variant: .inspection, contentMode: .fill, artOnly: true, settled: { arrived = $0 }) { _, _ in Color.clear }
        } else {
            NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fill, artOnly: true, art: art, settled: { arrived = $0 }) { _, _ in Color.clear }
        }
    }
}

/// What stands in an open gate: a picture in a disc, its edge dissolving in light, cut by the floor.
struct GateOpening: View {
    let picture: GatePicture?
    let radius: CGFloat
    /// From the disc's middle down to the floor.
    let floor: CGFloat
    var glow = Color(hex: 0xA9DCFF)

    var body: some View {
        ZStack(alignment: .top) {
            if let picture {
                let tall = max(radius * 2.04, radius * 2 / picture.ratio), wide = tall * picture.ratio, focus = picture.hero?.focus ?? 0.5
                Image(uiImage: picture.art).resizable().interpolation(.high).frame(width: wide, height: tall)
                    .offset(x: min(0, max(2 * radius - wide, radius - wide * focus)))
                    .frame(width: 2 * radius, height: 2 * radius, alignment: .topLeading)
                    .transition(.opacity)
                RadialGradient(stops: [.init(color: glow.opacity(0), location: 0.8), .init(color: glow.opacity(0.45), location: 0.94), .init(color: .white.opacity(0.9), location: 1)],
                               center: .center, startRadius: 0, endRadius: radius)
                LinearGradient(stops: [.init(color: glow.opacity(0), location: 0), .init(color: .white.opacity(0.9), location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: radius * 0.42).offset(y: radius + floor - radius * 0.42)
            }
        }
        .frame(width: 2 * radius, height: 2 * radius, alignment: .top)
        .clipShape(Circle())
        .frame(height: radius + floor, alignment: .top)
        .clipped()
    }
}

/// The small stone gate with working doors: they stand apart by how far you have come. It is 396 by 340 in its picture.
struct GateDoors: View {
    /// 0 is shut, 1 is wide open.
    let share: CGFloat
    let width: CGFloat

    private var unit: CGFloat { width / 396 }
    private var radius: CGFloat { 129 * unit }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(hex: 0xFFFDF0), Color(hex: 0xFFE79A)], center: .center, startRadius: radius * 0.3, endRadius: radius))
                HStack(spacing: 2 * radius * share) {
                    Image("gate-leaf-left").resizable().frame(width: radius, height: 2 * radius)
                    Image("gate-leaf-right").resizable().frame(width: radius, height: 2 * radius)
                }
                .fixedSize()
            }
            .frame(width: 2 * radius, height: 2 * radius).clipShape(Circle())
            .position(x: 198 * unit, y: 211 * unit)
            Image("gate-ring-yours").resizable().interpolation(.high).frame(width: width, height: 340 * unit)
        }
        .frame(width: width, height: 340 * unit)
        .clipped()
        .accessibilityHidden(true)
    }
}
