import SwiftUI

/// The end of a game: sun rays of gold and magenta with the card that decided it, drawn large before them. A defeat is the same scene gone
/// cold and violet.
struct EmberResultGround: View {
    let model: LookResultModel
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.arenaSafeArea) private var safeArea
    @State private var turned = false

    private var won: Bool { model.outcome == .victory }

    var body: some View {
        GeometryReader { proxy in scene(proxy.size, EmberResultPlan(size: proxy.size, above: safeArea.insets.top)) }
    }

    private func scene(_ size: CGSize, _ plan: EmberResultPlan) -> some View {
        let middle = CGPoint(x: size.width / 2, y: size.height * 0.4), side = size.height * 1.7
        return ZStack(alignment: .topLeading) {
            RadialGradient(stops: won ? [.init(color: Color(hex: 0xFFD24A), location: 0), .init(color: Color(hex: 0xF0561B), location: 0.34), .init(color: Color(hex: 0x8E1160), location: 0.62), .init(color: Color(hex: 0x1B0A33), location: 1)]
                                     : [.init(color: Color(hex: 0x8E9BD0), location: 0), .init(color: Color(hex: 0x3D4788), location: 0.34), .init(color: Color(hex: 0x241C52), location: 0.62), .init(color: Color(hex: EmberStyle.ink), location: 1)],
                           center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0, endRadius: size.height * 0.7)
            EmberRays(middle: CGPoint(x: side / 2, y: side / 2), color: Color(hex: won ? 0xFFE66B : 0xAEBBEA), strength: won ? 0.55 : 0.26, fill: 0.46, other: Color(hex: won ? EmberStyle.magenta : 0x1B1446))
                .frame(width: side, height: side).rotationEffect(.degrees(turned || reduceMotion ? 20 : 0)).position(middle)
                .frame(width: size.width, height: size.height).clipped()
            RadialGradient(colors: [Color(hex: won ? 0xFFFBE4 : 0xD3DCFA, opacity: won ? 0.9 : 0.4), Color(hex: won ? 0xFFD24A : 0x8E9BD0, opacity: 0)], center: .center, startRadius: 0, endRadius: size.width * 0.46)
                .frame(width: size.width, height: size.width).position(middle)
            EmberHero(commander: model.figure, colors: [], scene: plan.scene, card: model.card, against: !won, reach: 9, from: CGSize(width: 0, height: won ? 450 : 0), pace: 1)
                .saturation(won ? 1 : 0.35)
            LinearGradient(stops: [.init(color: Color(hex: EmberStyle.ink, opacity: 0), location: 0), .init(color: Color(hex: EmberStyle.ink, opacity: 0.93), location: 0.36), .init(color: Color(hex: EmberStyle.ink), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(width: size.width, height: size.height * 0.46).offset(y: size.height * 0.54)
            if won, !reduceMotion {
                EmberMoment(length: 1.9) { t in
                    if t < 1.9 {
                        Canvas { context, _ in
                            context.emberSparks(t - 0.15, at: middle, count: 150, seed: 13, colors: [0xFFFFFF, EmberStyle.gold, EmberStyle.cyan, EmberStyle.yellow], speed: 850, life: 1.7, fall: 190)
                            let flash = 0.7 * (1 - EmberTime.part(t, 0, 0.28))
                            if flash > 0 { context.blendMode = .plusLighter; context.opacity = flash; context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0xFF9A2E))) }
                        }
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .onAppear {
            EmberTime.opens = true
            if won { withAnimation(.easeOut(duration: 2.6)) { turned = true } }
        }
    }
}

/// The word, over the figure's head (`EmberResultPlan`): gold for a win, cold steel for the rest. Its letters land one by one.
struct EmberResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome

    var body: some View {
        GeometryReader { proxy in
            EmberHeadline(text: word, size: proxy.size.width * 0.31, fill: outcome == .victory ? .gold : .cold, room: proxy.size.width, lean: -5, align: .center, fall: EmberFall(start: 0.26, step: 0.06))
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(word).accessibilityAddTraits(.isHeader)
    }
}
