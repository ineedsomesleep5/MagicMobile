import SwiftUI
import UIKit

// The Gate's pieces inside a game and behind what opens over a page (LookGame.swift): dark blue stone in frames of the pale one, with
// light from above. By night the words on them are white; the same pieces open over the pale pages, where the words are dark.

// MARK: Panels

/// A window in the wall: a pale stone frame with a row of carved suns along its lintel. Inside, the blue of the evening with light
/// falling in from the top, or by day a smooth pale slab. The frame stands half outside the panel's own edge.
struct GatePanel: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(Rectangle()) }

    /// How large the frame is drawn: 1 is a lintel 18 points high.
    private var scale: CGFloat {
        switch kind {
        case .table: 1
        case .menu: 0.78
        case .slip: 0.6
        }
    }

    var body: some View {
        GateFrame(scale: scale)
            .background { ground.padding(4) }
            .padding(-10 * scale)
            .background(Rectangle().fill(.black.opacity(0.55)).offset(y: 6).blur(radius: 12))
    }

    private var ground: some View {
        let night = LookSkin.night
        return GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: night ? [Color(hex: 0x1F3868), Color(hex: 0x122344)] : [Color(hex: 0xF8F0E4), Color(hex: 0xE9DDCD)], startPoint: .top, endPoint: .bottom)
                // Light through the arch above.
                RadialGradient(colors: [(night ? Color(hex: 0x6E93D6) : .white).opacity(night ? 0.5 : 0.9), .clear], center: UnitPoint(x: 0.5, y: -0.05), startRadius: 0, endRadius: max(120, proxy.size.width * 0.75))
                // The frame's shadow on what lies behind it.
                Rectangle().stroke(.black.opacity(night ? 0.55 : 0.28), lineWidth: 18 * scale).blur(radius: 5 * scale).offset(y: 3 * scale).clipped()
            }
        }
    }

    /// The table is the palest of all: what you can do shines sky blue, what pays or is chosen in the gate's gold.
    static let signals = LookSignals(
        playable: Color(hex: 0x58D0FF), land: Color(hex: 0x4BF06A), ability: Color(hex: 0xFFD21F), payable: Color(hex: 0xFF8F33),
        target: Color(hex: 0xFFFFFF), selected: Color(hex: 0xFFC14A), attacking: Color(hex: 0xFF4E24), blocking: Color(hex: 0x7C9BFF),
        source: Color(hex: 0xFFC14A), mine: Color(hex: 0x58D0FF), theirs: Color(hex: 0xFF4B36))
}

/// The stone frame alone, drawn from its carved pieces: corners keep their shape, the suns keep their distance, the jambs run on.
struct GateFrame: View {
    let scale: CGFloat

    var body: some View {
        Canvas(opaque: false, rendersAsynchronously: false) { context, size in
            func piece(_ name: String) -> GraphicsContext.ResolvedImage { context.resolve(Image("gate-frame-" + name).interpolation(.high)) }
            let corner = CGSize(width: 16 * scale, height: 18.7 * scale), jamb = 14.3 * scale, foot = 18.3 * scale
            guard size.width > corner.width * 2, size.height > corner.height + foot else { return }
            let side = piece("jamb"), run = size.height - corner.height - foot, length = min(run, 156.7 * scale)
            for right in [false, true] {
                var mirror = context
                if right { mirror.translateBy(x: size.width, y: 0); mirror.scaleBy(x: -1, y: 1) }
                // Every second length is turned over, so the marble runs on without a joint.
                let count = max(1, Int((run / length).rounded(.up))), tall = run / CGFloat(count)
                for at in 0..<count {
                    var layer = mirror
                    layer.translateBy(x: 0, y: corner.height + tall * CGFloat(at) + (at % 2 == 1 ? tall : 0))
                    if at % 2 == 1 { layer.scaleBy(x: 1, y: -1) }
                    layer.draw(side, in: CGRect(x: 0, y: -0.3, width: jamb, height: tall + 0.6))
                }
                mirror.draw(piece("corner"), in: CGRect(origin: .zero, size: corner))
                mirror.draw(piece("foot"), in: CGRect(x: 0, y: size.height - foot, width: corner.width, height: foot))
            }
            let between = size.width - corner.width * 2, suns = max(1, Int((between / (17.3 * scale)).rounded())), wide = between / CGFloat(suns), sun = piece("sun")
            for at in 0..<suns { context.draw(sun, in: CGRect(x: corner.width + wide * CGFloat(at) - 0.2, y: 0, width: wide + 0.4, height: corner.height)) }
            context.draw(piece("sill"), in: CGRect(x: corner.width - 0.2, y: size.height - foot, width: between + 0.4, height: foot))
        }
        .overlay(Rectangle().strokeBorder(GateStyle.stoneLine.opacity(0.8), lineWidth: 0.8))
    }
}

