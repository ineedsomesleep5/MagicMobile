import SwiftUI

// Ember's pieces inside a game and behind what opens over a page (LookGame.swift): everything is the plate of the board, dark, with its
// corners cut and a thin rim of brass.

/// A large dark plate.
struct EmberPanel: View {
    let kind: LookPanel.Kind

    private static func cut(_ kind: LookPanel.Kind) -> CGFloat { switch kind { case .table: 20; case .menu: 15; case .slip: 9 } }
    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(EmberPlateShape(cut: cut(kind))) }

    var body: some View {
        let cut = Self.cut(kind), slip = kind == .slip
        EmberPlate(cut: cut, rim: slip ? 2 : 3, fill: EmberStyle.blend([0x2C1B33, 0x1B1022, 0x120916]), foot: slip ? 2 : 4)
            .overlay(alignment: .bottom) {
                // The fire under it.
                if !slip {
                    EmberPlateShape(cut: cut, inset: 3).fill(EllipticalGradient(colors: [Color(hex: 0xFF6A1E, opacity: 0.2), Color(hex: 0xFF6A1E, opacity: 0)], center: UnitPoint(x: 0.5, y: 1.05), startRadiusFraction: 0, endRadiusFraction: 0.55))
                }
            }
            .background { EmberPlateShape(cut: cut).fill(.black.opacity(0.01)).shadow(color: Color(hex: 0x03010A, opacity: 0.85), radius: slip ? 7 : 16, y: slip ? 3 : 8) }
    }

    /// Green plays, as on the table of the design; gold is an ability, orange pays, cold light is a target, red attacks, blue blocks.
    static let signals = LookSignals(
        playable: Color(hex: 0x40FF80), land: Color(hex: 0x40FF80), ability: Color(hex: 0xFFD060), payable: Color(hex: 0xFF9A3C),
        target: Color(hex: 0x9FE8FF), selected: Color(hex: 0xFFE2A0), attacking: Color(hex: 0xFF4A24), blocking: Color(hex: 0x6F9BFF),
        source: Color(hex: 0xFFC257), mine: Color(hex: 0xFF9A3C), theirs: Color(hex: 0x35D8FF))
}

/// One answer on a plate.
struct EmberRow: View {
    let state: LookRow.State

    var body: some View {
        let shape = EmberPlateShape(cut: 8)
        switch state {
        case .plain: shape.fill(EmberStyle.blend([0x3A2640, 0x23152B])).overlay(shape.strokeBorder(Color(hex: 0xC9D2EC, opacity: 0.2), lineWidth: 1))
        case .chosen: shape.fill(EmberStyle.blend([0x7A4B2E, 0x4A2918])).overlay(shape.strokeBorder(EmberStyle.brassFill, lineWidth: 2))
        case .danger: shape.fill(EmberStyle.blend([0xA82A20, 0x5E0D10])).overlay(shape.strokeBorder(Color(hex: 0xFFB0A0, opacity: 0.55), lineWidth: 1.5))
        }
    }
}

struct EmberTabFace: View {
    var body: some View { EmberPlate(cut: 8, rim: 2, foot: 2) }
}

/// Behind a few words over the table.
struct EmberPlateFace: View {
    var body: some View { EmberPlate(cut: 9, rim: 2, foot: 2) }
}

struct EmberChip: View {
    let on: Bool

    var body: some View {
        let shape = EmberPlateShape(cut: 7)
        shape.inset(by: -1).fill(Color(hex: EmberStyle.ink))
            .overlay(shape.fill(on ? LookSkin.ember.goldFill : EmberStyle.blend([0x3A2640, 0x1D1124])))
            .overlay(shape.strokeBorder(on ? EmberStyle.blend([0xFFFBE6, 0xB9761F]) : EmberStyle.blend([0xC9D2EC, 0x4B5068]), lineWidth: 1).opacity(on ? 1 : 0.5))
    }
}

/// The wait: a spark running round a ring of brass.
struct EmberSpinnerSign: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height), line = side * 0.13
            ZStack {
                Circle().inset(by: line / 2).stroke(Color(hex: 0x6A4420, opacity: 0.6), lineWidth: line * 0.6)
                Circle().inset(by: line / 2).trim(from: 0.08, to: 0.75)
                    .stroke(AngularGradient(colors: [Color(hex: 0xFF6A1E, opacity: 0), Color(hex: 0xFF8A3C), Color(hex: 0xFFF0C8)], center: .center, startAngle: .degrees(28), endAngle: .degrees(270)), style: StrokeStyle(lineWidth: line, lineCap: .round))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}
