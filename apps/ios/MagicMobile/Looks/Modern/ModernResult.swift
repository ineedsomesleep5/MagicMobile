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
        if let aside = model.aside { sideways(aside) } else { upright }
    }

    /// The phone on its side: the picture runs off the page at the left and sinks into its dark before the words.
    private func sideways(_ aside: LookResultModel.Aside) -> some View {
        // As high as the page itself: the words keep clear of the phone's foot, the picture doesn't.
        GeometryReader { page in sideways(aside, height: page.size.height) }
    }

    private func sideways(_ aside: LookResultModel.Aside, height: CGFloat) -> some View {
        let lost = model.outcome == .defeat, width = aside.words.minX + 34
        return ZStack(alignment: .topLeading) {
            ModernStyle.ground
            Group { if own { picture.frame(width: aside.spot.x * 2, height: height).frame(width: width, height: height, alignment: .leading) } else { picture.frame(width: width, height: height).clipped() } }
                .saturation(lost ? 0.12 : 1)
                .scaleEffect(model.landed ? 1 : 1.05)
                .overlay { ModernStyle.ground.opacity(lost ? 0.28 : 0) }
                .overlay {
                    LinearGradient(stops: [.init(color: ModernStyle.ground.opacity(0), location: 0.5), .init(color: ModernStyle.ground.opacity(0.3), location: 0.68),
                                           .init(color: ModernStyle.ground.opacity(0.85), location: 0.88), .init(color: ModernStyle.ground, location: 1)],
                                   startPoint: .leading, endPoint: .trailing).padding(-1)
                }
            if model.outcome == .victory {
                EllipticalGradient(colors: [ModernStyle.glow(deck).opacity(0.26), ModernStyle.glow(deck).opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                    .frame(width: aside.words.width * 1.3, height: height * 1.1).position(x: aside.words.midX, y: height * 0.42).opacity(model.landed ? 1 : 0)
            }
        }
    }

    private var upright: some View {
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
            NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fit) { _, _ in ArenaColorGlass(colors: []) }.padding(.top, model.aside == nil ? 30 : 16).padding(.bottom, model.aside == nil ? 0 : 16)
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
    var scale: CGFloat = 1
    @Environment(\.modernDeck) private var deck

    var body: some View {
        Text(word).font(ModernStyle.font(.serif(.heavy), size: 84 * scale)).tracking(-3 * scale)
            .foregroundStyle(fill)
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
