import SwiftUI
import UIKit

/// How a game ended. Won: the doors stand wide open and the card that did it steps out of the light. Lost: the same gate with the light
/// gone out. Both sink into pale cloud, where the numbers stand.
struct GateResultGround: View {
    let model: LookResultModel

    /// The painting is 390 by 560: its opening round (195.5, 279.5), a radius of 95.5, the floor at 365.
    private static let middle = CGPoint(x: 195.5, y: 279.5), radius: CGFloat = 95.5, floor: CGFloat = 365

    private var won: Bool { model.outcome == .victory }
    private var lost: Bool { model.outcome == .defeat }
    private var cloud: Color { Color(hex: won ? 0xFBF1E0 : lost ? 0xD3DAE5 : 0xE8E6E6) }

    var body: some View {
        if let aside = model.aside { sideways(aside) } else { upright }
    }

    /// The phone on its side: the great gate at the head of its stairs, its sky going over into the cloud the words stand on. That painting
    /// is 1290 by 1032, its opening round (643, 377), a radius of 225, the floor 216 under its middle.
    private func sideways(_ aside: LookResultModel.Aside) -> some View {
        GeometryReader { proxy in
            let size = proxy.size, radius = min(size.height * 0.35, aside.spot.x * 0.68), k = radius / 225, spot = CGPoint(x: aside.spot.x, y: size.height * 0.48), floor = 216 * k
            let end = spot.x + 647 * k, start = min(aside.words.minX + 24, end - 120)
            GateArt(name: model.figure, card: model.card) { picture in
                ZStack(alignment: .topLeading) {
                    cloud
                    ZStack(alignment: .topLeading) {
                        Image("gate-great").resizable().interpolation(.high).frame(width: 1290 * k, height: 1032 * k).offset(x: spot.x - 643 * k, y: spot.y - 377 * k)
                        opening(picture, radius: radius, floor: floor).position(x: spot.x, y: spot.y + (floor - radius) / 2)
                    }
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .saturation(won ? 1 : lost ? 0.12 : 0.55)
                    .overlay { if lost { Color(hex: 0x2B3A5C, opacity: 0.38) } }
                    .mask { LinearGradient(stops: [.init(color: .black, location: start / size.width), .init(color: .black.opacity(0.3), location: (start + end) / 2 / size.width), .init(color: .clear, location: end / size.width)], startPoint: .leading, endPoint: .trailing) }
                    if won, let picture, let figure = picture.hero?.figure {
                        free(figure, picture, tall: min(spot.y + floor - 10, radius * 2.3 / picture.ratio * 1.1), middle: spot.x, foot: spot.y + floor + 12)
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .clipped()
            }
        }
    }

    private var upright: some View {
        GeometryReader { proxy in
            let size = proxy.size
            // On a wide screen the gate keeps to the upper half.
            let k = max(size.width / 390, 1), top = min(0, size.height * 0.52 - Self.floor * k)
            GateArt(name: model.figure, card: model.card) { picture in
                ZStack(alignment: .topLeading) {
                    cloud
                    ZStack(alignment: .topLeading) {
                        Image("gate-open").resizable().interpolation(.high).frame(width: 390 * k, height: 560 * k)
                        opening(picture, radius: Self.radius * k, floor: (Self.floor - Self.middle.y) * k)
                            .position(x: Self.middle.x * k, y: Self.middle.y * k + (Self.floor - Self.middle.y - Self.radius) * k / 2)
                    }
                    .saturation(won ? 1 : lost ? 0.12 : 0.55)
                    .overlay { if lost { Color(hex: 0x2B3A5C, opacity: 0.38) } }
                    .offset(y: top)
                    LinearGradient(stops: [.init(color: cloud.opacity(0), location: 0.4), .init(color: cloud.opacity(0.7), location: 0.52), .init(color: cloud, location: 0.62)], startPoint: .top, endPoint: .bottom)
                    if won, let picture, let figure = picture.hero?.figure {
                        let foot = top + Self.floor * k + 14
                        free(figure, picture, tall: min(foot - 40, size.width * 1.2 / picture.ratio), middle: size.width / 2, foot: foot)
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .clipped()
            }
        }
    }

    /// What stands in the gate: the card in its light, or, when it steps out in front, the light alone; a defeat shows who beat you.
    private func opening(_ picture: GatePicture?, radius: CGFloat, floor below: CGFloat) -> some View {
        let steps = won && picture?.hero?.figure != nil
        return ZStack {
            if lost {
                Circle().fill(RadialGradient(colors: [Color(white: 0.62), Color(white: 0.4)], center: .center, startRadius: 0, endRadius: radius))
                    .frame(width: 2 * radius, height: 2 * radius).frame(height: radius + below, alignment: .top).clipped()
            }
            if !steps {
                GateOpening(picture: picture, radius: radius, floor: below, glow: Color(hex: lost ? 0xB9C4D8 : 0xFFE9A8)).opacity(model.landed ? 1 : 0)
            }
        }
    }

    /// The figure, larger than the gate, rising the last few points as the word lands. Art often ends at the waist: its foot fades.
    private func free(_ figure: UIImage, _ picture: GatePicture, tall: CGFloat, middle: CGFloat, foot: CGFloat) -> some View {
        let wide = tall * picture.ratio
        return Image(uiImage: figure).resizable().interpolation(.high)
            .frame(width: wide, height: tall)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .shadow(color: Color(hex: 0x7A4708, opacity: 0.45), radius: 8, y: 4)
            .offset(x: middle - wide * (picture.hero?.stance ?? 0.5), y: foot - tall + (model.landed ? 0 : 20))
            .opacity(model.landed ? 1 : 0)
    }
}

struct GateResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome
    var scale: CGFloat = 1

    var body: some View {
        Text(word).font(GateStyle.font(.title, size: 78 * scale))
            .foregroundStyle(outcome == .defeat ? Color(hex: 0x35415E) : GateStyle.ink)
            .lineLimit(1).minimumScaleFactor(0.4)
    }
}
