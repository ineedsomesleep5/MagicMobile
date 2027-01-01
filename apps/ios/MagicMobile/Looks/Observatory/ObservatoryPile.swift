import SwiftUI

/// A pile in Observatory: an upright card that fills its slot, its number large on the foot. The library lies on the edges of its cards;
/// exile is seen through cold glass and carries its own sign.
struct ObservatoryPile: View {
    let model: LookPileModel

    /// Drawn on a slot of 36 by 50.
    private var unit: CGFloat { model.size.width / 36 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 3.5 * unit, style: .continuous) }
    /// The edges of the cards below: one for every 25. They stand inside the slot too.
    private var edges: Int { model.kind == .library ? min(3, (model.count + 24) / 25) : 0 }

    var body: some View {
        Group {
            if model.count > 0 { pile } else if model.kind != .exile { shape.strokeBorder(ObservatoryStyle.brass.opacity(0.35), lineWidth: 0.75) }
        }
        .frame(width: model.size.width, height: model.size.height)
        .accessibilityHidden(true)
    }

    private var pile: some View {
        let deep = CGFloat(edges) * 1.3 * unit
        return ZStack(alignment: .top) {
            ModernHalo(corner: 4 * unit, blur: 6, color: Color(hex: 0x020516, opacity: 0.65)).offset(y: 2)
            ForEach((0..<edges).reversed(), id: \.self) { index in
                shape.fill(Color(hex: 0xCDBF9F)).overlay(shape.strokeBorder(Color(hex: 0x3A2C14), lineWidth: 0.5))
                    .padding(.top, 6 * unit).padding(.bottom, deep - CGFloat(index + 1) * 1.3 * unit)
            }
            face.overlay(foot).clipShape(shape)
                .overlay(shape.strokeBorder(model.kind == .exile ? ObservatoryStyle.exile : ObservatoryStyle.brass, lineWidth: model.kind == .library ? 0 : 1.2))
                .overlay(alignment: .bottom) { number.padding(.bottom, 4.5 * unit) }
                .overlay { if model.kind == .exile { mark.offset(y: -9 * unit) } }
                .padding(.bottom, deep)
        }
    }

    @ViewBuilder private var face: some View {
        if model.kind != .library, let top = model.top {
            Color.clear.overlay { TavernArtCrop(card: top, zoneName: "", copyTag: false) }.clipped()
        } else if let sleeve = model.sleeve { SleeveFace(season: sleeve) } else { ObservatoryCardBack(fills: true) }
    }

    /// The number's own shade; over an exiled card the whole glass.
    private var foot: some View {
        ZStack {
            if model.kind == .exile {
                LinearGradient(colors: [Color(hex: 0x9FB2FF, opacity: 0.5), Color(hex: 0x1A2358, opacity: 0.85)], startPoint: .top, endPoint: .bottom)
            } else {
                LinearGradient(stops: [.init(color: Color(hex: 0x050A22, opacity: 0), location: 0.45), .init(color: Color(hex: 0x050A22, opacity: 0.85), location: 0.82)], startPoint: .top, endPoint: .bottom)
            }
        }
    }

    private var number: some View {
        let text = "\(model.count)"
        return ObservatoryInk(text, size: ObservatoryInk.fitting(text, size: 18 * unit, room: 31 * unit))
    }

    private var mark: some View {
        Image("observatory-exile").resizable().foregroundStyle(ObservatoryStyle.exile).frame(width: 16 * unit, height: 16 * unit)
            .shadow(color: Color(hex: 0x0A1439), radius: 1.5)
    }
}
