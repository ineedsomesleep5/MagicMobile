import SwiftUI

/// The buttons on the seam: one brush stroke in your colour for what goes on, black cuts with a bone edge for the rest.
struct InkBoardButton: View {
    let role: LookBoardButtonStyle.Role
    let lit: Bool
    let pressed: Bool
    let enabled: Bool
    let label: AnyView
    @Environment(\.inkTint) private var deck

    private var ink: Color { Color(hex: InkStyle.ink) }
    private var bone: Color { Color(hex: InkStyle.bone) }

    var body: some View {
        Group {
            switch role {
            case .main: main
            case .second: second
            case .round: round
            case .waiting: waiting
            }
        }
        .environment(\.inkRole, role)
        .brightness(pressed ? -0.14 : 0)
        .offset(x: pressed ? 2 : 0, y: pressed ? 3 : 0)
        .animation(.easeOut(duration: pressed ? 0.06 : 0.12), value: pressed)
        .modifier(InkSlant())
        .contentShape(Rectangle())
    }

    private var main: some View {
        let accent = InkStyle.accent(deck)
        return label
            .foregroundStyle(ink)
            .padding(.leading, 8).padding(.trailing, 18)
            .modifier(InkSkew())
            .rotationEffect(InkStyle.tilt)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                // The stroke runs out past the button's right end, dry.
                GeometryReader { proxy in
                    let size = proxy.size
                    Image("ink-button-main").resizable()
                        .foregroundStyle(Color(hex: enabled ? accent : InkStyle.drained(accent)))
                        .frame(width: size.width * 1.26, height: size.height * 1.55)
                        .rotationEffect(.degrees(-3))
                        .position(x: size.width * 0.6, y: size.height * 0.41)
                }
            }
    }

    private var second: some View {
        let slab = InkSlab(cut: 8, rise: 2)
        return label
            .foregroundStyle(bone)
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    if !pressed { slab.fill(ink.opacity(0.6)).offset(x: 3, y: 4) }
                    slab.fill(bone)
                    slab.inset(by: 2.5).fill(ink)
                }
            }
            .rotationEffect(InkStyle.tilt)
            .opacity(enabled ? 1 : 0.42)
    }

    private var round: some View {
        label
            .font(InkStyle.font(.display, 20))
            .foregroundStyle(lit ? ink : bone)
            .lineLimit(1).minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    if !pressed { Circle().fill(ink.opacity(0.6)).offset(x: 3, y: 4) }
                    Circle().fill(bone)
                    Circle().inset(by: 2.5).fill(lit ? Color(hex: InkStyle.accent(deck)) : ink)
                }
                // Drawn by hand: a little off round.
                .aspectRatio(1, contentMode: .fit)
                .scaleEffect(x: 1.03, y: 0.98)
                .rotationEffect(.degrees(-20))
            }
            .opacity(enabled ? 1 : 0.42)
    }

    /// Words only, above the line that runs on under them.
    private var waiting: some View {
        label
            .foregroundStyle(bone)
            .shadow(color: ink, radius: 1).shadow(color: ink, radius: 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .rotationEffect(InkStyle.tilt)
            .offset(y: -14)
    }
}

struct InkBoardButtonLabel: View {
    let title: String
    let subtitle: String?
    @Environment(\.inkRole) private var role

    var body: some View {
        VStack(spacing: -2) {
            Text(title)
                .font(role == .main ? InkStyle.font(.display, subtitle == nil ? 31 : 23) : InkStyle.font(.label, 21))
                .frame(height: role != .main ? 24 : subtitle == nil ? 38 : 26)
            if let subtitle {
                Text(subtitle)
                    .font(InkStyle.font(.heavy, role == .main ? 17 : 14))
                    .frame(height: 18)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.55)
    }
}

/// The gear and the speech bubble, drawn as lines on the table.
struct InkTableIcon: View {
    let symbol: LookTableIcon.Symbol

    var body: some View {
        let sign = InkSign(kind: symbol == .menu ? .gear : .chat)
        sign.stroke(Color(hex: InkStyle.ink), style: StrokeStyle(lineWidth: 6, lineJoin: .miter))
            .overlay(sign.stroke(Color(hex: InkStyle.bone), style: StrokeStyle(lineWidth: 2.6, lineJoin: .miter)))
            .frame(width: 26, height: 26)
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)
    }
}
