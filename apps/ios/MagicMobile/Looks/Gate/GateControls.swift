import SwiftUI

/// Where the turn is: five small gates. The ones behind hold a little light, the open one is now, the rest are shut.
struct GatePhase: View {
    let model: LookPhaseModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    /// Drawn 106 wide.
    private var scale: CGFloat { model.width / 106 }
    /// Start, main phase, combat, second main phase, end.
    private var now: Int {
        switch model.progress {
        case ..<0.3: 0
        case ..<0.45: 1
        case ..<0.8: 2
        case ..<0.95: 3
        default: 4
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 4 * scale) {
                ForEach(0..<5, id: \.self) { index in
                    let open = index == now
                    GateDoorway(condition: open ? .open : index < now ? .past : .shut, yours: model.yours)
                        .frame(width: (open ? 18 : 13.5) * scale, height: (open ? 17 : 13.5) * scale)
                        .background { if open { ModernHalo(corner: 8, blur: 5, spread: 1, color: Color(hex: model.yours ? 0xFFF3C0 : 0xDCEAFF)) } }
                }
            }
            .frame(height: 17 * scale, alignment: .bottom)
            // The turn stands beside the phase; a long phase has the line to itself.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5 * scale) {
                    words(model.title)
                    words(String(localized: "Turn \(model.turn)")).opacity(0.8)
                }
                words(model.title)
                words(model.title).minimumScaleFactor(0.7)
            }
            .frame(height: 13.5 * scale)
            .padding(.top, 1.5 * scale)
        }
        .foregroundStyle(GateStyle.ink)
        .lineLimit(1)
        .frame(width: model.width, alignment: .leading)
        // They hang under the line of light, in the upper 33 of the frame's 44: in combat a creature that steps forward reaches into the
        // rest.
        .frame(height: 44 * scale, alignment: .top)
        .offset(y: 1 * scale)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: now)
        .accessibilityHidden(true)
    }

    private func words(_ words: String) -> some View { Text(verbatim: words).font(GateStyle.font(.label, size: 13.5 * scale)) }
}

private struct GateButtonRoleKey: EnvironmentKey { static let defaultValue = LookBoardButtonStyle.Role.main }

private extension EnvironmentValues {
    /// Which button the words stand on, for their size.
    var gateButtonRole: LookBoardButtonStyle.Role {
        get { self[GateButtonRoleKey.self] }
        set { self[GateButtonRoleKey.self] = newValue }
    }
}

/// A button of the middle row: a keystone, gold for what goes on, pale stone for the other answer; round stones for the rest.
struct GateBoardButton: View {
    let role: LookBoardButtonStyle.Role
    let lit: Bool
    let pressed: Bool
    let enabled: Bool
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion

    /// How thick the stone is.
    private let depth: CGFloat = 4
    private var sunk: CGFloat { !enabled ? depth : pressed ? 3 : 0 }

    var body: some View {
        label
            .environment(\.gateButtonRole, role)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(enabled || role == .waiting ? GateStyle.ink : GateStyle.offInk)
            .lineLimit(1)
            .padding(.horizontal, role == .round || role == .waiting ? 0 : 13)
            .padding(.bottom, role == .waiting ? 0 : depth)
            .offset(y: role == .waiting ? 0 : reduceMotion && pressed ? 0 : sunk)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { if role != .waiting { stone } }
            .brightness(pressed ? -0.05 : 0)
            // Under the line of light, not on it.
            .offset(y: 2)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: pressed ? 0.06 : 0.16), value: pressed)
    }

    @ViewBuilder private var stone: some View {
        let kind: GateBlockKind = role == .main ? .gold : .stone, sunk = reduceMotion && pressed ? 0 : sunk
        if role == .round {
            GateBlock(outline: Circle(), kind: kind, lit: lit, sunk: sunk, enabled: enabled).aspectRatio(40.0 / 44, contentMode: .fit)
        } else {
            GateBlock(outline: GateKeystone(), kind: kind, lit: lit, sunk: sunk, enabled: enabled)
        }
    }
}

enum GateBlockKind { case gold, stone, danger, blue }

/// A cut stone with real thickness, sinking as it is pressed; one that is not ready lies flat in the floor.
struct GateBlock<Outline: Shape>: View {
    let outline: Outline
    let kind: GateBlockKind
    var lit = false
    var depth: CGFloat = 4
    var sunk: CGFloat = 0
    var enabled = true

