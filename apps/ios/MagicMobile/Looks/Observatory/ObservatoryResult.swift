import SwiftUI

/// How a game ended: the sun goes dark behind the card that decided it, and burns round it. After a defeat the same sky has gone cold.
struct ObservatoryResultGround: View {
    let model: LookResultModel

    private var name: String { model.card?.card.name ?? model.figure }
    /// A card with the player's own picture shows all of it: its art box may hold nothing but lettering.
    private var own: Bool { model.card?.card.isToken != true && CustomCardArt.shared.revision(forName: name) != nil }
    /// The dark disc in the drawing.
    private static let disc = CGPoint(x: 194, y: 217), radius: CGFloat = 103

    var body: some View {
        GeometryReader { proxy in
            let unit = proxy.size.width / 390
            ZStack(alignment: .topLeading) {
                ObservatoryStyle.page
                ZStack(alignment: .topLeading) {
                    Image("observatory-corona").resizable().frame(width: 390 * unit, height: 500 * unit)
                        // Fades out rather than into the page's colour: the cold sky of a defeat changes every colour in here.
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 0.98)], startPoint: .top, endPoint: .bottom))
                        .opacity(!model.landed ? 0 : model.outcome == .defeat ? 0.5 : 1)
                    figure(unit).offset(y: model.landed ? 0 : 16)
                }
                .frame(width: proxy.size.width, height: 500 * unit, alignment: .topLeading)
                .saturation(model.outcome == .victory ? 1 : model.outcome == .draw ? 0.6 : 0.1)
                .overlay { if model.outcome == .defeat { LinearGradient(stops: [.init(color: Color(hex: 0x0A1540, opacity: 0.34), location: 0.6), .init(color: Color(hex: 0x0A1540, opacity: 0), location: 0.95)], startPoint: .top, endPoint: .bottom) } }
                // On a short phone what the game brought you stands over the scene, so the night begins higher there.
                LinearGradient(stops: [.init(color: ObservatoryStyle.page.opacity(0), location: 0.46), .init(color: ObservatoryStyle.page.opacity(0.86), location: 0.64)], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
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
                        Image(uiImage: cut).resizable().interpolation(.high).frame(width: wide, height: high)
                            // What the art's own frame cuts off fades out instead of ending in a straight edge.
                            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12), .init(color: .black, location: 0.74), .init(color: .clear, location: 1)],
                                                 startPoint: .top, endPoint: .bottom))
                            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12), .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .shadow(color: ObservatoryStyle.shade.opacity(0.7), radius: 8, y: 5)
                            .position(x: Self.disc.x * unit + wide * (0.5 - (found?.focus ?? 0.5)), y: 86 * unit + high / 2)
                    } else {
                        // Without a figure of its own the art fills the disc, dark towards its edge.
                        let across = Self.radius * 2 * unit
                        ObservatoryRoundArt(art: art, focus: 0.5, diameter: across)
                            .overlay { Circle().fill(RadialGradient(stops: [.init(color: .black.opacity(0), location: 0.66), .init(color: .black, location: 1)], center: .center, startRadius: 0, endRadius: across / 2)) }
                            .position(x: Self.disc.x * unit, y: Self.disc.y * unit)
                    }
                }
            }
            .frame(width: 390 * unit, height: 500 * unit)
        }
    }
}

struct ObservatoryResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome

    var body: some View {
        Text(word).font(ObservatoryStyle.titleFont(76))
            .foregroundStyle(fill)
            .shadow(color: ObservatoryStyle.shade.opacity(0.95), radius: 2, y: 2)
            .shadow(color: outcome == .victory ? ObservatoryStyle.glow.opacity(0.45) : ObservatoryStyle.shade.opacity(0.8), radius: 14)
            .lineLimit(1).minimumScaleFactor(0.4)
    }

    private var fill: LinearGradient {
        switch outcome {
        case .victory: LinearGradient(colors: [Color(hex: 0xFFFBEE), Color(hex: 0xFFE2A0)], startPoint: .top, endPoint: .bottom)
        case .defeat: LinearGradient(colors: [Color(hex: 0xD3DCF8), Color(hex: 0x93A1CF)], startPoint: .top, endPoint: .bottom)
        case .draw: LinearGradient(colors: [ObservatoryStyle.title, Color(hex: 0xCBD3EE)], startPoint: .top, endPoint: .bottom)
        }
    }
}
