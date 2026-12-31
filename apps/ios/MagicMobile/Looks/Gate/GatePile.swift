import SwiftUI

/// Library, graveyard and exile in The Gate: real cards half off the edge, a few edges behind them, the number at the foot. An
/// exiled card has gone through the light: pale, in a cold rim.
struct GatePile: View {
    let model: LookPileModel

    /// Drawn on a slot of 36 by 50.
    private var unit: CGFloat { model.size.width / 36 }
    private var beside: Bool { model.kind == .exile && !model.viewer }
    private var card: CGSize { beside ? CGSize(width: 29 * unit, height: 40.5 * unit) : CGSize(width: 38 * unit, height: 50 * unit) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 3 * unit, style: .continuous) }
    /// The outer edge runs off the screen.
    private var shift: CGFloat { beside ? 0 : (model.viewer ? 5 : -5) * unit }

    var body: some View {
        ZStack {
            if model.count > 0 { pile } else if model.kind != .exile { empty }
        }
        .frame(width: model.size.width, height: model.size.height)
        .accessibilityHidden(true)
    }

    private var pile: some View {
        ZStack {
            ModernHalo(corner: 3 * unit, blur: 6, color: GateStyle.shadow.opacity(0.5)).offset(x: 2, y: -1)
            ForEach((1..<max(2, min(3, model.count))).reversed(), id: \.self) { sheet in
                if model.count > 1 {
                    shape.fill(Color(hex: 0xCBBFAE)).overlay(shape.strokeBorder(Color(hex: 0x3A3F52), lineWidth: 0.75))
                        .offset(x: CGFloat(sheet) * 1.5 * unit, y: -CGFloat(sheet) * 1.5 * unit)
                }
            }
            top.clipShape(shape)
            rim
        }
        .frame(width: card.width, height: card.height)
        .overlay(alignment: model.viewer || beside ? .bottomLeading : .bottomTrailing) { number }
        .offset(x: shift)
    }

    @ViewBuilder private var top: some View {
        ZStack {
            if let top = model.top {
                CardTile(card: top, selected: false, zoneName: model.kind == .library ? "Library" : model.kind == .exile ? "Exile" : "Graveyard", width: card.width, height: card.height, ignoreTappedRotation: true)
                    .id(top.instanceId)
                    .allowsHitTesting(false)
            } else if let sleeve = model.sleeve {
                SleeveFace(season: sleeve)
            } else {
                ArenaCardBack()
            }
            if model.kind == .exile { Color(hex: 0xE4F1FF, opacity: 0.55) }
        }
    }

    @ViewBuilder private var rim: some View {
        if model.kind == .exile {
            shape.strokeBorder(Color(hex: 0x3F6EA6), lineWidth: 1).padding(-2)
            shape.strokeBorder(Color(hex: 0xE9F6FF), lineWidth: 1.5).padding(-1.25)
        } else {
            shape.strokeBorder(Color(hex: GateStyle.outline), lineWidth: 0.75)
        }
    }

    private var number: some View {
        let text = "\(model.count)"
        return GateInk([.init(text: text)], size: GateInk.fitting(text, size: (beside ? 16 : 17) * unit, room: 27 * unit))
            .padding(.horizontal, 4 * unit).padding(.bottom, 5 * unit)
    }

    /// A shallow place in the stone where a card would lie.
    private var empty: some View {
        shape.fill(GateStyle.stoneSide.opacity(0.16)).overlay(shape.strokeBorder(GateStyle.stoneSide.opacity(0.6), lineWidth: 0.75))
            .frame(width: card.width, height: card.height).offset(x: shift)
    }
}
