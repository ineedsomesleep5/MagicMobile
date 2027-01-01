import SwiftUI

/// The draft's three boosters on the inn's long counter, between two lanterns; the title is cut into the counter's front.
struct InnPackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View {
        // The painting, 390 by 487.5: the board's top from 295 to 378, its front from 412 down.
        let k = size.width / 390, drop = 18 * k, tall = 487.5 * k
        let foot = tall * 0.735 + size.height + drop - tall, front = 487.5 * 0.155 * k - drop
        ZStack(alignment: .top) {
            InnStyle.night
            Image("inn-bar").resizable().frame(width: size.width, height: tall).offset(y: size.height + drop - tall).accessibilityHidden(true)
            Ellipse().fill(RadialGradient(colors: [.black.opacity(0.9), .black.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 150 * k))
                .frame(width: 300 * k, height: 300 * k).scaleEffect(y: 0.13).offset(y: foot - 158 * k)
            model.fan.frame(width: size.width, height: foot - top * 0.55).offset(y: top * 0.55 + 6)
            Text(model.title).font(InnStyle.font(.title, 30)).foregroundStyle(InnStyle.gilt).lineLimit(1).minimumScaleFactor(0.6)
                .shadow(color: .black.opacity(0.95), radius: 1, y: -1).shadow(color: .black.opacity(0.7), radius: 2.5, y: 1)
                .padding(.horizontal, 20).frame(width: size.width, height: front).offset(y: size.height - front).accessibilityAddTraits(.isHeader)
        }
        .frame(width: size.width, height: size.height, alignment: .top).clipped()
        // The counter's front goes over into the page's own planks.
        .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 22) } }
    }
}
