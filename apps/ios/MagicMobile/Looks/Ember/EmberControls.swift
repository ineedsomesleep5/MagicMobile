import SwiftUI

/// A slanted plate: near black with a thin edge in a dark line. At rest its edge is magenta, chosen its whole face is cyan. Everything one
/// presses or reads on is this.
struct EmberPlate: View {
    var slant: CGFloat = 8
    var edge = EmberStyle.edge(false)
    var fill = Color(hex: EmberStyle.night)
    var line: CGFloat = 2
    /// A hard shadow of this colour.
    var drop: Color? = nil
    var reach = CGSize(width: 4, height: 5)

    init(slant: CGFloat = 8, on: Bool = false, line: CGFloat = 2, drop: Color? = nil) {
        self.slant = slant; self.line = line; self.drop = drop
        edge = EmberStyle.edge(on); fill = Color(hex: on ? EmberStyle.cyan : EmberStyle.night)
    }
    init(slant: CGFloat = 8, edge: Color, fill: Color = Color(hex: EmberStyle.night), line: CGFloat = 2, drop: Color? = nil) {
        self.slant = slant; self.edge = edge; self.fill = fill; self.line = line; self.drop = drop
    }

    var body: some View {
        let shape = EmberPlateShape(slant: slant)
        ZStack {
            if let drop { shape.fill(drop).offset(reach) }
            shape.stroke(Color(hex: EmberStyle.ink), lineWidth: line + 3)
            shape.fill(fill)
            shape.stroke(edge, lineWidth: line)
        }
        .accessibilityHidden(true)
    }
}

/// The one yellow answer of a page, with its hard magenta shadow and the light it throws. Pressed, it goes down onto the shadow.
struct EmberSlab: View {
    let size: CGSize
    var pressed = false
    var enabled = true
    /// A band of light crosses it once, when it has arrived.
    var sweeps = false

