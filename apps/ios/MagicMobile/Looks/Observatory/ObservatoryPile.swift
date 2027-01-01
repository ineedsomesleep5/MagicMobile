import SwiftUI

/// A pile in Observatory: a card lying on its side, whole, with its number. Library, graveyard and exile
/// stand in steps, each with a brass stud at its inner edge that says how many; their exile is one small upright card beside the stack. Exile lies behind cold glass.
struct ObservatoryPile: View {
    let model: LookPileModel

    /// Drawn on a slot of 36 by 50.
    private var unit: CGFloat { model.size.width / 36 }
    private var beside: Bool { model.kind == .exile && !model.viewer }
    private var card: CGSize { beside ? CGSize(width: 27 * unit, height: 36 * unit) : CGSize(width: 35 * unit, height: 25 * unit) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 3.5 * unit, style: .continuous) }
    /// The slots stand 26 apart; a little more room than that lets the three lie clear of each other.
    private var shown: CGFloat { beside ? 0 : (model.kind == .library ? -9 : model.kind == .graveyard ? -4 : 1) * unit }
    /// Clear of the screen's edge, a finger's breadth of the table to spare.
    private var aside: CGFloat { beside ? 0 : (model.viewer ? -3.5 : 3.5) * unit }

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
            .offset(x: aside, y: shown)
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
        if beside {
            mark.offset(y: -8 * unit)
            stud(text).offset(y: 11 * unit)
        } else {
            if model.kind == .exile { mark.offset(x: aside + (model.viewer ? 7 : -7) * unit, y: shown) }
            stud(text).offset(x: aside + (card.width / 2 - 6 * unit) * (model.viewer ? -1 : 1), y: shown)
        }
    }

    private func stud(_ text: String) -> some View {
        Circle().fill(LinearGradient(colors: [Color(hex: 0x1E3474), Color(hex: 0x0A1439)], startPoint: .top, endPoint: .bottom))
            .overlay(Circle().inset(by: 0.7 * unit).stroke(model.kind == .exile ? ObservatoryStyle.exile : ObservatoryStyle.brassBright, lineWidth: 1.4 * unit))
            .background(Circle().fill(Color(hex: 0x020516, opacity: 0.75)).padding(-1.2 * unit).offset(y: 0.8 * unit))
            .overlay(ObservatoryInk(text, size: ObservatoryInk.fitting(text, size: 12.5 * unit, room: 14.5 * unit), outline: 0).offset(y: -1.6 * unit))
            .frame(width: 20.5 * unit, height: 20.5 * unit)
    }

    private var mark: some View {
        Image("observatory-exile").resizable().foregroundStyle(ObservatoryStyle.exile).frame(width: 13 * unit, height: 13 * unit)
    }

    private var empty: some View {
        shape.strokeBorder(ObservatoryStyle.brass.opacity(0.35), lineWidth: 0.75).frame(width: card.width, height: card.height).offset(x: aside, y: shown)
    }
}
