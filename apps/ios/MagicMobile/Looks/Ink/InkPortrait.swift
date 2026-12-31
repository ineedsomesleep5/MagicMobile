import SwiftUI

/// A player in Ink: their commander in a slashed panel, the life total on a plate of the side's colour over its foot.
struct InkPortrait: View {
    let model: LookPortraitModel
    @Environment(\.inkTint) private var deck

    private var size: CGFloat { model.diameter }
    private var panel: CGSize { CGSize(width: size * 1.5, height: size * 0.82) }
    private var side: UInt32 { model.viewer ? InkStyle.accent(deck) : InkStyle.cold }
    private var edge: UInt32 {
        switch model.mark {
        case .none: side
        case .attackable: InkStyle.destroy
        case .target: InkStyle.bone
        }
    }
    private var commander: String? { model.player.commanders?.compactMap(\.name).first { !$0.isEmpty } }

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
            ZStack {
                InkHalo(color: InkStyle.ink, blur: 4).opacity(0.7).offset(x: 4, y: 5)
                if model.mark != .none { InkHalo(color: edge, blur: 6) }
                InkPanel().fill(Color(hex: edge))
                picture.clipShape(InkPanel(inset: model.active || model.mark != .none ? 4 : 3))
                // The figure steps out of its panel here: its cut-out (the shared helper, once it exists), drawn at the picture's
                // own size and place, unclipped at the top, with a 1.5 ink edge. The life plate stays above it.
            }
            .frame(width: panel.width, height: panel.height)
            .saturation(model.out ? 0 : 1)
            .opacity(model.out ? 0.6 : 1)
            life.offset(y: size * 0.54)
            if model.commanderReady {
                InkMark(kind: .crown, color: side, width: size * 0.42).offset(x: panel.width * 0.42, y: -size * 0.16)
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if !model.viewer { name.offset(x: panel.width / 2 + size) }
        }
        .accessibilityHidden(true)
    }

    /// Head and shoulders: the upper middle of the art, closer than the card shows it.
    private var picture: some View {
        ZStack {
            Color(hex: InkStyle.ink)
            if let commander {
                ArtWindow(focus: 0.2) {
                    NativeCardArtworkView(name: commander, variant: .board, contentMode: .fill, artOnly: true) { _, _ in initial }
                }
                .scaleEffect(1.3, anchor: UnitPoint(x: 0.5, y: 0.15))
            } else {
                initial
            }
        }
        .frame(width: panel.width, height: panel.height)
    }

    private var initial: some View {
        Text(verbatim: String(model.name.prefix(1)).uppercased())
            .font(InkStyle.font(.display, size * 0.5))
            .foregroundStyle(Color(hex: InkStyle.bone))
    }

    private var life: some View {
        let ink = Color(hex: InkStyle.ink), fill = model.out ? 0x98A1AB : model.low ? InkStyle.destroy : side
        let slab = InkSlab(cut: 6, rise: 3)
        return Text(verbatim: model.out ? String(localized: "Out") : "\(model.life)")
            .font(InkStyle.font(.display, size * 0.54))
            .foregroundStyle(ink)
            .lineLimit(1).minimumScaleFactor(0.5)
            .contentTransition(.numericText(value: Double(model.life)))
            .animation(.easeOut(duration: 0.3), value: model.life)
            .padding(.horizontal, 6)
            .frame(width: size * 0.98, height: size * 0.6)
            .background(slab.fill(Color(hex: fill)).background(slab.inset(by: -2).fill(ink)))
            .rotationEffect(.degrees(-3))
    }

    private var name: some View {
        let size = min(20, 100 / max(InkStyle.unit(model.name, .label), 0.01))
        return InkOutlined(text: model.name, size: max(13, size), face: .label, edge: 2)
            .frame(width: self.size * 2 - 8, alignment: .leading)
    }
}

/// The portrait's panel, cut on both sides: (8,5) (w,0) (w-9,h-5) (0,h) on a panel 96 wide.
private struct InkPanel: Shape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let k = rect.width / 96, i = inset
        return Path { path in
            path.addLines([CGPoint(x: rect.minX + 8 * k + i, y: rect.minY + 5 * k + i), CGPoint(x: rect.maxX - i * 1.2, y: rect.minY + i),
                           CGPoint(x: rect.maxX - 9 * k - i, y: rect.maxY - 5 * k - i), CGPoint(x: rect.minX + i * 1.2, y: rect.maxY - i)])
            path.closeSubpath()
        }
    }
}
