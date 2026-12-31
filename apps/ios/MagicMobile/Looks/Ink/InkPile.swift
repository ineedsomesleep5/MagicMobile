import SwiftUI

/// Library, graveyard and exile in Ink: real cards lying a little askew, the number outlined on the top corner that shows when
/// piles overlap. An exiled card is grey and cut through.
struct InkPile: View {
    let model: LookPileModel

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: model.size.width * 0.07) }

    var body: some View {
        ZStack {
            if model.count == 0 {
                InkSlab(cut: 3, rise: 1).stroke(Color(hex: InkStyle.bone).opacity(0.28), lineWidth: 1.5)
            } else {
                shape.fill(Color(hex: InkStyle.ink).opacity(0.6)).offset(x: 2, y: 4)
                ForEach(Array(stride(from: min(model.count - 1, 2), to: 0, by: -1)), id: \.self) { sheet in
                    shape.fill(Color(hex: 0x3A3742)).overlay(shape.strokeBorder(Color(hex: InkStyle.ink), lineWidth: 1))
                        .offset(x: CGFloat(sheet) * 2, y: -CGFloat(sheet))
                }
                top
            }
        }
        .frame(width: model.size.width, height: model.size.height)
        .rotationEffect(.degrees(model.kind == .graveyard ? -5 : model.kind == .exile ? 4 : 0))
        .overlay(alignment: model.viewer ? .topLeading : .topTrailing) {
            if model.count > 0 { InkOutlined(text: "\(model.count)", size: 18).offset(x: model.viewer ? -8 : 8, y: -3) }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var top: some View {
        switch model.kind {
        case .library:
            if let card = model.top {
                picture(card, zone: "Library")
            } else if let sleeve = model.sleeve {
                SleeveFace(season: sleeve).clipShape(shape)
            } else {
                ArenaCardBack()
            }
        case .graveyard:
            if let card = model.top { picture(card, zone: "Graveyard") } else { ArenaCardBack() }
        case .exile:
            Group {
                if let card = model.top { picture(card, zone: "Exile") } else { ArenaCardBack() }
            }
            .saturation(0)
            .overlay {
                InkCut().stroke(Color(hex: InkStyle.ink), lineWidth: 3)
            }
            .clipShape(shape)
        }
    }

    private func picture(_ card: ZoneCard, zone: String) -> some View {
        CardTile(card: card, selected: false, zoneName: zone, width: model.size.width, height: model.size.height, ignoreTappedRotation: true)
            .id(card.instanceId)
            .allowsHitTesting(false)
    }
}

private struct InkCut: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.12))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - rect.height * 0.12))
        }
    }
}
