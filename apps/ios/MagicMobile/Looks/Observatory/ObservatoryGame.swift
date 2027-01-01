import SwiftUI

// Observatory's pieces inside a game and behind what opens over a page (LookGame.swift): blue lacquer in turned brass, smoked glass for an
// answer, one glass planet that marks what is chosen.

enum ObservatoryMetal {
    /// Turned brass, lit from the upper left.
    static let rim = LinearGradient(stops: [.init(color: Color(hex: 0xFFE9B8), location: 0), .init(color: Color(hex: 0xC99A52), location: 0.22), .init(color: Color(hex: 0x6B4A1E), location: 0.5),
                                            .init(color: Color(hex: 0xB98742), location: 0.78), .init(color: Color(hex: 0xF0CB86), location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let groove = Color(hex: 0x120B04)
    static let lacquer = LinearGradient(stops: [.init(color: Color(hex: 0x1B3070), location: 0), .init(color: Color(hex: 0x101F52), location: 0.4), .init(color: Color(hex: 0x0A1439), location: 1)], startPoint: .top, endPoint: .bottom)
    /// Light along a glass's upper lip.
    static let lip = LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0)], startPoint: .top, endPoint: .center)
}

/// A plate whose upper edge bows like the dome's ring.
struct ObservatoryPlateShape: InsettableShape {
    let corner: CGFloat, bow: CGFloat
    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> ObservatoryPlateShape { var shape = self; shape.inset += amount; return shape }

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: inset, dy: inset), radius = max(0, min(corner - inset, box.width / 2, box.height / 2)), fall = min(bow, max(0, box.height / 2 - radius))
        guard box.width > 0, box.height > 0 else { return Path() }
        return Path { path in
            path.move(to: CGPoint(x: box.minX, y: box.minY + fall + radius))
            path.addQuadCurve(to: CGPoint(x: box.minX + radius, y: box.minY + fall * 0.86), control: CGPoint(x: box.minX, y: box.minY + fall))
            path.addQuadCurve(to: CGPoint(x: box.maxX - radius, y: box.minY + fall * 0.86), control: CGPoint(x: box.midX, y: box.minY - fall * 0.86))
            path.addQuadCurve(to: CGPoint(x: box.maxX, y: box.minY + fall + radius), control: CGPoint(x: box.maxX, y: box.minY + fall))
            path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - radius))
            path.addArc(center: CGPoint(x: box.maxX - radius, y: box.maxY - radius), radius: radius, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
            path.addLine(to: CGPoint(x: box.minX + radius, y: box.maxY))
            path.addArc(center: CGPoint(x: box.minX + radius, y: box.maxY - radius), radius: radius, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
            path.closeSubpath()
        }
    }
}

// MARK: Panels

