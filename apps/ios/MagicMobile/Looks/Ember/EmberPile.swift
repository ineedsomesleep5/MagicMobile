import SwiftUI

/// A pile in Ember: a small upright card with its number over the foot. A library is our card back, a graveyard its last card, an exile
/// the same card gone violet and dim.
struct EmberPile: View {
    let model: LookPileModel

    private var unit: CGFloat { model.size.width / 36 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 3.2 * unit, style: .circular) }

    var body: some View {
        ZStack {
            if model.count > 0 { pile } else if model.kind != .exile {
                shape.fill(Color(hex: 0x05030A, opacity: 0.3)).overlay(shape.strokeBorder(Color(hex: 0xC9D2EC, opacity: 0.2), lineWidth: 1))
            }
        }
        .frame(width: model.size.width, height: model.size.height)
        .accessibilityHidden(true)
    }

    private var pile: some View {
        ZStack {
            ForEach((0..<(model.kind == .library ? min(3, (model.count + 24) / 25) : min(1, model.count - 1))).reversed(), id: \.self) { index in
                shape.fill(Color(hex: 0x3A2431)).overlay(shape.strokeBorder(Color(hex: EmberStyle.ink), lineWidth: 1)).offset(x: CGFloat(index + 1) * 1.2 * unit, y: CGFloat(index + 1) * -1.2 * unit)
            }
            top.frame(width: model.size.width, height: model.size.height).clipShape(shape)
                .overlay(shape.strokeBorder(rim, lineWidth: 1.4 * unit))
                .overlay(shape.inset(by: -1).stroke(Color(hex: EmberStyle.ink), lineWidth: 1.4))
        }
        .background { EmberGlow(outline: .card(corner: 3), size: model.size, kind: .glow(blur: 6, spread: 1), color: Color(hex: 0x03010A, opacity: 0.8)).offset(y: 2) }
        .overlay(alignment: .bottomTrailing) {
            EmberInk(text: "\(model.count)", size: 17 * unit, edge: 0.13, room: model.size.width - 3 * unit).padding(.trailing, 3 * unit).padding(.bottom, 4 * unit)
        }
    }

    private var rim: LinearGradient {
        switch model.kind {
        case .library: EmberStyle.blend([0xE0A244, 0x6A4420])
        case .graveyard: EmberStyle.blend([0xC9D2EC, 0x4B5068])
        case .exile: EmberStyle.blend([0xC9B2F0, 0x5B3F8E])
        }
    }

    @ViewBuilder private var top: some View {
        if model.kind != .library, let top = model.top {
            TavernArtCrop(card: top, zoneName: "", copyTag: false)
                .overlay { LinearGradient(colors: [Color(hex: model.kind == .exile ? 0x3B2468 : EmberStyle.ink, opacity: model.kind == .exile ? 0.45 : 0), Color(hex: EmberStyle.ink, opacity: 0.8)], startPoint: .top, endPoint: .bottom) }
        } else if let sleeve = model.sleeve {
            SleeveFace(season: sleeve)
        } else {
            EmberCardBack()
        }
    }
}
