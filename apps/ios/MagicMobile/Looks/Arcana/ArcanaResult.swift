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
                ArcanaTarot(name: name, card: model.card, title: ModernName.short(name, legendary: true) { ArcanaArt.width($0, .title, 15) < width * 0.62 }, width: width)
                    .saturation(won ? 1 : lost ? 0.1 : 0.6).brightness(lost ? -0.06 : 0)
                    .scaleEffect(model.landed ? 1 : 0.94).opacity(model.landed ? 1 : 0)
                    .offset(y: top)
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipped()
        }
    }
}

struct ArcanaResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome

    var body: some View {
        Text(word).font(Font(ArcanaStyle.uiFont(.title, 76, ligatures: true) as CTFont))
            .foregroundStyle(Color(hex: outcome == .victory ? 0xC63823 : outcome == .defeat ? 0x35406B : ArcanaStyle.ink))
            // The sun's rays may stand behind it.
            .shadow(color: Color(hex: outcome == .defeat ? 0xD9DFEB : ArcanaStyle.paper), radius: 5).shadow(color: Color(hex: outcome == .defeat ? 0xD9DFEB : ArcanaStyle.paper), radius: 8)
            .lineLimit(1).minimumScaleFactor(0.4)
    }
}