/// A lacquer plate set in brass. The large one over the table hangs from an engraved arc with the gold planet at its crown, and the star
/// chart is engraved in its ground.
struct ObservatoryPanel: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(shape(kind)) }

    private static func shape(_ kind: LookPanel.Kind) -> ObservatoryPlateShape {
        switch kind {
        case .table: ObservatoryPlateShape(corner: 24, bow: 12)
        case .menu: ObservatoryPlateShape(corner: 20, bow: 0)
        case .slip: ObservatoryPlateShape(corner: 14, bow: 0)
        }
    }

    var body: some View {
        let shape = Self.shape(kind), bezel: CGFloat = kind == .table ? 5 : kind == .menu ? 3.5 : 2
        ZStack {
            shape.inset(by: -bezel).fill(ObservatoryMetal.groove).shadow(color: ObservatoryStyle.shade.opacity(0.85), radius: kind == .slip ? 6 : 16, y: kind == .slip ? 3 : 9)
            shape.fill(ObservatoryMetal.lacquer)
            if kind != .slip {
                GeometryReader { proxy in
                    Image("observatory-chart").resizable().frame(width: max(proxy.size.width, 300), height: max(proxy.size.width, 300) * 1.5)
                        .opacity(0.1).frame(width: proxy.size.width, height: proxy.size.height)
                }
                .clipShape(shape)
            }
            // The bezel lies outside what the panel holds, so nothing runs over it.
            shape.inset(by: -bezel / 2).stroke(ObservatoryMetal.rim, lineWidth: bezel)
            shape.inset(by: -bezel + 0.4).stroke(Color(hex: 0xFFF3D2).opacity(0.5), lineWidth: 0.8)
            shape.inset(by: 0.6).stroke(ObservatoryMetal.groove.opacity(0.9), lineWidth: 1.2)
            if kind != .slip { shape.inset(by: 4.5).stroke(ObservatoryStyle.brass.opacity(0.32), lineWidth: 0.8) }
            if kind == .table { GeometryReader { proxy in crown(proxy.size.width) } }
        }
    }

    /// The orbit's engraved band, arched over the plate.
    private func crown(_ width: CGFloat) -> some View {
        let wide = width * 1.34, high = wide * 381 / 1290
        return ZStack(alignment: .top) {
            Image("observatory-orbit").resizable().interpolation(.high).frame(width: wide, height: high)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: .black, location: 0.62)], startPoint: .top, endPoint: .bottom))
                .scaleEffect(y: -1)
                .frame(width: width + 14, height: high, alignment: .top).clipped()
                // Its ends go into the knobs.
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.012), .init(color: .black, location: 0.04), .init(color: .black, location: 0.96), .init(color: .clear, location: 0.988)], startPoint: .leading, endPoint: .trailing))
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.36), .init(color: .clear, location: 0.44)], startPoint: .top, endPoint: .bottom))
                .shadow(color: ObservatoryStyle.shade.opacity(0.8), radius: 5, y: 3)
            // Turned brass knobs where the band ends.
            HStack { knob; Spacer(minLength: 0); knob }.frame(width: width + 24).offset(y: wide * 0.054)
            ObservatoryTraveller(size: 22).offset(y: -9)
        }
        .frame(width: width, alignment: .top).offset(y: -wide * 0.072)
    }

    private var knob: some View {
        Circle().fill(RadialGradient(stops: [.init(color: Color(hex: 0xFFF1CC), location: 0), .init(color: Color(hex: 0xD9A95C), location: 0.35), .init(color: Color(hex: 0x6B4317), location: 0.85), .init(color: Color(hex: 0x3A220A), location: 1)],
                                     center: UnitPoint(x: 0.36, y: 0.3), startRadius: 0, endRadius: 17))
            .overlay(Circle().inset(by: 4.5).stroke(ObservatoryMetal.groove.opacity(0.35), lineWidth: 1))
            .overlay(Circle().stroke(ObservatoryMetal.groove.opacity(0.8), lineWidth: 1))
            .shadow(color: ObservatoryStyle.shade.opacity(0.8), radius: 3, y: 2).frame(width: 26, height: 26)
    }

    static let signals = LookSignals(
        playable: Color(hex: 0x7FE3FF), land: Color(hex: 0x6BFF7A), ability: Color(hex: 0xFFE03A), payable: Color(hex: 0xFF9E4D),
        target: Color(hex: 0xFFFFFF), selected: Color(hex: 0xFFE3A3), attacking: Color(hex: 0xFF5A2E), blocking: Color(hex: 0xB79BFF),
        source: Color(hex: 0xFFCE78), mine: Color(hex: 0x8FE6FF), theirs: Color(hex: 0xFF614A))
}

/// An answer: smoked glass let into the lacquer. The chosen one is lit from behind and the planet stands on its rim; ruby is danger.
struct ObservatoryRow: View {
    let state: LookRow.State

    var body: some View {
        GeometryReader { proxy in
            // One line has round ends. An answer of several lines gets a plate that stands out a little above and below its words, with
            // corners that keep clear of them.
            let tall = proxy.size.height > 58
            face(RoundedRectangle(cornerRadius: tall ? 17 : 23, style: .circular)).padding(.vertical, tall ? -3 : 0)
        }
    }

    private func face(_ shape: RoundedRectangle) -> some View {
        ZStack {
            shape.fill(fill)
            if state == .chosen { shape.fill(RadialGradient(colors: [ObservatoryStyle.glow.opacity(0.42), ObservatoryStyle.glow.opacity(0.05)], center: .leading, startRadius: 0, endRadius: 210)) }
            shape.inset(by: 1.6).stroke(ObservatoryMetal.lip, lineWidth: 1)
            shape.inset(by: 0.6).stroke(edge, lineWidth: state == .chosen ? 1.8 : 1)
        }
        .overlay(alignment: .leading) { if state == .chosen { ObservatoryTraveller(size: 13).offset(x: -5.5) } }
    }

