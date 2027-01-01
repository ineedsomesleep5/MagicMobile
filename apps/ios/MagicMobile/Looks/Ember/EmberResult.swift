import SwiftUI

/// The end of a game in two colours, orange and near black, with the card that decided it in full colour before the light. A defeat is the
/// same scene gone cold and grey, and still.
struct EmberResultGround: View {
    let model: LookResultModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    private var won: Bool { model.outcome == .victory }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, middle = CGPoint(x: size.width / 2, y: size.height * 0.36), dark = Color(hex: won ? 0x17060C : 0x0A0E1A)
            ZStack(alignment: .topLeading) {
                RadialGradient(stops: won ? [.init(color: Color(hex: 0xFFC02E), location: 0), .init(color: Color(hex: 0xFF6A12), location: 0.45), .init(color: Color(hex: 0xE22A08), location: 1)]
                                   : [.init(color: Color(hex: 0x8C9CB8), location: 0), .init(color: Color(hex: 0x4A5A78), location: 0.45), .init(color: Color(hex: 0x27324A), location: 1)],
                               center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: size.height * 0.62)
                EmberRays(middle: middle, color: dark, strength: won ? 1 : 0.75, count: 20, fill: 0.45, even: true)
                RadialGradient(stops: [.init(color: Color(hex: won ? 0xFFF6D8 : 0xC7D3E6, opacity: won ? 1 : 0.6), location: 0), .init(color: Color(hex: won ? 0xFFC24A : 0x8496B4, opacity: won ? 0.95 : 0.4), location: 0.5), .init(color: Color(hex: won ? 0xFF8A1E : 0x4A5A78, opacity: 0), location: 1)], center: .center, startRadius: 0, endRadius: size.width * 0.52)
                    .frame(width: size.width * 1.05, height: size.width * 1.05).position(middle)
                EmberHero(commander: model.figure, colors: [], size: size, foot: size.height * 0.66, high: size.height * 0.57, card: model.card, pool: false)
                    .saturation(won ? 1 : 0.18).colorMultiply(won ? .white : Color(hex: 0xC4D2EE))
                    .scaleEffect(model.landed || reduceMotion || !won ? 1 : 1.07, anchor: UnitPoint(x: 0.5, y: 0.5))
                LinearGradient(stops: [.init(color: dark.opacity(0), location: 0.48), .init(color: dark.opacity(0.92), location: 0.64), .init(color: dark, location: 0.72)], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }
}

struct EmberResultWord: View {
    let word: String
    let outcome: LookResultModel.Outcome

    var body: some View {
        EmberLine(text: word, size: 82, fill: outcome == .victory ? .gold : .cold, edge: 0.13, align: .center).frame(height: 92).padding(.horizontal, 14)
            .accessibilityElement(children: .ignore).accessibilityLabel(word).accessibilityAddTraits(.isHeader)
    }
}
