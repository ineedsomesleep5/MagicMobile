import SwiftUI

/// The draft's first page: the midnight cloth is laid out on the paper, the sun rises behind the boosters that stand on it, and the
/// title is stitched into its foot. The clock and the back button keep to the paper.
struct ArcanaPackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        let cloth = size.height - top, title: CGFloat = 52, fan = CGRect(x: 0, y: top + 4, width: size.width, height: cloth - title - 26), sun = min(size.width * 1.12, fan.height * 1.42)
        ZStack(alignment: .top) {
            ArcanaCloth(width: size.width, runner: true).padding(.top, top)
            ZStack {
                RadialGradient(colors: [Color(hex: ArcanaStyle.sunlight, opacity: 0.5), Color(hex: ArcanaStyle.sunlight, opacity: 0)], center: .center, startRadius: sun * 0.2, endRadius: sun * 0.62)
                Image("arcana-sun").resizable().interpolation(.high).frame(width: sun, height: sun)
            }
            .frame(width: size.width * 1.4, height: sun * 1.3).mask { LinearGradient(stops: [.init(color: .black, location: 0.74), .init(color: .clear, location: 0.88)], startPoint: .top, endPoint: .bottom) }
            .offset(y: fan.midY - sun * 0.65 - fan.height * 0.03)
            .frame(width: size.width, height: size.height, alignment: .top)
            .mask { ArcanaHem(closed: true, runner: true).padding(.top, top + 7).padding(.bottom, 5) }
            .allowsHitTesting(false)
            // What they stand on: a long soft shadow on the cloth.
            Ellipse().fill(Color(hex: ArcanaStyle.shade, opacity: 0.7)).frame(width: min(size.width * 0.8, fan.height * 1.25), height: 26).blur(radius: 9)
                .offset(y: fan.maxY - fan.height * 0.08 - 13).allowsHitTesting(false)
            model.fan.frame(width: fan.width, height: fan.height).offset(y: fan.minY)
            Image(uiImage: ArcanaArt.paperDisc(38, scale: scale)).padding(-ArcanaArt.edge).frame(width: 48, height: 48).padding(.leading, 10).frame(maxWidth: .infinity, alignment: .leading).offset(y: top + 2)
            HStack(spacing: 11) {
                star
                ArcanaStyle.words(model.title, .title, 32).foregroundStyle(Color(hex: ArcanaStyle.cloth)).lineLimit(1).minimumScaleFactor(0.55).accessibilityLabel(model.title).accessibilityAddTraits(.isHeader)
                    .shadow(color: Color(hex: ArcanaStyle.night), radius: 3)
                star
            }
            .padding(.horizontal, 18).frame(width: size.width, height: title).offset(y: size.height - title - 15)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private var star: some View { ArcanaStar().fill(Color(hex: ArcanaStyle.foilLight)).frame(width: 15, height: 15).accessibilityHidden(true) }
}
