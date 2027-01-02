import SwiftUI

/// The table: one green felt that runs off both sides, firelight from the lower left and moonlight from the upper right, an oak rail
/// at the head and one at the foot. One painted picture, stretched only in its plain middle, so the rails keep their shape on every
/// phone. The candle on your side is a real one (Inn3D.swift).
struct InnTable: View {
    let model: LookTableModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    /// The painting is 390 by 844. The rail above and the candle's corner with the rail below stay as they are.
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
                candle(proxy.size, zoom: zoom)
                turn(seam: proxy.size.height > 0 ? model.seam / proxy.size.height : 0.45)
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// It stands at the left over the foot rail, seen from above like the cards round it: seen from the side it seemed to float (Caleb,
    /// 2027-01-01). On its side the phone shows the whole table, and the candle smaller.
    private func candle(_ size: CGSize, zoom: CGFloat) -> some View {
        let wide = size.width > size.height, zoom = wide ? size.width * 0.000734 : zoom
        let foot = wide ? CGPoint(x: size.width * 0.033, y: size.height * 0.778) : CGPoint(x: 39 * zoom, y: size.height - 149 * zoom)
        return ZStack(alignment: .topLeading) {
            Inn3DGlow(.board, picture: Inn3DLight.halo, strength: 0.42).frame(width: 190 * zoom, height: 190 * zoom).offset(x: foot.x - 95 * zoom, y: foot.y - 95 * zoom).blendMode(.plusLighter)
            // The dish keeps the light off the cloth right under it.
            Ellipse().fill(Color(hex: 0x04120A, opacity: 0.62)).frame(width: 58 * zoom, height: 56 * zoom).blur(radius: 7 * zoom).offset(x: foot.x - 26.5 * zoom, y: foot.y - 24 * zoom)
            Ellipse().fill(Color(hex: 0x020805, opacity: 0.9)).frame(width: 50 * zoom, height: 48 * zoom).blur(radius: 1.8 * zoom).offset(x: foot.x - 24.2 * zoom, y: foot.y - 22.6 * zoom)
            Inn3D(.board, zoom: zoom).offset(x: foot.x - 42 * zoom, y: foot.y - 62 * zoom)
        }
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
