import CoreImage
import SwiftUI
import UIKit

/// How a game ended: the sun goes dark behind the card that decided it, and burns round it. After a defeat the same sky has gone cold.
struct ObservatoryResultGround: View {
    let model: LookResultModel

    private var name: String { model.card?.card.name ?? model.figure }
    /// A card with the player's own picture shows all of it: its art box may hold nothing but lettering.
    private var own: Bool { model.card?.card.isToken != true && CustomCardArt.shared.revision(forName: name) != nil }
    /// The dark disc in the drawing.
    private static let disc = CGPoint(x: 194, y: 217), radius: CGFloat = 103
    /// Where the figure has sunk into the night.
    private static let foot: CGFloat = 392

    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            // On its side the scene is as high as the page, its sun left of the words, and stands in the open sky.
            let side = model.aside, full = side == nil ? proxy.size.width / 390 : proxy.size.height / 402
            let word = side != nil ? proxy.size.height : ObservatoryResultPlace.shared.wordTop.map { $0 - proxy.frame(in: .global).minY } ?? proxy.size.height * 0.54
            // The figure ends where the word begins. On a short phone, or after a game with much to tell, the whole scene is smaller.
            let unit = side != nil ? full : full * min(1, max(0.42, word / (Self.foot * full))), whole = side == nil && unit > full * 0.99
            let left = side.map { $0.spot.x - Self.disc.x * unit } ?? (proxy.size.width - 390 * unit) / 2
            ZStack(alignment: .topLeading) {
                if side == nil { ObservatoryStyle.page } else { ObservatoryGround(page: .draft).saturation(model.outcome == .victory ? 1 : 0.4) }
                ZStack(alignment: .topLeading) {
                    Image("observatory-corona").resizable().frame(width: 390 * unit, height: 500 * unit)
                        // Fades out rather than into the page's colour: the cold sky of a defeat changes every colour in here.
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 0.98)], startPoint: .top, endPoint: .bottom))
                        .mask(LinearGradient(stops: [.init(color: .black.opacity(whole ? 1 : 0), location: 0), .init(color: .black, location: 0.24), .init(color: .black, location: 0.76), .init(color: .black.opacity(whole ? 1 : 0), location: 1)],
                                             startPoint: .leading, endPoint: .trailing))
                        .opacity(!model.landed ? 0 : model.outcome == .defeat ? 0.5 : 1)
                    figure(unit).offset(y: model.landed ? 0 : 16)
                }
                .frame(width: 390 * unit, height: 500 * unit, alignment: .topLeading)
                .saturation(model.outcome == .victory ? 1 : model.outcome == .draw ? 0.6 : 0.1)
                .offset(x: left)
                if model.outcome == .defeat, side == nil {
                    LinearGradient(stops: [.init(color: Color(hex: 0x0A1540, opacity: 0.34), location: 0.6), .init(color: Color(hex: 0x0A1540, opacity: 0), location: 0.95)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 500 * unit)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
            .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.85), value: word)
        }
    }

    @ViewBuilder private func figure(_ unit: CGFloat) -> some View {
        if own {
            NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fit) { _, _ in Color.clear }
                .frame(width: 194 * unit, height: 271 * unit).clipShape(RoundedRectangle(cornerRadius: 9 * unit, style: .continuous))
                .position(x: Self.disc.x * unit, y: 222 * unit)
        } else {
            ObservatoryFigureArt(name: name, card: model.card) { art, found in
                if let art {
                    if let cut = found?.figure {
                        // The whole figure over the dark disc, sinking into the page's night.
                        let high = 336 * unit, wide = high * art.size.width / max(art.size.height, 1)
                        ObservatoryStandingFigure(cut: cut).frame(width: wide, height: high)
                            // What the art's own frame cuts off fades out instead of ending in a straight edge.
                            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12), .init(color: .black, location: 0.74), .init(color: .clear, location: 1)],
                                                 startPoint: .top, endPoint: .bottom))
                            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12), .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .shadow(color: ObservatoryStyle.shade.opacity(0.7), radius: 8, y: 5)
                            .position(x: Self.disc.x * unit + wide * (0.5 - (found?.stance ?? 0.5)), y: 86 * unit + high / 2)
                    } else {
                        // Without a figure of its own the art fills the disc, dark towards its edge.
                        let across = Self.radius * 2 * unit
                        ObservatoryRoundArt(art: art, head: found?.head, diameter: across)
                            .overlay { Circle().fill(RadialGradient(stops: [.init(color: .black.opacity(0), location: 0.66), .init(color: .black, location: 1)], center: .center, startRadius: 0, endRadius: across / 2)) }
                            .position(x: Self.disc.x * unit, y: Self.disc.y * unit)
                    }
                }
            }
            .frame(width: 390 * unit, height: 500 * unit)
        }
    }
}

