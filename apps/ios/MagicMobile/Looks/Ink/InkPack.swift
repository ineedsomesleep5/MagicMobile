import SwiftUI

/// The draft's first page as a splash: the bright field, a burst of ink, the three boosters standing in it with their hard shadow, and
/// the page's name huge across the foot (LookPackStage).
struct InkPackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat
    @Environment(\.inkTint) private var tint

    private static let slope: CGFloat = 0.08

    var body: some View {
        let w = size.width, h = size.height, ink = Color(hex: InkStyle.ink)
        let word = InkShout.fit(model.title, width: w - 36, height: 92, tall: min(68, w * 0.17), edge: 5, most: 2)
        let foot = word.height + w * Self.slope / 2
        // The name's upper edge lies over the packs' lowest seam, as a cover's title does.
        let room = max(120, h - top - foot + 16)
        ZStack(alignment: .topLeading) {
            Color(hex: InkStyle.accent(tint))
            Image("ink-halftone").resizable().foregroundStyle(ink.opacity(0.3)).frame(width: w, height: w / 3).offset(y: h - foot - w / 3)
            Image("ink-burst").resizable().foregroundStyle(ink).frame(width: w * 1.3, height: max(w * 1.45, h * 1.15)).offset(x: -w * 0.16, y: top - w * 0.24)
            shadows(room: room, width: w).offset(x: 9, y: top + 11)
            model.fan.frame(width: w, height: room).offset(y: top)
            InkCap(above: top, width: w)
            ZStack(alignment: .bottom) {
                VStack(spacing: -1) {
                    Image("ink-sheet-edge").resizable().frame(width: w + 8, height: 44)
                    Rectangle().frame(width: w + 8, height: foot)
                }
                .foregroundStyle(ink).offset(y: 30)
                InkShout(fit: word, edge: 5, drop: 4).fixedSize().frame(width: w - 18, alignment: .leading).padding(.bottom, w * Self.slope / 2 - 7)
            }
            .frame(width: w, height: h, alignment: .bottom).modifier(InkClimb(slope: Self.slope))
            .accessibilityElement().accessibilityLabel(model.title).accessibilityAddTraits(.isHeader)
        }
        .frame(width: w, height: h, alignment: .topLeading).clipped()
    }

    /// The packs' shapes as the fan stands at rest, in flat ink.
    private func shadows(room: CGFloat, width: CGFloat) -> some View {
        let pack = CGSize(width: room * 0.45, height: room * 0.74)
        return ZStack {
            ForEach(-1..<2) { side in
                InkSlab(cut: 2, rise: 1).fill(Color(hex: InkStyle.ink)).frame(width: pack.width, height: pack.height)
                    .rotationEffect(.degrees(Double(side) * 11)).offset(x: CGFloat(side) * room * 0.34, y: abs(CGFloat(side)) * 8)
            }
        }
        .frame(width: width, height: room)
    }
}
