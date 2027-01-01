import SwiftUI
import UIKit

/// How a game ended. Won: the sun opens behind the card that did it. Lost: the same card in the same garden by moonlight, its colour and
/// its gold gone.
struct ArcanaResultGround: View {
    let model: LookResultModel

    private var won: Bool { model.outcome == .victory }
    private var lost: Bool { model.outcome == .defeat }
    private var paper: Color { Color(hex: won ? ArcanaStyle.paper : lost ? 0xD9DFEB : 0xF1EDE8) }
    private var name: String { model.card?.card.name ?? model.figure }

    var body: some View {
        if let aside = model.aside { sideways(aside) } else { upright }
    }

    private func tarot(_ width: CGFloat) -> some View {
        ArcanaTarot(name: name, card: model.card, title: ModernName.short(name, legendary: true) { ArcanaArt.width($0, .title, 15) < width * 0.62 }, width: width)
            .saturation(won ? 1 : lost ? 0.1 : 0.6).brightness(lost ? -0.06 : 0)
            .scaleEffect(model.landed ? 1 : 0.94).opacity(model.landed ? 1 : 0)
    }

    /// The phone on its side: the card before its sun at the left, calm paper under the words.
    private func sideways(_ aside: LookResultModel.Aside) -> some View {
        GeometryReader { proxy in
            let size = proxy.size, sun = min(size.height * 1.22, aside.spot.x * 2.5), edge = aside.spot.x + sun * 0.27
            ZStack(alignment: .topLeading) {
                paper
                ZStack(alignment: .topLeading) {
                    ArcanaGarden(width: size.width).offset(y: size.height - size.width * 651 / 390 + 10).opacity(lost ? 0.5 : 1).blendMode(won ? .normal : .multiply)
                    ZStack {
                        Image("arcana-sun").resizable().interpolation(.high).frame(width: sun, height: sun).opacity(lost ? 0.34 : won ? 1 : 0.6)
                        Circle().fill(paper).frame(width: sun * 0.49, height: sun * 0.49)
                    }
                    .scaleEffect(model.landed ? 1 : 0.8).position(aside.spot)
                }
                .saturation(won ? 1 : lost ? 0.08 : 0.5)
                LinearGradient(colors: [paper.opacity(0), paper.opacity(0.92)], startPoint: .leading, endPoint: .trailing).frame(width: sun * 0.24)
                    .overlay(alignment: .leading) { paper.opacity(0.92).frame(width: size.width).offset(x: sun * 0.24) }.offset(x: edge)
                tarot(size.height * 0.86 / ArcanaTarot.ratio).position(aside.spot)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
        }
    }

    private var upright: some View {
        GeometryReader { proxy in
            let size = proxy.size, height = min(size.height * 0.36, size.width * 0.86), width = height / ArcanaTarot.ratio
            // Under the button that shows the table.
            let top = max(size.height * 0.165, 104), middle = top + height * 0.52, sun = min(size.width * 1.34, size.height * 0.72)
            ZStack(alignment: .top) {
                paper
                ZStack(alignment: .top) {
                    ArcanaGarden(width: size.width).mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2)], startPoint: .top, endPoint: .bottom) }
                        .offset(y: size.height - size.width * 651 / 390 + 10).opacity(lost ? 0.5 : 1).blendMode(won ? .normal : .multiply)
                    Image("arcana-sun").resizable().interpolation(.high).frame(width: sun, height: sun).scaleEffect(model.landed ? 1 : 0.8).opacity(lost ? 0.34 : won ? 1 : 0.6)
                        .offset(y: middle - sun / 2)
                    Circle().fill(paper).frame(width: sun * 0.49, height: sun * 0.49).scaleEffect(model.landed ? 1 : 0.8).offset(y: middle - sun * 0.245)
                }
                .saturation(won ? 1 : lost ? 0.08 : 0.5)
                // Words and numbers stand on the lower half.
                LinearGradient(stops: [.init(color: paper.opacity(0), location: 0.44), .init(color: paper.opacity(0.88), location: 0.54), .init(color: paper.opacity(0.88), location: 0.9), .init(color: paper.opacity(0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                tarot(width).offset(y: top)
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipped()
        }
    }
}

struct ArcanaResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome
    var scale: CGFloat = 1

    var body: some View {
        Text(word).font(Font(ArcanaStyle.uiFont(.title, 76 * scale, ligatures: true) as CTFont))
            .foregroundStyle(Color(hex: outcome == .victory ? 0xC63823 : outcome == .defeat ? 0x35406B : ArcanaStyle.ink))
            .lineLimit(1).minimumScaleFactor(0.4)
    }
}
