import SwiftUI

/// A pile: a card lying on its side, half off the edge of the screen, with its number. Library, graveyard and exile stand in steps;
/// their exile is one small upright card beside the stack.
struct InnPile: View {
    let model: LookPileModel

    /// Drawn on a slot of 36 by 50.
    private var unit: CGFloat { model.size.width / 36 }
    private var beside: Bool { model.kind == .exile && !model.viewer }
    private var card: CGSize { beside ? CGSize(width: 28 * unit, height: 38 * unit) : CGSize(width: 55 * unit, height: 38 * unit) }
    private var corner: CGFloat { 4 * unit }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: corner, style: .continuous) }
    /// Only the lower part of a graveyard and of an exile shows under the step before it.
    private var drop: CGFloat { model.kind == .library || beside ? 0 : 7 * unit }
    /// The card's inner edge is the slot's; the rest runs off the screen.
    private var overhang: CGFloat { beside ? 0 : (card.width - model.size.width) / 2 * (model.viewer ? 1 : -1) }

    var body: some View {
        ZStack {
            if model.count > 0 {
                pile
            } else if model.kind != .exile {
                shape.strokeBorder(InnStyle.ink.opacity(0.2), lineWidth: 0.75).frame(width: card.width, height: card.height).offset(x: overhang)
            }
        }
        .frame(width: model.size.width, height: model.size.height)
        .accessibilityHidden(true)
    }

    private var pile: some View {
        ZStack {
            InnLight(outline: .land(corner: corner), size: card, kind: .glow(blur: 7), color: .black.opacity(0.55)).offset(x: overhang, y: 3)
            if model.kind == .library {
                // The other cards' edges, more of them in a full library.
                ForEach((0..<min(3, (model.count + 24) / 25)).reversed(), id: \.self) { index in
                    shape.fill(Color(hex: 0xD9C294)).overlay(shape.strokeBorder(InnStyle.outline, lineWidth: 0.75))
                        .frame(width: card.width, height: card.height).offset(x: overhang, y: CGFloat(index + 1) * 1.3 * unit)
                }
            }
            top.frame(width: card.width, height: card.height).clipShape(shape)
                .overlay(shape.strokeBorder(model.kind == .exile ? InnStyle.exile : InnStyle.outline, lineWidth: model.kind == .exile ? 1.75 : 1))
                .offset(x: overhang)
            number
        }
    }

    private var top: some View {
        ZStack {
            if model.kind != .library, let top = model.top {
                TavernArtCrop(card: top, zoneName: "", copyTag: false)
            } else {
                back
            }
            // Gone from the game: drained of its colour.
            if model.kind == .exile { Color(hex: 0x1B1638, opacity: 0.5) }
        }
    }

    /// Our card back, or the season's sleeve, turned with the card.
    private var back: some View {
        Group {
            if let sleeve = model.sleeve { SleeveFace(season: sleeve) } else { ArenaCardBack() }
        }
        .frame(width: beside ? card.width : card.height, height: beside ? card.height : card.width)
        .rotationEffect(.degrees(beside ? 0 : 90))
    }

    private var number: some View {
        InnInk("\(model.count)", size: InnInk.fitting("\(model.count)", size: 17 * unit, room: 29 * unit))
            .offset(y: drop)
    }
}