    var body: some View {
        ZStack {
            if enabled {
                outline.fill(side)
                    .padding(.top, depth)
                    .shadow(color: GateStyle.shadow.opacity(0.5), radius: 3, x: 3, y: sunk > 0 ? 0 : 2)
                face.padding(.bottom, depth).offset(y: sunk)
            } else {
                outline.fill(GateStyle.off).overlay(outline.stroke(GateStyle.stoneSide, lineWidth: 1.2)).padding(.top, depth)
            }
        }
    }

    private var side: Color {
        switch kind {
        case .gold: Color(hex: 0xA9560C)
        case .stone: GateStyle.stoneSide
        case .danger: Color(hex: 0x5E120C)
        case .blue: Color(hex: 0x1D2F5E)
        }
    }

    private var face: some View {
        Group {
            switch kind {
            case .gold: outline.fill(GateStyle.goldFace)
            case .danger: outline.fill(LinearGradient(stops: [.init(color: Color(hex: 0xC93B27), location: 0), .init(color: Color(hex: 0xBB2C1C), location: 0.55), .init(color: Color(hex: 0x9A1D12), location: 1)],
                                                      startPoint: .top, endPoint: .bottom))
            case .blue: outline.fill(LinearGradient(colors: [Color(hex: 0x4A68A8), Color(hex: 0x34508A)], startPoint: .top, endPoint: .bottom))
            case .stone where lit: outline.fill(GateStyle.openLight)
            case .stone: outline.fill(ImagePaint(image: Image("gate-stone"), scale: 3.2)).overlay(outline.fill(GateStyle.stoneSheen))
            }
        }
        .overlay(outline.stroke(LinearGradient(colors: [kind == .gold ? Color(hex: 0xFFF6D8) : .white.opacity(kind == .stone ? 1 : 0.5), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.25)), lineWidth: 1.3))
        .overlay { if lit { outline.stroke(GateStyle.goldLine, lineWidth: 1) } }
    }
}

/// A board button's words: one line, or a second smaller one that says where it leads.
struct GateBoardButtonLabel: View {
    let title: String
    let subtitle: String?
    @Environment(\.gateButtonRole) private var role

    private var size: CGFloat {
        switch role {
        case .main: subtitle == nil ? 23 : 20
        case .waiting: 19
        case .second, .round: title.count > 8 ? 18 : 20
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(GateStyle.font(.title, size: size)).minimumScaleFactor(13 / size).frame(height: subtitle == nil ? nil : 21)
            if let subtitle {
                Text(subtitle).font(GateStyle.font(.label, size: 13.5)).minimumScaleFactor(13 / 13.5).frame(height: 14)
            }
        }
        .lineLimit(1)
    }
}

/// The gear and the speech bubble: thin dark lines on the stone, 44 to touch.
struct GateTableIcon: View {
    let symbol: LookTableIcon.Symbol

    var body: some View {
        Sign(symbol: symbol)
            .stroke(GateStyle.ink, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            .frame(width: 24, height: 24)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .accessibilityHidden(true)
    }

    private struct Sign: Shape {
        let symbol: LookTableIcon.Symbol

        func path(in rect: CGRect) -> Path {
            Path { path in
                switch symbol {
                case .menu:
                    path.addEllipse(in: CGRect(x: 8.8, y: 8.8, width: 6.4, height: 6.4))
                    for ray in 0..<8 {
                        let angle = CGFloat(ray) * .pi / 4, x = cos(angle), y = sin(angle)
                        path.move(to: CGPoint(x: 12 + 6.2 * x, y: 12 + 6.2 * y))
                        path.addLine(to: CGPoint(x: 12 + 9.2 * x, y: 12 + 9.2 * y))
                    }
                case .chat:
                    path.move(to: CGPoint(x: 4.5, y: 5))
                    path.addLine(to: CGPoint(x: 19.5, y: 5))
                    path.addQuadCurve(to: CGPoint(x: 21, y: 6.5), control: CGPoint(x: 21, y: 5))
                    path.addLine(to: CGPoint(x: 21, y: 15.5))
                    path.addQuadCurve(to: CGPoint(x: 19.5, y: 17), control: CGPoint(x: 21, y: 17))
                    path.addLines([CGPoint(x: 19.5, y: 17), CGPoint(x: 11, y: 17), CGPoint(x: 6.5, y: 21), CGPoint(x: 6.5, y: 17), CGPoint(x: 4.5, y: 17)])
                    path.addQuadCurve(to: CGPoint(x: 3, y: 15.5), control: CGPoint(x: 3, y: 17))
                    path.addLine(to: CGPoint(x: 3, y: 6.5))
                    path.addQuadCurve(to: CGPoint(x: 4.5, y: 5), control: CGPoint(x: 3, y: 5))
                    path.closeSubpath()
                }
            }
            .applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24).concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
        }
    }
}