    private var fill: LinearGradient {
        switch state {
        case .plain: LinearGradient(colors: [Color(hex: 0x2C4690, opacity: 0.78), Color(hex: 0x172B66, opacity: 0.78)], startPoint: .top, endPoint: .bottom)
        case .chosen: LinearGradient(colors: [Color(hex: 0x3A4C86), Color(hex: 0x26315F)], startPoint: .top, endPoint: .bottom)
        case .danger: LinearGradient(colors: [Color(hex: 0xA62C3D), Color(hex: 0x651226)], startPoint: .top, endPoint: .bottom)
        }
    }
    private var edge: AnyShapeStyle {
        switch state {
        case .plain: AnyShapeStyle(ObservatoryStyle.brass.opacity(0.5))
        case .chosen: AnyShapeStyle(ObservatoryStyle.lit)
        case .danger: AnyShapeStyle(Color(hex: 0xE9A08F).opacity(0.85))
        }
    }
}

// MARK: Small pieces over the table

/// A brass-rimmed knob at a card's or the table's edge.
struct ObservatoryTabFace: View {
    var body: some View {
        GeometryReader { proxy in
            let radius = min(proxy.size.width * 0.62, proxy.size.height / 2)
            let shape = UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: radius, style: .circular)
            ZStack {
                shape.fill(ObservatoryMetal.rim).shadow(color: ObservatoryStyle.shade.opacity(0.8), radius: 4, x: -1, y: 2)
                shape.fill(ObservatoryMetal.groove).padding(.leading, 2).padding(.vertical, 2)
                UnevenRoundedRectangle(topLeadingRadius: radius - 3, bottomLeadingRadius: radius - 3, style: .circular).fill(ObservatoryMetal.lacquer).padding(.leading, 3).padding(.vertical, 3)
            }
        }
    }
}

/// Dark glass in a brass wire, for a few words over the table.
struct ObservatoryPlate: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .circular)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(hex: 0x15265C, opacity: 0.97), Color(hex: 0x0A1338, opacity: 0.97)], startPoint: .top, endPoint: .bottom))
                .shadow(color: ObservatoryStyle.shade.opacity(0.7), radius: 6, y: 3)
            shape.inset(by: 2).stroke(ObservatoryMetal.lip.opacity(0.7), lineWidth: 1)
            shape.inset(by: 0.7).stroke(ObservatoryMetal.rim, lineWidth: 1.4)
        }
    }
}

/// A word that narrows a list: a dark glass bead on the page, the lamp when it is on.
struct ObservatoryChip: View {
    let on: Bool

    var body: some View {
        let shape = Capsule(style: .circular)
        ZStack {
            if on {
                shape.fill(ObservatoryStyle.lamp).shadow(color: ObservatoryStyle.glow.opacity(0.4), radius: 7)
                shape.inset(by: 0.6).stroke(LinearGradient(colors: [.white.opacity(0.95), Color(hex: 0xA05A0A, opacity: 0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
            } else {
                shape.fill(LinearGradient(colors: [Color(hex: 0x14235A), Color(hex: 0x0A1439)], startPoint: .top, endPoint: .bottom))
                shape.inset(by: 1.6).stroke(ObservatoryMetal.lip.opacity(0.6), lineWidth: 1)
                shape.inset(by: 0.5).stroke(ObservatoryStyle.brass.opacity(0.75), lineWidth: 1)
            }
        }
    }
}

/// The wait: the gold planet on its round, its light trailing behind it.
struct ObservatorySpinnerSign: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height), planet = side * 0.3, line = max(1.4, side * 0.07)
            ZStack {
                Circle().stroke(ObservatoryStyle.casing, lineWidth: line)
                Circle().stroke(AngularGradient(stops: [.init(color: ObservatoryStyle.wire.opacity(0.45), location: 0), .init(color: ObservatoryStyle.wire.opacity(0.45), location: 0.4), .init(color: ObservatoryStyle.lit, location: 1)],
                                                center: .center, startAngle: .degrees(-90), endAngle: .degrees(270)), lineWidth: line)
                ObservatoryTraveller(size: planet).offset(y: -(side - planet) / 2)
            }
            .padding(planet / 2).frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