/// An answer is a course of cut stone: blue by night, pale by day. The chosen one has light in it.
struct GateRow: View {
    let state: LookRow.State

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3.5, style: .continuous), night = LookSkin.night
        let face: [UInt32] = switch state {
        case .plain: night ? [0x35558F, 0x26437A] : [0xFFFAF1, 0xEEE2D1]
        case .chosen: night ? [0xA06F1E, 0x7A4D10] : [0xFFF3CE, 0xFFD276]
        case .danger: night ? [0x9E2A20, 0x75170F] : [0xF7CFC6, 0xEDAA9C]
        }
        let edge = Color(hex: state == .danger ? 0xFFAB98 : state == .chosen ? 0xFFE08A : night ? 0x86A3DA : 0xFFFFFF)
        return shape.fill(LinearGradient(colors: face.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom))
            // Chiselled: a lit upper edge, a dark lower one.
            .overlay(shape.strokeBorder(LinearGradient(stops: [.init(color: edge.opacity(0.95), location: 0), .init(color: edge.opacity(0.25), location: 0.35), .init(color: .black.opacity(0.35), location: 1)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            .background(shape.fill(Color(hex: night ? 0x060D1C : 0x6E5F48)).padding(-1).offset(y: 1.5))
            .overlay { if state == .chosen { shape.strokeBorder(Color(hex: 0xFFD978), lineWidth: 1.5) } }
    }
}

// MARK: Small pieces over the table

/// A small gate turned on its side at the edge of the table: pale stone round blue.
struct GateTabFace: View {
    var body: some View {
        let outer = UnevenRoundedRectangle(topLeadingRadius: 13, bottomLeadingRadius: 13, style: .continuous)
        let inner = UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10, style: .continuous)
        ZStack {
            outer.fill(LinearGradient(colors: [Color(hex: 0xFFF8EA), Color(hex: 0xCDBB9F)], startPoint: .top, endPoint: .bottom))
                .overlay(outer.stroke(GateStyle.stoneLine, lineWidth: 1))
            inner.fill(LinearGradient(colors: [Color(hex: 0x24407A), GateStyle.navy], startPoint: .top, endPoint: .bottom))
                .overlay(inner.strokeBorder(Color(hex: GateStyle.outline), lineWidth: 1)).padding([.leading, .vertical], 3.2)
        }
        .background(outer.fill(GateStyle.shadow.opacity(0.45)).offset(x: -1, y: 3).blur(radius: 3))
    }
}

/// The plate that carries a life total, longer: blue stone between two pale lines.
struct GatePlateFace: View {
    var body: some View {
        let stone = GateKeystone(lean: 6)
        stone.fill(Color(hex: GateStyle.outline)).padding(-3.2).offset(y: 1.5)
            .overlay(stone.fill(LinearGradient(colors: [Color(hex: 0xFFF8EA), Color(hex: 0xD2C2A8)], startPoint: .top, endPoint: .bottom)).padding(-2.4))
            .overlay(stone.fill(LinearGradient(colors: [Color(hex: 0x2A4A8A), GateStyle.navy], startPoint: .top, endPoint: .bottom)))
            .overlay(stone.stroke(Color(hex: GateStyle.outline, opacity: 0.9), lineWidth: 0.8))
            .background(stone.fill(GateStyle.shadow.opacity(0.5)).offset(y: 5).blur(radius: 5))
    }
}

/// A word that narrows a list: a shut niche, or an open one with the light on.
struct GateChip: View {
    let on: Bool

    var body: some View {
        GeometryReader { proxy in
            let arch = min(13, proxy.size.height * 0.34), night = LookSkin.night
            let shape = UnevenRoundedRectangle(topLeadingRadius: arch, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: arch, style: .continuous)
            if on {
                shape.fill(GateStyle.openLight)
                    .overlay(shape.strokeBorder(Color(hex: 0x8A5410), lineWidth: 1.2))
                    .background { shape.fill(GateStyle.stoneFace).padding(-2.2).overlay(shape.stroke(GateStyle.stoneSide, lineWidth: 1).padding(-2.2)) }
            } else {
                shape.fill(LinearGradient(colors: (night ? [0x2A4679, 0x1E3563] : [0xFFFBF3, 0xF0E4D3]).map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom))
                    .overlay(shape.strokeBorder(LinearGradient(colors: night ? [Color(hex: 0x8FABDF, opacity: 0.8), Color(hex: 0x8FABDF, opacity: 0.3)] : [GateStyle.stoneSide.opacity(0.5), GateStyle.stoneSide], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            }
        }
    }
}

// MARK: The wait

/// The gate's ring of wedge stones, the light running round it.
struct GateSpinnerSign: View {
    private struct Wedge: Shape {
        let at: Int

        func path(in rect: CGRect) -> Path {
            let middle = CGPoint(x: rect.midX, y: rect.midY), radius = min(rect.width, rect.height) / 2, from = Double(at) * 45 - 90 + 4, to = from + 37
            return Path { path in
                path.addArc(center: middle, radius: radius, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
                path.addArc(center: middle, radius: radius * 0.6, startAngle: .degrees(to), endAngle: .degrees(from), clockwise: true)
                path.closeSubpath()
            }
        }
    }

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { at in
                let light = Double(at) / 7
                Wedge(at: at).fill(LookSkin.night ? Color(hex: 0x7F8FB5) : Color(hex: 0xBBAB91))
                    .overlay(Wedge(at: at).fill(Color(hex: 0xFFB93C)).opacity(light * light))
                    .overlay(Wedge(at: at).stroke(LookSkin.night ? Color(hex: GateStyle.outline) : GateStyle.stoneLine.opacity(0.75), lineWidth: 0.7))
            }
        }
    }
}
