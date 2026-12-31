import SwiftUI

/// Where the turn is: its name over the turn's number and five steps on a thread, the present one alight.
struct InnPhase: View {
    let model: LookPhaseModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    /// Beginning, main, combat, second main, end.
    private var step: Int {
        switch model.progress {
        case ..<0.3: 0
        case ..<0.45: 1
        case ..<0.8: 2
        case ..<0.95: 3
        default: 4
        }
    }
    private var words: Color { model.yours ? InnStyle.title : InnStyle.theirs }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(model.title)
                .font(InnStyle.font(.title, 17)).minimumScaleFactor(0.7)
                .foregroundStyle(words)
                .frame(width: model.width, height: 22, alignment: .leading)
            HStack(spacing: 7) {
                Text("Turn \(model.turn)").font(InnStyle.font(.label, 14)).foregroundStyle(InnStyle.second).fixedSize()
                thread
            }
            .frame(width: model.width, height: 17, alignment: .leading)
        }
        .lineLimit(1)
        .shadow(color: Color(hex: 0x0A0402, opacity: 0.9), radius: 1.5, y: 1)
    }

    private var thread: some View {
        HStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { index in
                let here = index == step
                Circle().fill(here ? (model.yours ? InnStyle.notice : InnStyle.theirs) : InnStyle.track)
                    .frame(width: here ? 10 : 4.5, height: here ? 10 : 4.5)
                    .background { if here { Circle().fill(Color(hex: 0x4A1E08)).padding(-1.5) } }
                    .frame(maxWidth: .infinity)
            }
        }
        .background { Capsule().fill(InnStyle.track.opacity(0.7)).frame(height: 1.5).padding(.horizontal, 5) }
        .frame(maxWidth: 62)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: step)
    }
}

/// The buttons' outline: a bar whose long edges bow out in the middle. Its corners keep their shape at every width.
struct InnPlaque: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, e: CGFloat = 1.5
        // The shoulder, where the straight end meets the bow, and how round the corner is.
        let shoulder = h * 0.12, round = min(9, h * 0.2)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x, y: rect.minY + y) }
        return Path { path in
            path.move(to: at(e + round, shoulder))
            path.addCurve(to: at(w * 0.5, e), control1: at(w * 0.22, shoulder), control2: at(w * 0.28, e))
            path.addCurve(to: at(w - e - round, shoulder), control1: at(w * 0.72, e), control2: at(w * 0.78, shoulder))
            path.addQuadCurve(to: at(w - e, shoulder + round), control: at(w - e, shoulder))
            path.addLine(to: at(w - e, h - shoulder - round))
            path.addQuadCurve(to: at(w - e - round, h - shoulder), control: at(w - e, h - shoulder))
            path.addCurve(to: at(w * 0.5, h - e), control1: at(w * 0.78, h - shoulder), control2: at(w * 0.72, h - e))
            path.addCurve(to: at(e + round, h - shoulder), control1: at(w * 0.28, h - e), control2: at(w * 0.22, h - shoulder))
            path.addQuadCurve(to: at(e, h - shoulder - round), control: at(e, h - shoulder))
            path.addLine(to: at(e, shoulder + round))
            path.addQuadCurve(to: at(e + round, shoulder), control: at(e, shoulder))
        }
    }
}

private struct InnRoleKey: EnvironmentKey { static let defaultValue = LookBoardButtonStyle.Role.main }

private extension EnvironmentValues {
    /// Which button the words stand on, for their size.
    var innRole: LookBoardButtonStyle.Role {
        get { self[InnRoleKey.self] }
        set { self[InnRoleKey.self] = newValue }
    }
}

/// A button of the middle row: glowing ember for the main one, stitched leather for the second and the round ones.
struct InnBoardButton: View {
    let role: LookBoardButtonStyle.Role
    let lit: Bool
    let pressed: Bool
    let enabled: Bool
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        label
            .environment(\.innRole, role)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(words)
            .lineLimit(1)
            .padding(.horizontal, role == .round ? 0 : 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { ground }
            .overlay { if pressed { shape.fill(.black.opacity(0.2)).allowsHitTesting(false) } }
            .contentShape(Rectangle())
            .offset(y: pressed && !reduceMotion && role != .waiting ? 2 : 0)
            .animation(reduceMotion ? nil : pressed ? InnStyle.press : InnStyle.release, value: pressed)
    }

