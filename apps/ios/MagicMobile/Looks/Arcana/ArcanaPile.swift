import SwiftUI

/// Library, graveyard and exile in Arcana: small real cards at the edge of the cloth, each with a paper chip on its inner side where
/// the next pile leaves it free. An exiled card lies across, its colours gone.
struct ArcanaPile: View {
    let model: LookPileModel
    @Environment(\.displayScale) private var scale

    /// Drawn on a slot of 36 by 50.
    private var unit: CGFloat { model.size.width / 36 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 3 * unit) }
    /// Toward the middle of the table.
    private var inner: CGFloat { model.viewer ? -1 : 1 }
    /// Their exile lies beside the other two, small enough to stay clear of the hand; yours is the last of the column.
    private var beside: Bool { model.kind == .exile && !model.viewer }

    var body: some View {
        ZStack {
            if model.count > 0 { pile } else if model.kind != .exile { empty }
        }
        .frame(width: model.size.width, height: model.size.height)
        .accessibilityHidden(true)
    }

    private var pile: some View {
        ZStack {
            ModernHalo(corner: 3 * unit, blur: 6, color: Color(hex: ArcanaStyle.shade, opacity: 0.6)).offset(x: 1.5, y: 3).scaleEffect(x: lying ? 1.36 : 1, y: lying ? 0.72 : 1)
            if model.kind == .library, model.count > 1 {
                ForEach([2, 1], id: \.self) { index in
                    shape.fill(Color(hex: index == 1 ? 0xE9DFCA : 0xCFC3AA)).offset(x: -inner * CGFloat(index) * 1.5 * unit, y: CGFloat(index) * 1.5 * unit)
                }
            }
            card
                .frame(width: model.size.width, height: model.size.height)
                .overlay(shape.strokeBorder(Color(hex: 0x05081C), lineWidth: 0.5))
                .rotationEffect(.degrees(lying ? -90 : model.kind == .graveyard ? -5 : 0))
        }
        .scaleEffect(beside ? 0.76 : 1)
        // The outer end of a card lying across runs off the screen.
        .offset(x: beside ? 5 * unit : lying ? -inner * 7 * unit : 0, y: lying && !beside ? -5 * unit : 0)
        .overlay {
            Image(uiImage: ArcanaArt.chip("\(model.count)", .paper, height: (18 * unit).rounded(), scale: scale))
                .fixedSize()
                .offset(x: beside ? 5 * unit : inner * 13 * unit, y: beside ? 13 * unit : -10 * unit)
        }
    }

    private var lying: Bool { model.kind == .exile }

    @ViewBuilder private var card: some View {
        if let top = model.top {
            CardTile(card: top, selected: false, zoneName: model.kind == .exile ? "Exile" : model.kind == .library ? "Library" : "Graveyard",
                     width: model.size.width, height: model.size.height, ignoreTappedRotation: true)
                .id(top.instanceId)
                .allowsHitTesting(false)
                .saturation(lying ? 0.35 : 1)
                .overlay { if lying { shape.fill(Color(hex: ArcanaStyle.night, opacity: 0.25)) } }
        } else if let sleeve = model.sleeve {
            SleeveFace(season: sleeve).clipShape(shape)
        } else {
            ArenaCardBack()
        }
    }

    private var empty: some View { shape.strokeBorder(Color(hex: ArcanaStyle.foilLine, opacity: 0.3), lineWidth: 1) }
}
