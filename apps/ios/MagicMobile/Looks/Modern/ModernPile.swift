import SwiftUI

/// A pile in Modern: a card lying on its side, half off the edge of the screen, with its number. Library, graveyard and exile
/// stand in steps; their exile is one small upright card beside the stack. With the phone on its side the piles stand in a row between
/// your portrait and the hand, with no edge to lie over: there each is an upright card, as large as its slot.
struct ModernPile: View {
    let model: LookPileModel
    @Environment(\.verticalSizeClass) private var tall

    /// Drawn on a slot of 36 by 50.
    private var unit: CGFloat { model.size.width / 36 }
    private var beside: Bool { model.kind == .exile && !model.viewer }
    private var upright: Bool { tall == .compact && !beside }
    private var lying: Bool { !beside && !upright }
    private var card: CGSize { beside ? CGSize(width: 27 * unit, height: 34 * unit) : upright ? model.size : CGSize(width: 55 * unit, height: 38 * unit) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 4 * unit, style: .continuous) }
    /// Only the lower part of a graveyard and of an exile shows under the step before it.
    private var drop: CGFloat { upright ? model.kind == .exile ? 0 : 13 * unit : model.kind == .library || beside ? 0 : 7 * unit }

    var body: some View {
        ZStack {
            if model.count > 0 { pile } else if model.kind != .exile { empty }
        }
        .frame(width: model.size.width, height: model.size.height)
        .accessibilityHidden(true)
    }

    /// The card's inner edge is the slot's; the rest runs off the screen.
    private var overhang: CGFloat { !lying ? 0 : (card.width - model.size.width) / 2 * (model.viewer ? 1 : -1) }

    private var pile: some View {
        ZStack {
            ModernHalo(corner: 4 * unit, blur: 6, color: .black.opacity(0.6)).frame(width: card.width, height: card.height).offset(x: overhang, y: 2)
            if model.kind == .library {
                ForEach((0..<min(3, (model.count + 24) / 25)).reversed(), id: \.self) { index in
                    shape.fill(Color(hex: 0x241D1A)).overlay(shape.strokeBorder(Color(hex: 0xFFF0DC, opacity: 0.4), lineWidth: 0.5))
                        .frame(width: card.width, height: card.height).offset(x: overhang, y: CGFloat(index + 1) * 1.3 * unit)
                }
            }
            top.frame(width: card.width, height: card.height).clipShape(shape)
                .overlay(shape.strokeBorder(model.kind == .exile ? ModernStyle.exile.opacity(0.75) : Color(hex: 0xFFFAF0, opacity: 0.4), lineWidth: model.kind == .exile ? 0.75 : 0.5))
                .offset(x: overhang)
            number
        }
    }

    @ViewBuilder private var top: some View {
        ZStack {
            if model.kind == .library || model.top == nil {
                back
            } else if let top = model.top {
                TavernArtCrop(card: top, zoneName: "", copyTag: false)
            }
            if model.kind == .exile {
                LinearGradient(colors: [Color(hex: 0x1E183C, opacity: 0.35), Color(hex: 0x0A0A18, opacity: 0.72)], startPoint: .top, endPoint: .bottom)
            }
        }
    }

    /// Our card back, or the season's sleeve, turned with the card. Lying half off the screen it shows no mark: one in its
    /// middle would be cut in two under the number.
    private var back: some View {
        Group {
            if let sleeve = model.sleeve { SleeveFace(season: sleeve).scaleEffect(lying ? 3.8 : 1, anchor: UnitPoint(x: model.viewer ? 0.12 : 0.88, y: 0.12)) } else { ModernCardBack(bare: lying) }
        }
        .frame(width: lying ? card.height : card.width, height: lying ? card.width : card.height)
        .rotationEffect(.degrees(lying ? 90 : 0))
    }

    @ViewBuilder private var number: some View {
        let count = ModernInk([.init(text: "\(model.count)")], size: ModernInk.fitting("\(model.count)", size: (beside ? 16 : 17) * unit, room: 27 * unit))
        if model.kind != .exile {
            count.offset(x: (model.viewer ? 1 : -1) * unit, y: drop)
        } else if !lying {
            VStack(spacing: 4 * unit) { mark; count }
        } else {
            HStack(spacing: 3 * unit) { mark; count }.offset(y: drop)
        }
    }

    private var mark: some View {
        Image("modern-exile").resizable().foregroundStyle(Color(hex: 0xE4DEFF)).frame(width: 14 * unit, height: 14 * unit)
    }

    private var empty: some View {
        shape.strokeBorder(ModernStyle.ink.opacity(0.18), lineWidth: 0.75).frame(width: card.width, height: card.height).offset(x: overhang)
    }
}
