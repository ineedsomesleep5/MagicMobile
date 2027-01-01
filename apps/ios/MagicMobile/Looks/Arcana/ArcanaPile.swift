import SwiftUI

/// Library, graveyard and exile in Arcana: three small cards side by side on the cloth, how many on a paper chip at the foot of each. The
/// library shows the pack's own back on a thick stack, the graveyard its top card in full colour. An exiled card lies in moonlight: its
/// colours are gone and a silver ring of light stands on it.
struct ArcanaPile: View {
    let model: LookPileModel
    @Environment(\.displayScale) private var scale

    /// Drawn on a slot of 36 by 50.
    private var unit: CGFloat { model.size.width / 36 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 2.5 * unit) }
    private var exile: Bool { model.kind == .exile }

    var body: some View {
        ZStack { if model.count > 0 { pile } else { empty } }
            .frame(width: model.size.width, height: model.size.height)
            .accessibilityHidden(true)
    }

    private var pile: some View {
        ZStack {
            ModernHalo(corner: 3 * unit, blur: 5, color: Color(hex: ArcanaStyle.shade, opacity: 0.65)).offset(y: 2.5)
            if !exile, model.count > 1 {
                ForEach([2, 1], id: \.self) { index in
                    if model.kind == .library || index == 1 { shape.fill(Color(hex: index == 1 ? 0xE9DFCA : 0xBFB297)).offset(x: CGFloat(index) * 1.2 * unit, y: CGFloat(index) * 1.2 * unit) }
                }
            }
            card.frame(width: model.size.width, height: model.size.height)
                .overlay { if exile { moonlight } else { shape.strokeBorder(Color(hex: 0x05081C), lineWidth: 0.5) } }
        }
        // Full size on both sides, so that it is read from the same distance: it stands over the foot and may hang below it.
        .overlay(alignment: .bottom) {
            Image(uiImage: ArcanaArt.chip("\(model.count)", .paper, height: (17 * max(unit, 0.94)).rounded(), scale: scale)).fixedSize().frame(height: 17 * unit).offset(y: 5 * unit)
        }
    }

    private var moonlight: some View {
        ZStack {
            shape.fill(Color(hex: 0x24357F, opacity: 0.45))
            shape.strokeBorder(Color(hex: 0xC9D6FF), lineWidth: 1.25 * unit)
            Image(uiImage: ArcanaArt.moon((15 * unit).rounded(), share: 0.2, scale: scale)).padding(-ArcanaArt.edge).offset(y: -7 * unit)
        }
    }

    @ViewBuilder private var card: some View {
        if let top = model.top {
            CardTile(card: top, selected: false, zoneName: exile ? "Exile" : model.kind == .library ? "Library" : "Graveyard",
                     width: model.size.width, height: model.size.height, ignoreTappedRotation: true)
                .id(top.instanceId)
                .allowsHitTesting(false)
                .saturation(exile ? 0.1 : 1)
                .clipShape(shape)
        } else if let sleeve = model.sleeve {
            SleeveFace(season: sleeve).clipShape(shape)
        } else {
            ArenaCardBack()
        }
    }

    private var empty: some View { shape.strokeBorder(Color(hex: ArcanaStyle.foilLine, opacity: 0.28), lineWidth: 1) }
}
