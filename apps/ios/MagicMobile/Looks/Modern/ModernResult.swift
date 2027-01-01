import SwiftUI

/// How a game ended: the card that decided it over the upper half of the screen, sinking into the page's dark. A defeat is the same
/// picture with its colour and its light gone.
struct ModernResultGround: View {
    let model: LookResultModel
    @Environment(\.modernDeck) private var deck

    private var name: String { model.card?.card.name ?? model.figure }
    /// A card with the player's own picture shows all of it: its art box may hold nothing but lettering.
    private var own: Bool { model.card?.card.isToken != true && CustomCardArt.shared.revision(forName: name) != nil }

    var body: some View {
        GeometryReader { proxy in
            // Hardly taller than wide: art is a third wider than high, and filling a tall picture with it would show half a face.
            let width = proxy.size.width, height = min(proxy.size.height * 0.52, width * 1.04), top = proxy.size.height * 0.07
            ZStack(alignment: .top) {
                ModernStyle.ground
                picture
                    .frame(width: width, height: height).clipped()
                    .saturation(model.outcome == .defeat ? 0.12 : 1)
                    .scaleEffect(model.landed ? 1 : 1.05)
                    .overlay {
                        LinearGradient(stops: [.init(color: ModernStyle.ground, location: 0),
                                               .init(color: ModernStyle.ground.opacity(model.outcome == .defeat ? 0.3 : 0), location: 0.2),
                                               .init(color: ModernStyle.ground.opacity(model.outcome == .defeat ? 0.4 : 0.1), location: 0.5),
                                               .init(color: ModernStyle.ground.opacity(0.82), location: 0.86), .init(color: ModernStyle.ground, location: 1)],
                                       startPoint: .top, endPoint: .bottom).padding(-1)
                    }
                    .padding(.top, top)
                if model.outcome == .victory {
                    EllipticalGradient(colors: [ModernStyle.glow(deck).opacity(0.3), ModernStyle.glow(deck).opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                        .frame(width: width * 1.3, height: height * 0.9).offset(y: top + height * 0.45).opacity(model.landed ? 1 : 0)
                }
            }
            .frame(width: width, height: proxy.size.height, alignment: .top)
        }
    }

    @ViewBuilder private var picture: some View {
        if own {
            NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fit) { _, _ in ArenaColorGlass(colors: []) }.padding(.top, 30)
        } else if let card = model.card {
            ArtWindow(focus: 0.2) {
                NativeCardArtworkView(card: card, variant: .inspection, contentMode: .fill, artOnly: true) { _, _ in ArenaColorGlass(colors: ArenaCardFace.colors(card)) }
            }
        } else {
            ArenaArt(name: model.figure, variant: .inspection, focus: 0.2)
        }
    }
}

struct ModernResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome
    @Environment(\.modernDeck) private var deck

    var body: some View {
        Text(word).font(ModernStyle.font(.serif(.heavy), size: 84)).tracking(-3)
            .foregroundStyle(fill)
            .shadow(color: ModernStyle.ground.opacity(0.85), radius: 6, y: 2)
            .lineLimit(1).minimumScaleFactor(0.4)
    }

    private var fill: LinearGradient {
        switch outcome {
        case .victory: ModernStyle.accentFill(ModernStyle.accent(deck))
        case .defeat: LinearGradient(colors: [Color(hex: 0xDADDE2), Color(hex: 0x8D949F)], startPoint: .top, endPoint: .bottom)
        case .draw: LinearGradient(colors: [ModernStyle.ink, Color(hex: 0xC9C3B8)], startPoint: .top, endPoint: .bottom)
        }
    }
}
