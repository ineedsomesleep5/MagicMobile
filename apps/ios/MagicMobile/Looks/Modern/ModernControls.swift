import SwiftUI

/// Where the turn is: its name over a thin line that fills.
struct ModernPhase: View {
    let model: LookPhaseModel
    @Environment(\.modernDeck) private var deck
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(model.title)
                .font(ModernStyle.font(.serif(.bold), size: 17))
                .foregroundStyle(model.yours ? ModernStyle.ink : ModernStyle.theirs)
                .lineLimit(1).minimumScaleFactor(0.77)
                .shadow(color: .black, radius: 2, y: 1)
                .frame(width: model.width, height: 22, alignment: .leading)
            Capsule().fill(Color(hex: 0xFFFAF0, opacity: 0.28))
                .overlay(alignment: .leading) {
                    Capsule().fill(model.yours ? Color(hex: ModernStyle.accent(deck)) : ModernStyle.theirsLine)
                        .frame(width: model.width * min(1, max(0, model.progress)))
                }
                .frame(width: model.width, height: 2)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: model.progress)
    }
}

private struct ModernButtonRoleKey: EnvironmentKey { static let defaultValue = LookBoardButtonStyle.Role.main }

private extension EnvironmentValues {
    /// Which button the words stand on, for their size.
    var modernButtonRole: LookBoardButtonStyle.Role {
        get { self[ModernButtonRoleKey.self] }
        set { self[ModernButtonRoleKey.self] = newValue }
    }
}

/// A button of the middle row. It fills the frame it is given: 148 x 44 for the main one, 104 x 44 for the second, 44 round.
struct ModernBoardButton: View {
    let role: LookBoardButtonStyle.Role
    let lit: Bool
    let pressed: Bool
    let enabled: Bool
    let label: AnyView
    @Environment(\.modernDeck) private var deck
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        label
            .environment(\.modernButtonRole, role)
            .font(role == .round ? .system(size: 18, weight: .semibold) : ModernStyle.font(.serif(role == .main ? .heavy : .bold), size: role == .main ? 21 : 17))
            .foregroundStyle(words)
            .lineLimit(1)
            .padding(.horizontal, role == .round ? 0 : 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { ground }
            .overlay { if pressed, role != .waiting { Capsule().fill(.black.opacity(0.18)).allowsHitTesting(false) } }
            .contentShape(Capsule())
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(pressed ? ModernStyle.press : ModernStyle.release, value: pressed)
    }

    private var words: Color {
        switch role {
        case .main: Color(hex: enabled ? 0xFFF9F0 : 0xD9B9A6)
        case .second: enabled ? ModernStyle.ink : Color(hex: 0x98948C)
        case .round: !enabled ? Color(hex: 0x98948C) : lit ? Color(hex: ModernStyle.accent(deck)) : ModernStyle.ink
        case .waiting: ModernStyle.theirs
        }
    }

    @ViewBuilder private var ground: some View {
        switch role {
        case .main where enabled:
            Capsule().fill(ModernStyle.ember)
                .overlay(Capsule().strokeBorder(LinearGradient(colors: [Color(hex: 0xFFDCB4, opacity: 0.85), Color(hex: 0xFFDCB4, opacity: 0)], startPoint: .top, endPoint: .center),
                                                lineWidth: 0.75))
                .shadow(color: pressed ? .clear : Color(hex: 0xFF5414, opacity: 0.38), radius: 9, y: 4)
        case .main:
            Capsule().fill(ModernStyle.emberOff).overlay(Capsule().strokeBorder(Color(hex: 0xFFA06E, opacity: 0.28), lineWidth: 1))
        case .second, .round:
            Capsule().fill(ModernStyle.glass)
                .overlay(Capsule().strokeBorder(lit ? Color(hex: ModernStyle.accent(deck)) : ModernStyle.ink.opacity(enabled ? 0.34 : 0.16), lineWidth: lit ? 1.5 : 1))
                .shadow(color: .black.opacity(enabled && !pressed ? 0.5 : 0), radius: 5, y: 4)
        case .waiting:
            Color.clear
        }
    }
}

/// A board button's words: one line, or a second smaller one that says where it leads.
struct ModernBoardButtonLabel: View {
    let title: String
    let subtitle: String?
    @Environment(\.modernButtonRole) private var role

    private var size: CGFloat {
        switch role {
        case .main: subtitle != nil ? 21 : title.count < 9 ? 22 : 20
        case .waiting: 18
        case .second, .round: 17
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(ModernStyle.font(.serif(role == .main ? .heavy : .bold), size: size)).minimumScaleFactor(13 / size)
                .frame(height: subtitle == nil ? nil : 21)
            if let subtitle {
                Text(subtitle).font(ModernStyle.font(.serif(.bold), size: 14)).minimumScaleFactor(13 / 14).frame(height: 15)
            }
        }
        .lineLimit(1)
        .shadow(color: role == .main ? Color(hex: 0x5A1400, opacity: 0.8) : role == .waiting ? .black : .clear, radius: 1.5, y: 1)
    }
}

/// The gear and the chat bubble: thin lines on the table, 44 to touch.
struct ModernTableIcon: View {
    let symbol: LookTableIcon.Symbol

    var body: some View {
        Image(symbol == .menu ? "modern-gear" : "modern-chat").resizable()
            .foregroundStyle(Color(hex: 0xE9ECF2))
            .frame(width: 23, height: 23)
            .shadow(color: .black.opacity(0.8), radius: 1.5, y: 1)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}
