import SwiftUI

/// The draft's first page is a cover: its name across the page, the three boosters standing in front of it in the light of their own foil.
struct ModernPackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View {
        // Clear of the back button and the clock.
        let head = top + 46, room = size.height - head
        var name = ModernMasthead(model.title, room: size.width - 40, tallest: room * 0.37)
        for index in name.lines.indices { name.lines[index].baseline += head }
        let last = name.lines.last ?? ModernLine(text: "", size: 0, baseline: head)
        // The boosters take all that is left and stand over the foot of the name. Their pouches fill 76 percent of the scene.
        let foot = size.height - 20, shown = (foot - last.baseline + last.size * 0.69 * 0.14) / 0.76, fan = min(size.width * 0.76, shown)
        let place = CGRect(x: 0, y: foot - fan * 0.88, width: size.width, height: fan)
        return ZStack(alignment: .topLeading) {
            light(place)
            ForEach(Array(name.lines.enumerated()), id: \.offset) { _, line in line.view(from: 18, fill: ModernStyle.accentFill(0xF2DCAE)) }
            Ellipse().fill(RadialGradient(colors: [.black.opacity(0.85), .black.opacity(0)], center: .center, startRadius: 0, endRadius: size.width * 0.36))
                .frame(width: size.width * 0.96, height: 34).offset(x: size.width * 0.02, y: foot - 20)
            model.fan.frame(width: place.width, height: place.height).offset(x: place.minX, y: place.minY)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
        .accessibilityElement(children: .ignore).accessibilityLabel(model.title).accessibilityAddTraits(.isHeader)
    }

    /// Each booster's own colour on the page behind it.
    private func light(_ place: CGRect) -> some View {
        ZStack {
            ForEach(Array(model.items.prefix(3).enumerated()), id: \.element.id) { index, item in
                let side = CGFloat(index) - CGFloat(min(3, model.items.count) - 1) / 2, reach = size.width * 1.1
                RadialGradient(colors: [item.look.foil.0.opacity(0.95), item.look.foil.0.opacity(0.4), item.look.foil.0.opacity(0)], center: .center, startRadius: 0, endRadius: reach / 2)
                    .frame(width: reach, height: reach).position(x: size.width * (0.5 + side * 0.44), y: place.midY)
            }
        }
        .frame(width: size.width, height: size.height)
        .mask(LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0), .init(color: .black, location: 0.45), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }
}