/// The result's word tells its scene where it stands: they are drawn apart, and what the game brought you decides the height.
@MainActor @Observable final class ObservatoryResultPlace {
    static let shared = ObservatoryResultPlace()
    var wordTop: CGFloat?
}

/// A figure cut out of its art, its outline softened first.
private struct ObservatoryStandingFigure: View {
    let cut: UIImage
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var soft: UIImage?

    var body: some View {
        ZStack { if let soft { Image(uiImage: soft).resizable().interpolation(.high) } }
            .task(id: ObjectIdentifier(cut)) {
                let cut = cut
                let made = await Task.detached(priority: .userInitiated) { ObservatoryEdge.softened(cut) }.value
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { soft = made ?? cut }
            }
    }
}

/// The outline of a cut-out carries scraps of the art's own background. It is drawn in a little and feathered, and what is dark
/// near it fades away: on the night those scraps showed as grey patches.
enum ObservatoryEdge {
    static func softened(_ figure: UIImage) -> UIImage? {
        guard let source = figure.cgImage else { return nil }
        let picture = CIImage(cgImage: source), area = picture.extent, point = area.height / 336
        func blurred(_ image: CIImage, _ radius: CGFloat) -> CIImage { image.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: area) }
        /// Black below `low`, white above `high`.
        func between(_ image: CIImage, _ low: CGFloat, _ high: CGFloat) -> CIImage {
            let gain = 1 / (high - low), row = { (x: CGFloat, y: CGFloat, z: CGFloat) in CIVector(x: x * gain, y: y * gain, z: z * gain, w: 0) }
            return image.applyingFilter("CIColorMatrix", parameters: ["inputRVector": row(1, 0, 0), "inputGVector": row(0, 1, 0), "inputBVector": row(0, 0, 1),
                                                                      "inputBiasVector": CIVector(x: -low * gain, y: -low * gain, z: -low * gain, w: 0)]).applyingFilter("CIColorClamp")
        }
        let black = CIImage(color: .black).cropped(to: area)
        let shape = CIImage(color: .white).cropped(to: area).applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: picture]).composited(over: black)
        let grey = CIVector(x: 0.3, y: 0.59, z: 0.11, w: 0)
        let light = picture.composited(over: black).applyingFilter("CIColorMatrix", parameters: ["inputRVector": grey, "inputGVector": grey, "inputBVector": grey])
        let feather = between(blurred(shape, 1.5 * point), 0.45, 0.95), inside = between(blurred(shape, 4 * point), 0.55, 0.98), lit = between(blurred(light, 2 * point), 0.08, 0.24)
        let mask = inside.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: lit]).applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: feather])
        let soft = picture.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: mask])
        // Without a working space the numbers above are the ones a screen shows.
        return CIContext(options: [.workingColorSpace: NSNull(), .cacheIntermediates: false]).createCGImage(soft, from: area).map(UIImage.init(cgImage:))
    }
}

struct ObservatoryResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome
    var scale: CGFloat = 1
    @Environment(\.lookSnapshot) private var snapshot

    var body: some View {
        Text(word).font(ObservatoryStyle.titleFont(76 * scale))
            .foregroundStyle(fill)
            .shadow(color: ObservatoryStyle.shade.opacity(0.95), radius: 2, y: 2)
            .lineLimit(1).minimumScaleFactor(0.4)
            // From its middle, so the size it lands with does not count.
            .background { if !snapshot { GeometryReader { proxy in
                let top = proxy.frame(in: .global).midY - proxy.size.height / 2
                Color.clear.onChange(of: top, initial: true) { ObservatoryResultPlace.shared.wordTop = top }
            } } }
            .onDisappear { if !snapshot { ObservatoryResultPlace.shared.wordTop = nil } }
    }

    private var fill: LinearGradient {
        switch outcome {
        case .victory: LinearGradient(colors: [Color(hex: 0xFFFBEE), Color(hex: 0xFFE2A0)], startPoint: .top, endPoint: .bottom)
        case .defeat: LinearGradient(colors: [Color(hex: 0xD3DCF8), Color(hex: 0x93A1CF)], startPoint: .top, endPoint: .bottom)
        case .draw: LinearGradient(colors: [ObservatoryStyle.title, Color(hex: 0xCBD3EE)], startPoint: .top, endPoint: .bottom)
        }
    }
}
