import SwiftUI
import UIKit

/// A picture for a large gate.
struct GatePicture {
    let name: String
    let art: UIImage
    /// Where its figure stands, and the figure alone.
    let hero: HeroFigure?
    var ratio: CGFloat { art.size.height > 0 ? art.size.width / art.size.height : 1.37 }
    var head: CGPoint? { hero?.head ?? ArtFocus.head(art) }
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
        // Whatever hangs on a view that draws nothing never runs: the niche is empty until its picture is there, and its loader was too.
        ZStack { content(shown?.name == name ? shown : nil) }
            .background {
                if let name { loader(name).frame(width: 1, height: 1).clipped().opacity(0).id(name) }
            }
            .task(id: arrived.map(ObjectIdentifier.init)) {
                guard let art = arrived, let name else { return }
                // The art never waits for its figure: finding one takes a phone a second or two the first time after a start.
                await Patience.show({ await HeroFigure.of(art, name: name) }) { hero in
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { shown = GatePicture(name: name, art: art, hero: hero) }
                }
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

/// A card's picture seen through an opening in the wall. Until it is on the phone you look out on the evening sky in the deck's colours,
/// never into a black hole.
struct GateWindow: View {
    let name: String
    var colors: [String] = []
    var focus: CGFloat = 0.5
    var art: CardArtSelection = .active

    private static let tints: [String: UInt32] = ["W": 0xFFEFC2, "U": 0x6FA4E6, "B": 0x8B7BA6, "R": 0xE58A68, "G": 0x86B98A]

    var body: some View {
        ArtWindow(focus: focus) {
            NativeCardArtworkView(name: name, variant: .board, contentMode: .fill, artOnly: true, art: art) { _, _ in sky }
        }
    }

    private var sky: some View {
        let own = colors.compactMap { Self.tints[$0] }.map { Color(hex: $0) }
        return LinearGradient(colors: [Color(hex: 0x5E8FD2)] + own + [Color(hex: 0xFFE6C6)], startPoint: .top, endPoint: .bottom)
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
                let place = FigureFit.cover(picture.ratio, window: CGSize(width: 2 * radius, height: 2 * radius), head: picture.head)
                Image(uiImage: picture.art).resizable().interpolation(.high).frame(width: place.width, height: place.height)
                    .offset(x: place.minX, y: place.minY)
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
