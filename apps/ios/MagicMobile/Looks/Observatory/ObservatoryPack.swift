import SwiftUI

/// The draft's 3D boosters (LookPackStage): they stand inside the great brass orbit under the dome, lit from below, with planets on the
/// wire behind them. The orbit's near side passes in front of their feet.
struct ObservatoryPackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View {
        let words: CGFloat = 54, foot = size.height - words - 24
        let wide = min(size.width * 1.08, 620), high = wide * 381 / 1290, hoop = CGPoint(x: size.width / 2, y: foot - high * 0.364)
        let room = foot - top + 2
        ZStack(alignment: .topLeading) {
            RadialGradient(stops: [.init(color: Color(hex: 0x4E7BE0, opacity: 0.55), location: 0), .init(color: Color(hex: 0x24408E, opacity: 0.3), location: 0.5), .init(color: Color(hex: 0x0A1540, opacity: 0), location: 1)],
                           center: .center, startRadius: 0, endRadius: size.width * 0.62)
                .frame(width: size.width * 1.24, height: size.width * 1.24).position(x: size.width / 2, y: top + room * 0.5)
            ObservatoryOrbitWire(across: min(size.width * 0.66, room * 0.9), planets: [(.violet, 200), (.ice, 334)]).position(x: size.width / 2, y: top + room * 0.44)
            Image("observatory-orbit").resizable().interpolation(.high).frame(width: wide, height: high).position(hoop)
            // The lamp in the stand and the packs' own shadow on it.
            Ellipse().fill(RadialGradient(colors: [ObservatoryStyle.glow.opacity(0.6), ObservatoryStyle.glow.opacity(0)], center: .center, startRadius: 0, endRadius: wide * 0.36))
                .frame(width: wide * 0.8, height: high * 0.5).position(x: size.width / 2, y: foot - 10)
            Ellipse().fill(RadialGradient(colors: [ObservatoryStyle.shade.opacity(0.9), ObservatoryStyle.shade.opacity(0)], center: .center, startRadius: 0, endRadius: wide * 0.3))
                .frame(width: wide * 0.66, height: high * 0.2).position(x: size.width / 2, y: foot - 4)
            model.fan.frame(width: size.width, height: room).position(x: size.width / 2, y: top + room / 2)
            Image("observatory-orbit").resizable().interpolation(.high).frame(width: wide, height: high)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.62), .init(color: .black, location: 0.7)], startPoint: .top, endPoint: .bottom))
                .shadow(color: ObservatoryStyle.shade.opacity(0.8), radius: 6, y: 5).position(hoop).allowsHitTesting(false)
            Text(model.title).font(ObservatoryStyle.titleFont(35)).foregroundStyle(ObservatoryStyle.title).lineLimit(1).minimumScaleFactor(0.5)
                .shadow(color: ObservatoryStyle.shade.opacity(0.9), radius: 4, y: 1).accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 20).frame(width: size.width, height: 46).offset(y: size.height - 46)
        }
        .frame(width: size.width, height: size.height)
    }
}
