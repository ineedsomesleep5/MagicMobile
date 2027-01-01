import SwiftUI

/// The table: one green felt that runs off both sides, firelight from the lower left and moonlight from the upper right, an oak rail
/// at the head and one at the foot. One painted picture, stretched only in its plain middle, so rails and candle keep their shape on
/// every phone.
struct InnTable: View {
    let model: LookTableModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    /// The painting is 390 by 844. The rail above and the candle with the rail below stay as they are.
    private static let drawn: CGFloat = 390, head: CGFloat = 62, foot: CGFloat = 206

    var body: some View {
        GeometryReader { proxy in
            let zoom = max(proxy.size.width / Self.drawn, 0.1)
            ZStack(alignment: .topLeading) {
                Color(hex: 0x174A36)
                if proxy.size.width > proxy.size.height {
                    Image("inn-table-wide").resizable().frame(width: proxy.size.width, height: proxy.size.height)
                } else {
                    Image("inn-table")
                        .resizable(capInsets: EdgeInsets(top: Self.head, leading: 0, bottom: Self.foot, trailing: 0), resizingMode: .stretch)
                        .frame(width: Self.drawn, height: max(proxy.size.height / zoom, Self.head + Self.foot + 1))
                        .scaleEffect(zoom, anchor: .topLeading)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                }
                turn(seam: proxy.size.height > 0 ? model.seam / proxy.size.height : 0.45)
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The half that waits lies a little darker.
    private func turn(seam: CGFloat) -> some View {
        let from = max(0, seam - 0.12), to = min(1, seam + 0.12), dark = Color(hex: 0x03100B, opacity: 0.2)
        return ZStack {
            LinearGradient(stops: [.init(color: dark, location: from), .init(color: dark.opacity(0), location: to)], startPoint: .top, endPoint: .bottom)
                .opacity(model.yourTurn ? 1 : 0)
            LinearGradient(stops: [.init(color: dark.opacity(0), location: from), .init(color: dark, location: to)], startPoint: .top, endPoint: .bottom)
                .opacity(model.yourTurn ? 0 : 1)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: model.yourTurn)
    }
}
