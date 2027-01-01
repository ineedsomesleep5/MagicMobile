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

    /// It stands at the left over the foot rail, where the painter had it; on its side the phone shows the whole table, and the candle smaller.
    private func candle(_ size: CGSize, zoom: CGFloat) -> some View {
        let wide = size.width > size.height, zoom = wide ? size.width * 0.000734 : zoom
        let foot = wide ? CGPoint(x: size.width * 0.033, y: size.height * 0.778) : CGPoint(x: 37 * zoom, y: size.height - 140 * zoom)
        return ZStack(alignment: .topLeading) {
            Inn3DGlow(.board, picture: Inn3DLight.board).frame(width: 186.67 * zoom, height: 186.67 * zoom).offset(x: foot.x - 37 * zoom, y: foot.y - 124 * zoom).blendMode(.plusLighter)
            // The dish keeps the light off the cloth.
            Ellipse().fill(Color(hex: 0x04120A, opacity: 0.55)).frame(width: 70 * zoom, height: 58 * zoom).blur(radius: 9 * zoom).offset(x: foot.x - 29 * zoom, y: foot.y - 18 * zoom)
            Ellipse().fill(Color(hex: 0x020805, opacity: 0.7)).frame(width: 50 * zoom, height: 36 * zoom).blur(radius: 3.5 * zoom).offset(x: foot.x - 23 * zoom, y: foot.y - 12 * zoom)
            Inn3D(.board, zoom: zoom).offset(x: foot.x - 43 * zoom, y: foot.y - 73 * zoom)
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
