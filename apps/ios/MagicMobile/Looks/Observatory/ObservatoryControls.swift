import SwiftUI

private struct ObservatoryRoleKey: EnvironmentKey { static let defaultValue = LookBoardButtonStyle.Role.main }

private extension EnvironmentValues {
    /// Which button the words stand on, for their type.
    var observatoryRole: LookBoardButtonStyle.Role {
        get { self[ObservatoryRoleKey.self] }
        set { self[ObservatoryRoleKey.self] = newValue }
    }
}

/// A button of the middle row: a lamp for the main one, blue glass in a line of brass for the others. It fills the frame it is given.
struct ObservatoryBoardButton: View {
    let role: LookBoardButtonStyle.Role
    let lit: Bool
    let pressed: Bool
    let enabled: Bool
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        label
            .environment(\.observatoryRole, role)
            .font(role == .round ? .system(size: 18, weight: .semibold) : ObservatoryStyle.font(role == .second ? .name : .title, size: role == .main ? 22 : 17))
            .foregroundStyle(words)
            .lineLimit(1)
            .padding(.horizontal, role == .round || role == .waiting ? 0 : 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: role == .waiting ? .trailing : .center)
            .background { ground }
            .contentShape(Capsule(style: .circular))
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(pressed ? ObservatoryStyle.press : ObservatoryStyle.release, value: pressed)
    }

    private var words: Color {
        switch role {
        case .main: Color(hex: enabled ? 0x131A45 : 0x0D1436)
        case .second, .round: Color(hex: !enabled ? 0xA3AED3 : lit ? 0x131A45 : 0xFFFFFF)
        case .waiting: ObservatoryStyle.mist
        }
    }

    @ViewBuilder private var ground: some View {
        switch role {
        case .main:
            Capsule(style: .circular).fill(!enabled ? ObservatoryStyle.lampOff : pressed ? ObservatoryStyle.lampPressed : ObservatoryStyle.lamp)
                // White along the top, amber along the foot.
                .overlay(Capsule(style: .circular).inset(by: 0.6).stroke(LinearGradient(stops: [.init(color: .white.opacity(enabled && !pressed ? 0.95 : 0.15), location: 0), .init(color: .white.opacity(0), location: 0.35),
                                                                       .init(color: Color(hex: 0xA05A0A, opacity: 0), location: 0.65), .init(color: Color(hex: 0xA05A0A, opacity: 0.4), location: 1)],
                                                               startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
                .shadow(color: Color(hex: 0x020412, opacity: enabled && !pressed ? 0.7 : 0.35), radius: 5, y: 4)
        case .second, .round:
            Capsule(style: .circular).fill(!enabled ? AnyShapeStyle(Color(hex: 0x18265A)) : lit ? AnyShapeStyle(ObservatoryStyle.lamp) : AnyShapeStyle(ObservatoryStyle.glass))
                .overlay(Capsule(style: .circular).inset(by: 0.6).stroke(LinearGradient(colors: [.white.opacity(enabled ? 0.34 : 0.1), .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1))
                .overlay { if pressed { Capsule(style: .circular).fill(Color(hex: 0x020412, opacity: 0.28)) } }
                .background(Capsule(style: .circular).fill(Color(hex: ObservatoryStyle.night)).padding(-1))
                .background(Capsule(style: .circular).fill(Color(hex: enabled ? 0xB8975A : 0x6D6048)).padding(-1.9))
                .shadow(color: Color(hex: 0x020412, opacity: enabled && !pressed ? 0.6 : 0), radius: 4, y: 3)
        case .waiting:
            Color.clear
        }
    }
}

/// A board button's words: one line, or a second smaller one that says where it leads.
struct ObservatoryBoardButtonLabel: View {
    let title: String
    let subtitle: String?
    @Environment(\.observatoryRole) private var role

    private var size: CGFloat {
        switch role {
        case .main: subtitle == nil ? 22 : 21
        case .waiting: 18.5
        case .second, .round: 16
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(ObservatoryStyle.font(role == .main || role == .waiting ? .title : .name, size: size)).minimumScaleFactor(13 / size)
                .frame(height: subtitle == nil ? nil : 21)
            if let subtitle {
                Text(subtitle).font(ObservatoryStyle.font(.name, size: 14)).minimumScaleFactor(12 / 14).frame(height: 15)
            }
        }
        .lineLimit(1)
        .shadow(color: role == .main ? .clear : Color(hex: 0x020516, opacity: 0.85), radius: 1, y: 1)
    }
}

/// The gear under its brass lens, and the chat bubble as thin lines on the table. 44 to touch.
struct ObservatoryTableIcon: View {
    let symbol: LookTableIcon.Symbol

    var body: some View {
        ZStack {
            if symbol == .menu {
                Circle().fill(RadialGradient(colors: [Color(hex: 0x020516, opacity: 0.7), Color(hex: 0x020516, opacity: 0)], center: .center, startRadius: 18, endRadius: 29))
                    .frame(width: 58, height: 58).offset(y: 3)
                Image("observatory-lens").resizable().interpolation(.high).frame(width: 48, height: 48)
            }
            Image(symbol == .menu ? "observatory-gear" : "observatory-chat").resizable()
                .foregroundStyle(ObservatoryStyle.title)
                .frame(width: symbol == .menu ? 19 : 23, height: symbol == .menu ? 19 : 23)
                .shadow(color: Color(hex: 0x020516, opacity: 0.8), radius: 1.5, y: 1)
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .accessibilityHidden(true)
    }
}
