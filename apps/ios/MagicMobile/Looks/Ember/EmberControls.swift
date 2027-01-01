import SwiftUI

/// A plate with cut corners: a dark line, brass, and its own colour inside. Everything one presses or reads on is this.
struct EmberPlate: View {
    var cut: CGFloat = 10
    var rim: CGFloat = 3.5
    var metal = EmberStyle.brassFill
    var fill = EmberStyle.plateFill
    var gloss = 0.0
    /// The dark edge under it, which makes it a thing and not a field.
    var foot: CGFloat = 3

    var body: some View {
        let shape = EmberPlateShape(cut: cut)
        ZStack {
            shape.inset(by: -1.4).fill(Color(hex: EmberStyle.ink)).offset(y: foot)
            shape.inset(by: -1.4).fill(Color(hex: EmberStyle.ink))
            shape.fill(metal)
            shape.inset(by: rim - 0.8).fill(Color(hex: EmberStyle.ink))
            shape.inset(by: rim).fill(fill)
            if gloss > 0 {
                GeometryReader { proxy in
                    shape.inset(by: rim + 1).fill(.white.opacity(gloss)).frame(height: proxy.size.height).mask(alignment: .top) { Ellipse().frame(width: proxy.size.width * 1.3, height: proxy.size.height * 0.84).offset(y: -proxy.size.height * 0.46) }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Where the turn is, in two lines on the table.
struct EmberPhase: View {
    let model: LookPhaseModel

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            EmberLine(text: model.title, size: 19, fill: .plain(model.yours ? EmberStyle.paper : 0xDDF6FF), edge: 0.12)
            EmberLine(text: String(localized: "Turn \(model.turn)"), size: 14, fill: .plain(model.yours ? 0xFFD79A : 0x9FDCEB), edge: 0.12)
        }
        .frame(width: model.width, alignment: .leading)
    }
}

private extension EnvironmentValues {
    /// Which button the words stand on, for their size.
    @Entry var emberButtonRole = LookBoardButtonStyle.Role.main
}

/// A button of the middle row: 148 x 44 for the main one, 104 x 44 for the second, 44 round. Only the main one is orange.
struct EmberBoardButton: View {
    let role: LookBoardButtonStyle.Role
    let lit: Bool
    let pressed: Bool
    let enabled: Bool
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        label
            .environment(\.emberButtonRole, role)
            .font(role == .round ? .system(size: 17, weight: .bold) : EmberStyle.font(.title, 19))
            .foregroundStyle(lit ? Color(hex: 0xFFD79A) : EmberStyle.text)
            .opacity(enabled || role == .waiting ? 1 : 0.5)
            .lineLimit(1)
            .padding(.horizontal, role == .round || role == .waiting ? 0 : 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { ground }
            .contentShape(Rectangle())
            .offset(y: pressed && !reduceMotion && role != .waiting ? 1.5 : 0)
            .animation(pressed ? EmberStyle.press : EmberStyle.release, value: pressed)
    }

    @ViewBuilder private var ground: some View {
        switch role {
        case .main:
            EmberPlate(fill: enabled ? EmberStyle.orangeFill : EmberStyle.blend([0x6E4232, 0x46251B, 0x28140E]), gloss: enabled ? 0.17 : 0, foot: pressed ? 1 : 3)
                .overlay { if pressed { EmberPlateShape().fill(.black.opacity(0.18)) } }
                .background { if enabled { EmberGlow(outline: .plate(cut: 10), size: CGSize(width: 148, height: 44), kind: .glow(blur: 13, spread: 1), color: Color(hex: 0xFF6A1E, opacity: 0.55)).offset(y: 2) } }
                .padding(.vertical, 1)
        case .second:
            EmberPlate(metal: EmberStyle.brassFill, fill: EmberStyle.quietFill, gloss: 0.1, foot: pressed ? 1 : 3)
                .overlay { if pressed { EmberPlateShape().fill(.black.opacity(0.18)) } }.padding(.vertical, 1)
        case .round: EmberCoin(lit: lit, pressed: pressed).padding(1)
        case .waiting: Color.clear
        }
    }
}

/// A round button: brass with a dark enamel face.
struct EmberCoin: View {
    var lit = false
    var pressed = false
    var fill: [UInt32] = [0x5A3420, 0x351B10]

    var body: some View {
        ZStack {
            Circle().inset(by: -1.2).fill(Color(hex: EmberStyle.ink)).offset(y: pressed ? 1 : 2.5)
            Circle().inset(by: -1.2).fill(Color(hex: EmberStyle.ink))
            Circle().fill(EmberStyle.brassFill)
            GeometryReader { proxy in
                let rim = proxy.size.width * 0.1
                Circle().inset(by: rim - 0.8).fill(Color(hex: EmberStyle.ink))
                Circle().inset(by: rim).fill(lit ? EmberStyle.orangeFill : EmberStyle.blend(fill))
                if pressed { Circle().inset(by: rim).fill(.black.opacity(0.25)) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A board button's words: one line, or a second smaller one that says where it leads.
struct EmberBoardButtonLabel: View {
    let title: String
    let subtitle: String?
    @Environment(\.emberButtonRole) private var role

    var body: some View {
        VStack(spacing: 5) {
            EmberLine(text: title, size: role == .main ? (subtitle == nil ? 21 : 19.5) : role == .waiting ? 18 : 17, fill: .plain(role == .waiting ? 0xDDF6FF : 0xFFF8E6), edge: 0.11, align: .center)
            if let subtitle { EmberLine(text: subtitle, size: 13, fill: .plain(0xFFE2B0), edge: 0.11, align: .center) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore).accessibilityLabel(Text([title, subtitle].compactMap { $0 }.joined(separator: ", ")))
    }
}

/// The gear and the chat bubble: drawn lines with a dark edge, 44 to touch.
struct EmberTableIcon: View {
    let symbol: LookTableIcon.Symbol

    var body: some View {
        EmberIcon(symbol: symbol == .menu ? "gearshape.fill" : "bubble.left.fill", size: 25, color: 0xF1DDB8).frame(width: 44, height: 44).contentShape(Rectangle())
    }
}
