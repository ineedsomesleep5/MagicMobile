import SwiftUI

/// Library, graveyard and exile in Ink: three whole cards side by side, each with its number large on a cut of ink across its foot.
/// The library shows Ink's back, the graveyard the last card's art, and an exiled card is grey and cut in two.
struct InkPile: View {
    let model: LookPileModel

    private var size: CGSize { model.size }
    private var shape: InkSlab { InkSlab(cut: size.width * 0.05, rise: size.width * 0.03) }
    private var foot: CGFloat { size.height * 0.36 }

    var body: some View {
        ZStack {
            if model.count == 0 {
                shape.stroke(Color(hex: InkStyle.bone, opacity: 0.26), lineWidth: 1.5)
            } else {
                shape.fill(Color(hex: InkStyle.ink, opacity: 0.55)).offset(x: 2, y: 3)
                // The cards under it, as the edges of a stack of paper.
                ForEach(Array(stride(from: min(model.count - 1, 2), to: 0, by: -1)), id: \.self) { sheet in
                    shape.fill(Color(hex: sheet == 1 ? 0xB3AC9F : 0x6A6560)).overlay(shape.strokeBorder(Color(hex: InkStyle.ink), lineWidth: 1))
                        .offset(x: CGFloat(sheet) * 1.4, y: -CGFloat(sheet) * 1.4)
                }
                top
                count.frame(width: size.width, height: size.height, alignment: .bottom)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }

    private var count: some View {
        Text("\(model.count)").font(InkStyle.font(.display, foot * 0.92)).monospacedDigit().foregroundStyle(Color(hex: InkStyle.bone))
            .lineLimit(1).minimumScaleFactor(0.6)
            .frame(width: size.width + 4, height: foot)
            .background(InkSlab(cut: 3, rise: 2).fill(Color(hex: InkStyle.ink)))
            .offset(y: 2)
    }

    @ViewBuilder private var top: some View {
        switch model.kind {
        case .library:
            // Its figure stands over the number.
            if let sleeve = model.sleeve { SleeveFace(season: sleeve).clipShape(shape) } else { InkCardBack(lifted: true) }
        case .graveyard:
            face.clipShape(shape).overlay(shape.strokeBorder(Color(hex: InkStyle.bone), lineWidth: 1.5))
        case .exile:
            // The blade went through: the halves have slid apart and the table shows between them.
            ZStack {
                half(upper: true).offset(x: -1.5, y: -1.5)
                half(upper: false).offset(x: 1.5, y: 1)
            }
            .grayscale(1)
        }
    }

    @ViewBuilder private var face: some View {
        if let card = model.top {
            TavernArtCrop(card: card, zoneName: "Graveyard", tagReserve: 0).frame(width: size.width, height: size.height).clipped().id(card.instanceId)
        } else {
            InkCardBack(lifted: true)
        }
    }

    private func half(upper: Bool) -> some View {
        let cut = InkHalf(upper: upper)
        return face.clipShape(shape).overlay(shape.strokeBorder(Color(hex: InkStyle.bone), lineWidth: 1.5)).clipShape(cut)
    }
}

/// One side of a card cut from its upper right to its lower left, over the number on its foot.
private struct InkHalf: Shape {
    let upper: Bool

    func path(in rect: CGRect) -> Path {
        let high = CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.12), low = CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.56)
        return Path { path in
            path.addLines(upper ? [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), high, low]
                                : [high, CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY), low])
            path.closeSubpath()
        }
    }
}
