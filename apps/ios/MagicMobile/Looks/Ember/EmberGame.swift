import SwiftUI

// Ember's pieces inside a game and behind what opens over a page (LookGame.swift): everything is the slanted plate.

/// A large dark plate.
struct EmberPanel: View {
    let kind: LookPanel.Kind

    private static func slant(_ kind: LookPanel.Kind) -> CGFloat { switch kind { case .table: 9; case .menu: 8; case .slip: 5 } }
    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(EmberPlateShape(slant: slant(kind))) }

    var body: some View {
        let slant = Self.slant(kind), slip = kind == .slip
        EmberPlate(slant: slant, drop: slip ? nil : Color(hex: EmberStyle.cyan, opacity: 0.85))
            .overlay { if !slip { EmberPlateShape(slant: slant, inset: 1).fill(EmberStyle.blend([0x241548, EmberStyle.night])).opacity(0.7) } }
            .background { EmberPlateShape(slant: slant).fill(.black.opacity(0.01)).shadow(color: Color(hex: EmberStyle.ink, opacity: 0.9), radius: slip ? 7 : 16, y: slip ? 3 : 8) }
    }

    /// Cold light plays and green is a land alone (Caleb, 2027-01-01); gold is an ability, orange pays, cold light with a line is a target, red attacks, blue blocks.
    static let signals = LookSignals(
        playable: Color(hex: EmberStyle.cyan), land: Color(hex: 0x40FF80), ability: Color(hex: 0xFFD060), payable: Color(hex: 0xFF9A3C),
        target: Color(hex: EmberStyle.cyan), selected: Color(hex: EmberStyle.yellow), attacking: Color(hex: 0xFF3A44), blocking: Color(hex: 0x6F9BFF),
        source: Color(hex: EmberStyle.gold), mine: Color(hex: EmberStyle.cyan), theirs: Color(hex: EmberStyle.magenta))
}

/// One answer on a plate.
struct EmberRow: View {
    let state: LookRow.State

    var body: some View {
        switch state {
        case .plain: EmberPlate(slant: 7, edge: Color(hex: EmberStyle.lilac, opacity: 0.45), fill: Color(hex: 0x22163F), line: 1.2)
        case .chosen: EmberPlate(slant: 7, edge: EmberStyle.edge(true), fill: Color(hex: 0x0E4A62))
        case .danger: EmberPlate(slant: 7, edge: Color(hex: 0xFF5A6A), fill: Color(hex: 0x7A0F2A))
        }
    }
}

/// A tab at the table's edge, and what stands behind a few words over it.
struct EmberTabFace: View {
    var body: some View { EmberPlate(slant: 6) }
}
struct EmberPlateFace: View {
    var body: some View { EmberPlate(slant: 7) }
}

struct EmberChip: View {
    let on: Bool
    var body: some View { EmberPlate(slant: 7, on: on, line: 1.6) }
}

/// The wait: a light running round a ring.
struct EmberSpinnerSign: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height), line = side * 0.13
            ZStack {
                Circle().inset(by: line / 2).stroke(Color(hex: 0x3A2A66), lineWidth: line * 0.6)
                Circle().inset(by: line / 2).trim(from: 0.08, to: 0.75)
                    .stroke(AngularGradient(colors: [Color(hex: EmberStyle.magenta, opacity: 0), Color(hex: EmberStyle.magenta), Color(hex: EmberStyle.cyan)], center: .center, startAngle: .degrees(28), endAngle: .degrees(270)), style: StrokeStyle(lineWidth: line, lineCap: .butt))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}