    var body: some View {
        let slant = min(16, size.height * 0.22), shape = EmberPlateShape(slant: slant), deep = min(1, size.height / 74)
        ZStack {
            if enabled, !pressed {
                EmberGlow(outline: .plate(slant: slant), size: CGSize(width: size.width.rounded(), height: size.height.rounded()), kind: .glow(blur: 18 * deep, spread: 1), color: Color(hex: EmberStyle.yellow, opacity: 0.5))
            }
            shape.fill(Color(hex: enabled ? EmberStyle.magenta : 0x3A2A4A)).offset(x: 7 * deep, y: 8 * deep)
            ZStack {
                shape.fill(Color(hex: enabled ? EmberStyle.yellow : 0x8C8568))
                shape.inset(by: 3 * deep).fill(.white.opacity(enabled ? 0.38 : 0.12)).mask(alignment: .top) { Rectangle().frame(height: size.height * 0.42) }
                if sweeps, enabled { Color.clear.overlay { EmberSlabLight(size: size, after: (0.66 + 0.42) * EmberTime.quick + 0.1) }.clipShape(shape) }
            }
            .offset(x: pressed ? 5 * deep : 0, y: pressed ? 6 * deep : 0)
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

/// The words on a slab and the arrow at its end. The words stand in the middle while both have room, move over for the arrow where it gets
/// tight, and have the slab to themselves where the arrow would touch them.
struct EmberSlabWords: Layout {
    /// What the slab leaves of its box for its hard shadow.
    static let shadow = CGSize(width: 6, height: 7)
    let pad: CGFloat

    /// Where the words and the arrow lie in a slab of this size, from words of this width; no arrow where there is no room for it.
    static func lay(_ words: CGFloat, in slab: CGSize, pad: CGFloat, low: Bool = false) -> (words: ClosedRange<CGFloat>, arrow: CGFloat?) {
        let room = slab.height * 0.86, arrow = slab.width - slab.height * 0.56
        guard !low, slab.width > 184, words + pad + room <= slab.width else {
            let wide = min(words, max(10, slab.width - 2 * pad)), left = (slab.width - wide) / 2
            return (left...left + wide, nil)
        }
        let left = min((slab.width - words) / 2, slab.width - room - words)
        return (left...left + words, arrow)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let own = subviews[0].sizeThatFits(.unspecified)
        func fill(_ wanted: CGFloat?, _ own: CGFloat) -> CGFloat { wanted.map { $0.isFinite ? max($0, 0) : own } ?? own }
        return CGSize(width: fill(proposal.width, own.width + 2 * pad + Self.shadow.width), height: fill(proposal.height, own.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // A low one is the cyan plate, without a shadow.
        let low = bounds.height < EmberMenuButton.least, slab = low ? bounds.size : CGSize(width: bounds.width - Self.shadow.width, height: bounds.height - Self.shadow.height), place = Self.lay(subviews[0].sizeThatFits(.unspecified).width, in: slab, pad: pad, low: low)
        let y = bounds.minY + slab.height / 2
        subviews[0].place(at: CGPoint(x: bounds.minX + (place.words.lowerBound + place.words.upperBound) / 2, y: y), anchor: .center, proposal: ProposedViewSize(width: place.words.upperBound - place.words.lowerBound + 0.5, height: bounds.height))
        let tall = slab.height * 0.4
        subviews[1].place(at: CGPoint(x: bounds.minX + (place.arrow ?? -9000), y: y), anchor: .center, proposal: ProposedViewSize(width: tall * 0.55, height: tall))
    }
}

/// The arrow at a slab's end, in its ink.
struct EmberArrow: Shape {
    func path(in rect: CGRect) -> Path {
        Path { $0.addLines([CGPoint(x: rect.minX + rect.height * 0.12, y: rect.minY), CGPoint(x: rect.maxX, y: rect.midY), CGPoint(x: rect.minX, y: rect.maxY)]) }
            .strokedPath(StrokeStyle(lineWidth: rect.height * 0.24, lineJoin: .miter))
    }
}

/// Where the turn is, in two lines on the table.
struct EmberPhase: View {
    let model: LookPhaseModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            EmberLine(text: model.title, size: 23)
            EmberLine(text: String(localized: "Turn \(model.turn)"), size: 17, fill: .plain(model.yours ? EmberStyle.gold : EmberStyle.cyan))
        }
        .frame(width: model.width, alignment: .leading)
    }
}

private extension EnvironmentValues {
    /// Which button the words stand on, for their size and colour.
    @Entry var emberButtonRole = LookBoardButtonStyle.Role.main
}

/// A button of the middle row: 148 x 44 for the main one, 104 x 44 for the second, 44 square. Only the main one is yellow.
struct EmberBoardButton: View {
    let role: LookBoardButtonStyle.Role
    let lit: Bool
    let pressed: Bool
    let enabled: Bool
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        let down = pressed && !reduceMotion && role != .waiting
        label
            .environment(\.emberButtonRole, role)
            .font(role == .round ? .system(size: 17, weight: .bold) : EmberStyle.font(.title, 21)).textCase(.uppercase)
            .foregroundStyle(role == .main || lit ? Color(hex: EmberStyle.ink) : EmberStyle.text)
            .opacity(enabled || role == .waiting ? 1 : 0.55)
            .lineLimit(1)
            .padding(.horizontal, role == .round || role == .waiting ? 0 : 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .offset(x: down && role == .main ? 3 : 0, y: down ? role == .main ? 3.5 : 1.5 : 0)
            .background { ground }
            .contentShape(Rectangle())
            .animation(pressed ? EmberStyle.press : EmberStyle.release, value: pressed)
    }

    @ViewBuilder private var ground: some View {
        switch role {
        case .main: GeometryReader { EmberSlab(size: CGSize(width: $0.size.width - 5, height: $0.size.height - 5), pressed: pressed, enabled: enabled) }
        case .second: EmberPlate(slant: 9, on: lit).brightness(pressed ? 0.08 : 0).padding(.vertical, 2)
        case .round: EmberPlate(slant: 7, on: lit).brightness(pressed ? 0.08 : 0).padding(2)
        case .waiting: Color.clear
        }
    }
}

/// A board button's words: one line, or a second smaller one that says where it leads.
struct EmberBoardButtonLabel: View {
    let title: String
    let subtitle: String?
    @Environment(\.emberButtonRole) private var role

    var body: some View {
        let main = role == .main, color = main ? EmberStyle.ink : role == .waiting ? EmberStyle.frost : EmberStyle.paper
        VStack(spacing: 4.5) {
            EmberLine(text: title, size: main ? (subtitle == nil ? 27 : 24) : role == .waiting ? 21 : 20, fill: .plain(color), edge: role == .waiting ? 0.1 : 0, align: .center)
            if let subtitle { EmberLine(text: subtitle, size: 15, face: .label, fill: .plain(main ? 0x3A2A10 : EmberStyle.pale), edge: role == .waiting ? 0.1 : 0, align: .center) }
        }
        .frame(maxWidth: .infinity).padding(.trailing, main ? 5 : 0)
        .accessibilityElement(children: .ignore).accessibilityLabel(Text([title, subtitle].compactMap { $0 }.joined(separator: ", ")))
    }
}

/// The gear and the chat bubble: drawn lines with a dark edge, 44 to touch.
struct EmberTableIcon: View {
    let symbol: LookTableIcon.Symbol

    var body: some View {
        EmberIcon(symbol: symbol == .menu ? "gearshape.fill" : "bubble.left.fill", size: 25).frame(width: 44, height: 44).contentShape(Rectangle())
    }
}
