import SwiftUI

/// How a game ended: the inn, with the card that decided it on the sign. After a defeat the fire is out and the room is cold.
struct InnResultGround: View {
    let model: LookResultModel

    private var name: String { model.card?.card.name ?? model.figure }
    /// A card with the player's own picture shows all of it: its art box may hold nothing but lettering.
    private var own: Bool { model.card?.card.isToken != true && CustomCardArt.shared.revision(forName: name) != nil }
    private var lost: Bool { model.outcome == .defeat }

    var body: some View {
        if let aside = model.aside { sideways(aside) } else { upright }
    }

    /// The phone on its side: the card painted on a board that swings down on its chains before the wall, in the light of the fire.
    private func sideways(_ aside: LookResultModel.Aside) -> some View {
        GeometryReader { proxy in
            let size = proxy.size, top: CGFloat = 26, high = size.height - top - 26, wide = min(high * 1.02, 2 * min(aside.spot.x - 14, aside.words.minX - 20 - aside.spot.x))
            ZStack(alignment: .topLeading) {
                Image("inn-wall").resizable().scaledToFill().frame(width: size.width, height: size.height, alignment: .top).clipped().overlay(InnStyle.night.opacity(0.46))
                if !lost {
                    RadialGradient(colors: [Color(hex: 0xFFA443, opacity: 0.6), Color(hex: 0xFF9A3C, opacity: 0.18), .clear], center: .center, startRadius: 20, endRadius: size.height * 0.86)
                        .frame(width: size.height * 1.72, height: size.height * 1.72).position(aside.spot).opacity(model.landed ? 1 : 0.3)
                }
                InnPaintedBoard(post: 13) { painting }
                    .frame(width: wide, height: high)
                    .background(alignment: .top) { InnChains().frame(width: wide * 0.72, height: top + 20).offset(y: -top) }
                    .rotationEffect(.degrees(model.landed ? 0 : -3.2), anchor: UnitPoint(x: 0.5, y: -0.3))
                    .offset(x: aside.spot.x - wide / 2, y: model.landed ? top : -size.height)
            }
            .saturation(lost ? 0.16 : 1)
            .colorMultiply(lost ? Color(hex: 0x93A9C4) : .white)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
        }
    }

    @ViewBuilder private var painting: some View {
        if own {
            NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fit) { _, _ in Color.clear }.padding(6)
        } else if let card = model.card {
            ArtWindow(focus: 0.2) { NativeCardArtworkView(card: card, variant: .inspection, contentMode: .fill, artOnly: true) { _, _ in ArenaColorGlass(colors: ArenaCardFace.colors(card)) } }
        } else {
            ArenaArt(name: name, variant: .inspection, focus: 0.2)
        }
    }

    private var upright: some View {
        GeometryReader { proxy in
            let size = proxy.size, zoom = InnRoom.zoom(size.width), lift: CGFloat = size.height < 740 ? 28 : 0
            let box = CGSize(width: 330 * zoom, height: 335 * zoom)
            ZStack(alignment: .topLeading) {
                InnStyle.night
                ZStack(alignment: .topLeading) {
                    InnRoom(width: size.width, lift: lift, lit: !lost)
                    ZStack(alignment: .topLeading) {
                        picture(box, zoom: zoom)
                            .scaleEffect(model.landed ? 1 : 1.06)
                            .clipShape(InnSignShape(), style: FillStyle(eoFill: true))
                            .overlay { InnSignShape().stroke(.black.opacity(0.45), lineWidth: 2) }
                    }
                    .frame(width: box.width, height: box.height, alignment: .topLeading)
                    .offset(x: InnRoom.sign.minX * zoom, y: InnRoom.sign.minY * zoom - lift)
                }
                .saturation(lost ? 0.16 : 1)
                .colorMultiply(lost ? Color(hex: 0x93A9C4) : .white)
                if lost {
                    // No fire any more.
                    RadialGradient(colors: [Color(hex: 0x05080D, opacity: 0.9), Color(hex: 0x05080D, opacity: 0)], center: .center, startRadius: 10, endRadius: 92 * zoom)
                        .frame(width: 190 * zoom, height: 190 * zoom).position(x: 66 * zoom, y: 438 * zoom - lift)
                }
                LinearGradient(stops: [.init(color: InnStyle.night.opacity(0), location: size.height < 740 ? 0.4 : 0.46), .init(color: InnStyle.night.opacity(0.74), location: size.height < 740 ? 0.52 : 0.58),
                                       .init(color: InnStyle.night.opacity(0.93), location: 0.74), .init(color: InnStyle.night, location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
        }
    }

    @ViewBuilder private func picture(_ box: CGSize, zoom: CGFloat) -> some View {
        if own {
            NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fit) { _, _ in Color.clear }
                .frame(width: box.width, height: 250 * zoom).padding(.top, 42 * zoom)
        } else {
            InnSignArt(source: .card(name), played: model.card, zoom: zoom, whole: true)
        }
    }
}

struct InnResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome
    var scale: CGFloat = 1

    var body: some View {
        Text(word).font(InnStyle.font(.title, 66 * scale)).foregroundStyle(fill)
            .shadow(color: InnStyle.outline, radius: 0.5, y: 2)
            .lineLimit(1).minimumScaleFactor(0.4)
    }

    private var fill: LinearGradient {
        let colors: [UInt32] = switch outcome {
        case .victory: [0xFFF3CC, 0xFFDC92, 0xE9A544]
        case .defeat: [0xE6EDF2, 0xB4C2CE, 0x8597A6]
        case .draw: [0xFFF1D6, 0xF1DDB8, 0xC9A878]
        }
        return LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom)
    }
}
