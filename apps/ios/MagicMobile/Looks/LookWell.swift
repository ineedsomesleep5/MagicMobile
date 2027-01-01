import SwiftUI

/// What stands behind the place you write in and behind the small round buttons beside it, in the chosen look's material. It is always
/// solid enough to read on, because a page may put it on cloth, stone or art.
struct LookWell: View {
    var round = false
    var pressed = false

    var body: some View {
        switch LookSkin.look {
        case .ink:
            // A cut panel of black ink with a bone edge, as Ink's quiet buttons.
            fill(InkSlab(cut: round ? 5 : 7, rise: round ? 2 : 0), Color(hex: InkStyle.ink), edge: Color(hex: InkStyle.bone).opacity(round ? 0.85 : 0.5), width: 1.5)
        case .arcana:
            if LookSkin.night { shape(Color(hex: 0x1B2A63), edge: LookSkin.current.gold.opacity(0.7), width: 1.2) }
            else { shape(Color(hex: 0xFFFBF2), edge: LookSkin.current.text.opacity(0.55), width: 1.4) }
        case .tavern:
            if round {
                Circle().fill(InnStyle.leather).overlay(Circle().strokeBorder(InnStyle.brass, lineWidth: 1.5)).overlay { dimmed(Circle()) }
            } else {
                // A groove cut into the wood: dark above, a lit lip below.
                let groove = RoundedRectangle(cornerRadius: 11, style: .continuous)
                groove.fill(LinearGradient(colors: [Color(hex: 0x0E0603), Color(hex: 0x20110A)], startPoint: .top, endPoint: .bottom))
                    .overlay(groove.strokeBorder(LinearGradient(colors: [.black.opacity(0.7), Color(hex: 0x8A5A30).opacity(0.8)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            }
        case .observatory:
            shape(Color(hex: 0x0D1B40), edge: ObservatoryStyle.brass.opacity(0.75), width: 1.2)
        case .gate:
            if LookSkin.night { shape(GateStyle.navy, edge: LookSkin.current.gold.opacity(0.6), width: 1.2) }
            else { shape(Color(hex: 0xFBF5EA), edge: GateStyle.stoneSide.opacity(0.7), width: 1.2) }
        default:
            fill(RoundedRectangle(cornerRadius: 6, style: .continuous), Color(hex: 0x141821), edge: .white.opacity(0.18), width: 1)
        }
    }

    @ViewBuilder private func shape(_ color: Color, edge: Color, width: CGFloat) -> some View {
        if round { fill(Circle(), color, edge: edge, width: width) } else { fill(RoundedRectangle(cornerRadius: LookSkin.look == .gate ? 12 : 22, style: .continuous), color, edge: edge, width: width) }
    }

    private func fill<S: InsettableShape>(_ shape: S, _ color: Color, edge: Color, width: CGFloat) -> some View {
        shape.fill(color).overlay(shape.strokeBorder(edge, lineWidth: width)).overlay { dimmed(shape) }
    }

    @ViewBuilder private func dimmed<S: Shape>(_ shape: S) -> some View {
        if pressed { shape.fill(ArenaMenuStyle.veil(0.14)) }
    }
}
