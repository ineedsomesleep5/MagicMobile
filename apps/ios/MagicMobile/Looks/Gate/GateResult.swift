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
        GeometryReader { proxy in
            let size = proxy.size
            // On a wide screen the gate keeps to the upper half.
            let k = max(size.width / 390, 1), top = min(0, size.height * 0.52 - Self.floor * k)
            GateArt(name: model.figure, card: model.card) { picture in
                ZStack(alignment: .topLeading) {
                    cloud
                    ZStack(alignment: .topLeading) {
                        Image("gate-open").resizable().interpolation(.high).frame(width: 390 * k, height: 560 * k)
                        opening(picture, k)
                    }
                    .saturation(won ? 1 : lost ? 0.12 : 0.55)
                    .overlay { if lost { Color(hex: 0x2B3A5C, opacity: 0.38) } }
                    .offset(y: top)
                    LinearGradient(stops: [.init(color: cloud.opacity(0), location: 0.4), .init(color: cloud.opacity(0.7), location: 0.52), .init(color: cloud, location: 0.62)], startPoint: .top, endPoint: .bottom)
                    if won, let picture, let figure = picture.hero?.figure { free(figure, picture, width: size.width, foot: top + Self.floor * k + 14) }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .clipped()
            }
        }
    }

    /// What stands in the gate: the card in its light, or, when it steps out in front, the light alone; a defeat shows who beat you.
    private func opening(_ picture: GatePicture?, _ k: CGFloat) -> some View {
        let radius = Self.radius * k, below = (Self.floor - Self.middle.y) * k, steps = won && picture?.hero?.figure != nil
        return ZStack {
            if lost {
                Circle().fill(RadialGradient(colors: [Color(white: 0.62), Color(white: 0.4)], center: .center, startRadius: 0, endRadius: radius))
                    .frame(width: 2 * radius, height: 2 * radius).frame(height: radius + below, alignment: .top).clipped()
            }
            if !steps {
                GateOpening(picture: picture, radius: radius, floor: below, glow: Color(hex: lost ? 0xB9C4D8 : 0xFFE9A8)).opacity(model.landed ? 1 : 0)
            }
        }
        .position(x: Self.middle.x * k, y: Self.middle.y * k + (below - radius) / 2)
    }

    /// The figure, larger than the gate, rising the last few points as the word lands. Art often ends at the waist: its foot fades.
    private func free(_ figure: UIImage, _ picture: GatePicture, width: CGFloat, foot: CGFloat) -> some View {
        let tall = min(foot - 40, width * 1.2 / picture.ratio), wide = tall * picture.ratio
        return Image(uiImage: figure).resizable().interpolation(.high)
            .frame(width: wide, height: tall)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .shadow(color: Color(hex: 0x7A4708, opacity: 0.45), radius: 8, y: 4)
            .offset(x: width / 2 - wide * (picture.hero?.stance ?? 0.5), y: foot - tall + (model.landed ? 0 : 20))
            .opacity(model.landed ? 1 : 0)
    }
}

struct GateResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome

    var body: some View {
        Text(word).font(GateStyle.font(.title, size: 78))
            .foregroundStyle(outcome == .defeat ? Color(hex: 0x35415E) : GateStyle.ink)
            // Dark words in their own light: the figure may stand behind them.
            .shadow(color: .white.opacity(0.95), radius: 3).shadow(color: outcome == .victory ? Color(hex: 0xFFE9A8) : .white.opacity(0.7), radius: 10)
            .lineLimit(1).minimumScaleFactor(0.4)
    }
}
