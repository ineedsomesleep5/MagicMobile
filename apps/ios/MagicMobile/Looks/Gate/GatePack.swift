import SwiftUI

/// The draft's 3D boosters in this world (LookPackStage): they stand on the landing at the top of the white steps, the whole gate open
/// behind them, and its light falls past them down the stone.
struct GatePackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat

    /// The painting is 1200 by 1400; the packs stand at 0.775 of its height, the steps begin at 0.81.
    private static let ratio: CGFloat = 1400.0 / 1200, stand: CGFloat = 0.775, steps: CGFloat = 0.815

    var body: some View {
        // The steps stand at the foot of the frame; a low frame loses sky, never the floor.
        let tall = max(size.width * Self.ratio, size.height), wide = tall / Self.ratio, up = size.height - tall
        let stand = up + tall * Self.stand, roof = max(8, top - 22)
        ZStack(alignment: .top) {
            Image("gate-landing").resizable().interpolation(.high).frame(width: wide, height: tall).offset(y: up)
                .frame(width: size.width, height: size.height, alignment: .top)
            shadows.frame(width: size.width, height: 40).padding(.top, stand - 18)
            model.fan.frame(width: size.width, height: stand - roof + 12).padding(.top, roof)
            Text(model.title).font(GateStyle.font(.title, size: 35)).foregroundStyle(GateStyle.ink).lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 20)
                .background { Ellipse().fill(Color(hex: 0xFFF8E6, opacity: 0.85)).padding(.horizontal, -24).padding(.vertical, -8).blur(radius: 14) }
                .frame(width: size.width, height: size.height - (up + tall * Self.steps) - 6)
                .padding(.top, up + tall * Self.steps)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipped()
        .overlay(alignment: .bottom) { GateLintel().offset(y: 6) }
    }

    /// The light is behind them: their shadows fall forward.
    private var shadows: some View {
        GeometryReader { proxy in
            ForEach(0..<3, id: \.self) { at in
                let middle = at == 1
                Ellipse().fill(Color(hex: 0x6B4A22, opacity: middle ? 0.6 : 0.42))
                    .frame(width: proxy.size.width * (middle ? 0.36 : 0.32), height: middle ? 24 : 18)
                    .position(x: proxy.size.width * (0.5 + CGFloat(at - 1) * 0.24), y: middle ? 22 : 15).blur(radius: 7)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
