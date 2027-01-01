import SwiftUI

/// Library, graveyard and exile in The Gate: each an upright card that fills its slot, its number large on the foot. The library lies
/// on the edges of its cards; a graveyard shows its top card; an exiled card has gone through a small gate of cold light.
struct GatePile: View {
    let model: LookPileModel

    /// Drawn on a slot of 36 by 50.
    private var unit: CGFloat { model.size.width / 36 }
    private var exiled: Bool { model.kind == .exile }
    private var shape: GatePileShape { GatePileShape(arched: exiled, unit: unit) }
    /// The edges of the cards below the top one, one for every 25, inside the slot too.
    private var edges: Int { model.kind == .library ? min(3, (model.count + 24) / 25) : 0 }

    var body: some View {
        Group {
            if model.count > 0 { pile } else if !exiled { shape.strokeBorder(GateStyle.stoneSide.opacity(0.45), lineWidth: 0.75) }
        }
        .frame(width: model.size.width, height: model.size.height)
        .accessibilityHidden(true)
    }

    private var pile: some View {
        let deep = CGFloat(edges) * 1.4 * unit
        return ZStack(alignment: .top) {
            if exiled {
                shape.fill(Color(hex: 0xF4FBFF)).padding(-1.5 * unit).blur(radius: 4 * unit)
            } else {
                shape.fill(GateStyle.shadow.opacity(0.55)).offset(x: 1, y: 2).blur(radius: 3)
            }
            ForEach((0..<edges).reversed(), id: \.self) { sheet in
                shape.fill(Color(hex: 0xE2D5BF)).overlay(shape.strokeBorder(Color(hex: 0x5A4A33), lineWidth: 0.5))
                    .padding(.top, 8 * unit).padding(.bottom, deep - CGFloat(sheet + 1) * 1.4 * unit)
            }
            face.overlay { foot }.clipShape(shape)
                .overlay { rim }
                .overlay(alignment: .bottom) { number.padding(.bottom, 4.5 * unit) }
                .padding(.bottom, deep)
        }
    }

    @ViewBuilder private var face: some View {
        if model.kind != .library, let top = model.top {
            Color.clear.overlay { TavernArtCrop(card: top, zoneName: "", copyTag: false) }.clipped().saturation(exiled ? 0.45 : 1)
        } else if let sleeve = model.sleeve {
            SleeveFace(season: sleeve)
        } else {
            GateCardBack(mark: false)
        }
    }

    /// Behind the number. Over an exiled card the light falls from the top of its gate.
    private var foot: some View {
        LinearGradient(stops: exiled
            ? [.init(color: Color(hex: 0xF6FCFF, opacity: 0.95), location: 0), .init(color: Color(hex: 0xCFE6FF, opacity: 0.55), location: 0.45), .init(color: Color(hex: 0x27518F, opacity: 0.75), location: 1)]
            : [.init(color: Color(hex: GateStyle.outline, opacity: 0), location: 0.42), .init(color: Color(hex: GateStyle.outline, opacity: 0.82), location: 0.85)],
                       startPoint: .top, endPoint: .bottom)
    }

    @ViewBuilder private var rim: some View {
        if exiled {
            shape.strokeBorder(Color(hex: 0x3F6EA6), lineWidth: 2.6 * unit)
            shape.strokeBorder(.white, lineWidth: 1.8 * unit)
        } else if model.kind == .graveyard {
            shape.strokeBorder(Color(hex: GateStyle.outline), lineWidth: 2 * unit)
            shape.inset(by: 0.8 * unit).strokeBorder(Color(hex: 0xA9B4CC), lineWidth: 0.7 * unit)
        }
    }

    private var number: some View {
        let text = "\(model.count)"
        return GateInk([.init(text: text)], size: GateInk.fitting(text, size: 20 * unit, room: 31 * unit))
    }
}

/// A card; an exiled one has the arch of its gate for a head.
struct GatePileShape: InsettableShape {
    let arched: Bool, unit: CGFloat
    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> GatePileShape { GatePileShape(arched: arched, unit: unit, inset: inset + amount) }
    func path(in rect: CGRect) -> Path {
        arched ? GateNiche(bow: 11 * unit, inset: inset).path(in: rect)
            : Path(roundedRect: rect.insetBy(dx: inset, dy: inset), cornerRadius: max(0, 3 * unit - inset), style: .continuous)
    }
}
