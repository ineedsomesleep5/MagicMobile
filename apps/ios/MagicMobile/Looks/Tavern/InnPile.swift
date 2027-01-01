import SwiftUI

/// A pile: one upright card that fills its slot, how many large on its foot. The library shows the inn's back and the edges of the
/// cards under it, a graveyard its top card, exile the same drained of its colour behind a violet rim.
struct InnPile: View {
    let model: LookPileModel

    /// Drawn on a slot of 36 by 50.
    private var unit: CGFloat { model.size.width / 36 }
    private var exile: Bool { model.kind == .exile }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 3.5 * unit, style: .continuous) }

    var body: some View {
        ZStack {
            if model.count > 0 { pile } else if !exile { shape.strokeBorder(InnStyle.ink.opacity(0.2), lineWidth: 0.75) }
        }
        .frame(width: model.size.width, height: model.size.height)
        .accessibilityHidden(true)
    }

    private var pile: some View {
        ZStack(alignment: .bottom) {
            InnLight(outline: .land(corner: 3.5 * unit), size: model.size, kind: .glow(blur: 6), color: .black.opacity(0.55)).offset(y: 3)
            if model.kind == .library {
                // The other cards' edges, more of them in a full library.
                ForEach((0..<min(3, (model.count + 24) / 25)).reversed(), id: \.self) { index in
                    shape.fill(Color(hex: 0xD9C294)).overlay(shape.strokeBorder(InnStyle.outline, lineWidth: 0.75)).offset(y: CGFloat(index + 1) * 1.2 * unit)
                }
            }
            top.frame(width: model.size.width, height: model.size.height)
                .overlay { LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: InnStyle.night.opacity(model.kind == .library ? 0.55 : 0.82), location: 1)], startPoint: .top, endPoint: .bottom) }
                .clipShape(shape)
                .overlay(shape.strokeBorder(exile ? InnStyle.exile : InnStyle.outline, lineWidth: exile ? 2 * unit : 1))
            InnInk("\(model.count)", size: InnInk.fitting("\(model.count)", size: 21 * unit, room: 31 * unit)).padding(.bottom, 3.5 * unit)
        }
    }

    private var top: some View {
        ZStack {
            if model.kind != .library, let top = model.top {
                TavernArtCrop(card: top, zoneName: "", copyTag: false).saturation(exile ? 0.2 : 1)
            } else if let sleeve = model.sleeve {
                SleeveFace(season: sleeve)
            } else {
                InnCardBack()
            }
            // Gone from the game.
            if exile { Color(hex: 0x4A3A9A, opacity: 0.42) }
        }
    }
}