    private var words: Color {
        switch role {
        case .main: Color(hex: enabled ? 0xFFF7E4 : 0xD9BFA4)
        case .second: Color(hex: enabled ? 0xFFF1D6 : 0xCDB496)
        case .round: lit ? Color(hex: 0x3A1608) : Color(hex: enabled ? 0xFFE7B4 : 0xA08A6C)
        case .waiting: InnStyle.theirs
        }
    }

    private var shape: AnyShape { role == .round ? AnyShape(Circle()) : role == .waiting ? AnyShape(Path()) : AnyShape(InnPlaque()) }

    @ViewBuilder private var ground: some View {
        switch role {
        case .main: main
        case .second, .round: leather
        case .waiting: Color.clear
        }
    }

    private var main: some View {
        let fire: [UInt32] = enabled ? [0xD9501A, 0xC63A0C, 0xA82805] : [0x5A3324, 0x4A2719, 0x3C1D12]
        return ZStack {
            InnPlaque().stroke(Color(hex: 0x2A0C04), style: StrokeStyle(lineWidth: 5, lineJoin: .round))
                .shadow(color: .black.opacity(pressed ? 0.3 : 0.55), radius: pressed ? 1.5 : 4, y: pressed ? 1 : 5)
            InnPlaque().fill(LinearGradient(colors: fire.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom))
            if enabled {
                // The embers under it.
                InnPlaque().fill(EllipticalGradient(stops: [.init(color: Color(hex: 0xF08A2C), location: 0), .init(color: Color(hex: 0xE8641A, opacity: 0.3), location: 0.45),
                                                            .init(color: Color(hex: 0xE8641A, opacity: 0), location: 1)],
                                                    center: UnitPoint(x: 0.5, y: 1.06), startRadiusFraction: 0, endRadiusFraction: 0.72))
            }
            InnPlaque().stroke(LinearGradient(stops: [.init(color: Color(hex: 0xFFE2A8, opacity: enabled ? 1 : 0.35), location: 0), .init(color: Color(hex: 0xFFB060, opacity: 0.25), location: 0.3),
                                                      .init(color: Color(hex: 0x7A1A00, opacity: 0.7), location: 1)], startPoint: .top, endPoint: .bottom), lineWidth: 1.75)
                .padding(1.5)
        }
    }

    private var leather: some View {
        let stitch = StrokeStyle(lineWidth: 1.3, lineCap: .round, dash: [3.4, 2.8])
        return ZStack {
            shape.stroke(InnStyle.outline, style: StrokeStyle(lineWidth: 5, lineJoin: .round))
                .shadow(color: .black.opacity(pressed ? 0.3 : 0.5), radius: pressed ? 1.5 : 3.5, y: pressed ? 1 : 4)
            shape.fill(lit ? InnStyle.brass : enabled ? InnStyle.leather : InnStyle.leatherOff)
            shape.stroke(InnStyle.brass, lineWidth: 2).opacity(enabled ? 1 : 0.45)
            if !lit { shape.stroke(Color(hex: 0xF0CD8C, opacity: enabled ? 0.55 : 0.25), style: stitch).padding(5) }
        }
    }
}

/// A board button's words: one line, or a second smaller one that says where it leads.
struct InnBoardButtonLabel: View {
    let title: String
    let subtitle: String?
    @Environment(\.innRole) private var role

    private var size: CGFloat {
        switch role {
        case .main: subtitle != nil ? 20 : title.count < 10 ? 22 : 19.5
        case .waiting: 17
        case .second, .round: title.count < 9 ? 18 : title.count < 10 ? 16.5 : 15
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(InnStyle.font(.title, size)).minimumScaleFactor(13 / size)
                .frame(height: subtitle == nil ? nil : 20)
            if let subtitle {
                Text(subtitle).font(InnStyle.font(.label, 14)).minimumScaleFactor(13 / 14).frame(height: 14)
            }
        }
        .lineLimit(1)
        .shadow(color: role == .main ? Color(hex: 0x601400, opacity: 0.9) : Color(hex: InnStyle.shade), radius: role == .main ? 0.5 : 1, y: role == .main ? 1.5 : 1)
    }
}

/// The gear and the chat bubble: quiet brass-white lines on the felt, 44 to touch.
struct InnTableIcon: View {
    let symbol: LookTableIcon.Symbol

    var body: some View {
        Image(symbol == .menu ? "inn-gear" : "inn-chat").resizable()
            .foregroundStyle(InnStyle.second)
            .frame(width: 25, height: 25)
            .shadow(color: Color(hex: 0x0A0402, opacity: 0.95), radius: 1, y: 1)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}
