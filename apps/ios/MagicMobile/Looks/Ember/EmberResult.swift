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
        GeometryReader { proxy in
            scene(proxy.size, model.aside.map { EmberResultPlan.beside($0.words, in: proxy.size) } ?? EmberResultPlan(size: proxy.size, above: max(safeArea.insets.top, proxy.safeAreaInsets.top), numbers: model.numbers ?? proxy.size.height * 0.7).scene)
        }
    }

    private func scene(_ size: CGSize, _ plan: EmberScene) -> some View {
        let middle = model.aside?.spot ?? CGPoint(x: size.width / 2, y: size.height * 0.4), side = max(size.height * 1.7, size.width * 1.5), glow = min(size.width, size.height)
        return ZStack(alignment: .topLeading) {
            RadialGradient(stops: won ? [.init(color: Color(hex: 0xFFD24A), location: 0), .init(color: Color(hex: 0xF0561B), location: 0.34), .init(color: Color(hex: 0x8E1160), location: 0.62), .init(color: Color(hex: 0x1B0A33), location: 1)]
                                     : [.init(color: Color(hex: 0x8E9BD0), location: 0), .init(color: Color(hex: 0x3D4788), location: 0.34), .init(color: Color(hex: 0x241C52), location: 0.62), .init(color: Color(hex: EmberStyle.ink), location: 1)],
                           center: UnitPoint(x: middle.x / size.width, y: middle.y / size.height), startRadius: 0, endRadius: max(size.height, size.width) * 0.7)
            EmberRays(middle: CGPoint(x: side / 2, y: side / 2), color: Color(hex: won ? 0xFFE66B : 0xAEBBEA), strength: won ? 0.55 : 0.26, fill: 0.46, other: Color(hex: won ? EmberStyle.magenta : 0x1B1446))
                .frame(width: side, height: side).rotationEffect(.degrees(turned || reduceMotion ? 20 : 0)).position(middle)
                .frame(width: size.width, height: size.height).clipped()
            RadialGradient(colors: [Color(hex: won ? 0xFFFBE4 : 0xD3DCFA, opacity: won ? 0.9 : 0.4), Color(hex: won ? 0xFFD24A : 0x8E9BD0, opacity: 0)], center: .center, startRadius: 0, endRadius: glow * 0.46)
                .frame(width: glow, height: glow).position(middle)
            EmberHero(commander: model.figure, colors: [], scene: plan, card: model.card, against: !won, reach: 9, from: CGSize(width: 0, height: won ? 450 : 0), pace: 1)
                .saturation(won ? 1 : 0.35)
            let dark = Gradient(stops: [.init(color: Color(hex: EmberStyle.ink, opacity: 0), location: 0), .init(color: Color(hex: EmberStyle.ink, opacity: 0.93), location: 0.36), .init(color: Color(hex: EmberStyle.ink), location: 1)])
            if let words = model.aside?.words {
                LinearGradient(gradient: dark, startPoint: .leading, endPoint: .trailing).frame(width: size.width - words.minX + 60, height: size.height).offset(x: words.minX - 60)
            } else {
                LinearGradient(gradient: dark, startPoint: .top, endPoint: .bottom).frame(width: size.width, height: size.height - plan.free.maxY + 20).offset(y: plan.free.maxY - 20)
            }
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

/// The word, over the figure's head (`EmberResultPlan`), which also turns it: gold for a win, cold steel for the rest.
struct EmberResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome

    var body: some View {
        GeometryReader { proxy in
            EmberHeadline(text: word, size: proxy.size.width * 0.31, fill: outcome == .victory ? .gold : .cold, room: proxy.size.width, lean: 0, align: .center)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(word).accessibilityAddTraits(.isHeader)
    }
}
