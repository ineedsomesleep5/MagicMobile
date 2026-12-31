import SwiftUI

/// Where the turn is: its name over a thread of foil with a star on it.
struct ArcanaPhase: View {
    let model: LookPhaseModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        let place = model.width * min(1, max(0, model.progress))
        VStack(alignment: .leading, spacing: 0) {
            Text(model.title)
                .font(ArcanaStyle.font(.text, 15))
                .foregroundStyle(Color(hex: model.yours ? ArcanaStyle.cloth : ArcanaStyle.softMoon))
                .lineLimit(1).minimumScaleFactor(0.8)
                .shadow(color: Color(hex: 0x050A25), radius: 1.5, y: 1)
                .frame(width: model.width, height: 20, alignment: .leading)
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: ArcanaStyle.cloth, opacity: 0.32)).frame(width: model.width, height: 1.25)
                Capsule().fill(Color(hex: model.yours ? ArcanaStyle.foil : 0x9DB4F5)).frame(width: place, height: 1.75)
                ArcanaStar().fill(Color(hex: model.yours ? ArcanaStyle.foilLight : ArcanaStyle.moonlight)).frame(width: 14, height: 14).offset(x: place - 7)
            }
            .frame(width: model.width, height: 14, alignment: .leading)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: model.progress)
    }
}

/// A star of four points.
private struct ArcanaStar: Shape {
    func path(in rect: CGRect) -> Path {
        let far = rect.width / 2, near = far * 0.28
        return Path { path in
            for corner in 0..<8 {
                let angle = CGFloat(corner) * .pi / 4 - .pi / 2, radius = corner % 2 == 0 ? far : near * 1.414
                let point = CGPoint(x: rect.midX + radius * cos(angle), y: rect.midY + radius * sin(angle))
                if corner == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }
}

private struct ArcanaRoleKey: EnvironmentKey { static let defaultValue = LookBoardButtonStyle.Role.main }

private extension EnvironmentValues {
    /// Which button the words stand on.
    var arcanaRole: LookBoardButtonStyle.Role {
        get { self[ArcanaRoleKey.self] }
        set { self[ArcanaRoleKey.self] = newValue }
    }
}

/// A button of the middle row, painted once for its size and state. It fills the frame it is given: 148 x 44 for the main one,
/// 104 x 44 for the second, 44 round.
struct ArcanaBoardButton: View {
    let role: LookBoardButtonStyle.Role
    let lit: Bool
    let pressed: Bool
    let enabled: Bool
    let label: AnyView
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        label
            .environment(\.arcanaRole, role)
            .font(role == .round ? .system(size: 18, weight: .bold) : ArcanaStyle.font(role == .main ? .title : .word, role == .main ? 21 : 16))
            .foregroundStyle(Color(hex: words))
            .lineLimit(1)
            .padding(.horizontal, role == .main ? 12 : role == .second ? 8 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if role != .waiting {
                    GeometryReader { proxy in
                        Image(uiImage: picture(proxy.size)).padding(-ArcanaArt.buttonEdge).allowsHitTesting(false)
                    }
                }
            }
            .contentShape(Capsule())
            .scaleEffect(pressed && !reduceMotion ? 0.98 : 1)
            .offset(y: pressed && !reduceMotion ? 1.5 : 0)
            .animation(pressed ? ArcanaStyle.press : ArcanaStyle.release, value: pressed)
    }

    private var words: UInt32 {
        switch role {
        case .main: enabled ? ArcanaStyle.ivory : 0xB9ACA6
        case .second: enabled ? ArcanaStyle.cloth : 0x8F93AE
        case .round: !enabled ? 0x8F93AE : lit ? ArcanaStyle.foilLight : ArcanaStyle.cloth
        case .waiting: ArcanaStyle.softMoon
        }
    }

    private func picture(_ size: CGSize) -> UIImage {
        let size = CGSize(width: max(1, size.width), height: max(1, size.height)), state: ArcanaArt.Press = !enabled ? .off : pressed ? .pressed : .normal
        return role == .main ? ArcanaArt.mainButton(size, state, scale: scale) : ArcanaArt.silkButton(size, state, lit: lit, scale: scale)
    }
}

/// A board button's words: one line, or a second smaller one that says where it leads.
struct ArcanaBoardButtonLabel: View {
    let title: String
    let subtitle: String?
    @Environment(\.arcanaRole) private var role

    private var size: CGFloat { role == .main ? (subtitle == nil ? 21 : 20) : role == .waiting ? 16.5 : 16 }

    var body: some View {
        VStack(spacing: 0) {
            ArcanaStyle.words(title, role == .main ? .title : .word, size).minimumScaleFactor(0.55).frame(height: subtitle == nil ? nil : 20)
            if let subtitle { Text(subtitle).font(ArcanaStyle.font(.text, 14)).minimumScaleFactor(0.85).frame(height: 16) }
        }
        .lineLimit(1)
        .shadow(color: role == .main ? Color(hex: 0x6E0F05, opacity: 0.6) : Color(hex: 0x050A25), radius: role == .waiting ? 1.5 : 0.75, y: 1)
    }
}

/// The gear and the chat bubble. The gear lies over the lily, so it has a small coin under it. 44 to touch.
struct ArcanaTableIcon: View {
    let symbol: LookTableIcon.Symbol
    @Environment(\.displayScale) private var scale

    var body: some View {
        Image(symbol == .menu ? "arcana-gear" : "arcana-chat").resizable()
            .foregroundStyle(Color(hex: ArcanaStyle.cloth))
            .frame(width: symbol == .menu ? 21 : 25, height: symbol == .menu ? 21 : 25)
            .shadow(color: Color(hex: 0x050A25), radius: 1, y: 1)
            .background { if symbol == .menu { Image(uiImage: ArcanaArt.silkButton(CGSize(width: 34, height: 34), .normal, lit: false, scale: scale)) } }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}
