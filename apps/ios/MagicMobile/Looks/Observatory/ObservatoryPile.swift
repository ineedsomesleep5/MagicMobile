import SwiftUI

/// A pile in Observatory: a card lying on its side, half off the edge of the screen, with its number. Library, graveyard and exile
/// stand in steps; their exile is one small upright card beside the stack. Exile lies behind cold glass.
struct ObservatoryPile: View {
    let model: LookPileModel

    /// Drawn on a slot of 36 by 50.
    private var unit: CGFloat { model.size.width / 36 }
    private var beside: Bool { model.kind == .exile && !model.viewer }
    private var card: CGSize { beside ? CGSize(width: 27 * unit, height: 36 * unit) : CGSize(width: 55 * unit, height: 38 * unit) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 3.5 * unit, style: .continuous) }
    /// Only the lower part of a graveyard and of an exile shows under the step before it.
    private var drop: CGFloat { model.kind == .library || beside ? 0 : 7 * unit }
    /// The card's inner edge is the slot's; the rest runs off the screen.
    private var overhang: CGFloat { beside ? 0 : (card.width - model.size.width) / 2 * (model.viewer ? 1 : -1) }

    var body: some View {
        ZStack {
            if model.count > 0 { pile } else if model.kind != .exile { empty }
        }
        .frame(width: model.size.width, height: model.size.height)
        .accessibilityHidden(true)
    }

    private var pile: some View {
        ZStack {
            ZStack {
                ModernHalo(corner: 4 * unit, blur: 6, color: Color(hex: 0x020516, opacity: 0.65)).offset(y: 2)
                if model.kind == .library {
                    // The edges of the cards below: one for every 25.
                    ForEach((0..<min(3, (model.count + 24) / 25)).reversed(), id: \.self) { index in
                        shape.fill(Color(hex: 0xCDBF9F)).overlay(shape.strokeBorder(Color(hex: 0x3A2C14), lineWidth: 0.5))
                            .offset(y: CGFloat(index + 1) * 1.4 * unit)
                    }
                }
                top.frame(width: card.width, height: card.height).clipShape(shape)
                    .overlay(shape.strokeBorder(model.kind == .exile ? ObservatoryStyle.exile : model.kind == .graveyard ? ObservatoryStyle.brass.opacity(0.8) : Color(hex: 0x3A2C14),
                                                lineWidth: model.kind == .library ? 0.5 : 1))
            }
            .frame(width: card.width, height: card.height)
            .offset(x: overhang)
            number
        }
    }

    private var top: some View {
        ZStack {
            if model.kind != .library, let top = model.top { TavernArtCrop(card: top, zoneName: "", copyTag: false) } else { back }
            if model.kind == .exile {
                LinearGradient(colors: [Color(hex: 0x9FB2FF, opacity: 0.38), Color(hex: 0x1A2358, opacity: 0.76)], startPoint: .top, endPoint: .bottom)
            }
        }
    }

    /// Our card back, or the season's sleeve, turned with the card.
    private var back: some View {
        let lying = !beside
        return Group {
            if let sleeve = model.sleeve { SleeveFace(season: sleeve) } else { ArenaCardBack() }
        }
        .frame(width: lying ? card.height : card.width, height: lying ? card.width : card.height)
        .rotationEffect(.degrees(lying ? 90 : 0))
    }

    @ViewBuilder private var number: some View {
        let text = "\(model.count)"
        switch model.kind {
        case .library:
            ObservatoryInk(text, size: ObservatoryInk.fitting(text, size: 17 * unit, room: 29 * unit)).offset(x: (model.viewer ? 1 : -1) * unit)
        case .graveyard:
            // On its own dark plate: the art under it is any card's.
            ObservatoryInk(text, size: ObservatoryInk.fitting(text, size: 15 * unit, room: 22 * unit), outline: 0)
                .padding(.horizontal, 5 * unit)
                .frame(minWidth: 20 * unit).frame(height: 18 * unit)
                .background(RoundedRectangle(cornerRadius: 5 * unit, style: .continuous).fill(Color(hex: ObservatoryStyle.night, opacity: 0.94)))
                .overlay(RoundedRectangle(cornerRadius: 5 * unit, style: .continuous).strokeBorder(ObservatoryStyle.brass.opacity(0.7), lineWidth: 0.75))
                .offset(y: drop)
        case .exile where beside:
            VStack(spacing: 4 * unit) { mark; ObservatoryInk(text, size: ObservatoryInk.fitting(text, size: 15 * unit, room: 24 * unit)) }
        case .exile:
            HStack(spacing: 3 * unit) { mark; ObservatoryInk(text, size: ObservatoryInk.fitting(text, size: 15 * unit, room: 17 * unit)) }.offset(y: drop)
        }
    }

    private var mark: some View {
        Image("observatory-exile").resizable().foregroundStyle(ObservatoryStyle.exile).frame(width: 13 * unit, height: 13 * unit)
    }

    private var empty: some View {
        shape.strokeBorder(ObservatoryStyle.brass.opacity(0.35), lineWidth: 0.75).frame(width: card.width, height: card.height).offset(x: overhang)
    }
}
