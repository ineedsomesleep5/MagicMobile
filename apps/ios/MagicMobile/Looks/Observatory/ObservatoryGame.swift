import SwiftUI

// Observatory's pieces inside a game and behind what opens over a page (LookGame.swift).

struct ObservatoryPanel: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(shape(kind)) }

    private static func shape(_ kind: LookPanel.Kind) -> RoundedRectangle { RoundedRectangle(cornerRadius: kind == .table ? 26 : 18, style: .continuous) }

    var body: some View {
        let shape = Self.shape(kind)
        shape.fill(LinearGradient(colors: [Color(hex: 0x1A2F66, opacity: 0.98), Color(hex: 0x0C1740, opacity: 0.98)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(ObservatoryStyle.brass, lineWidth: 1.5))
            .background(shape.fill(.black.opacity(0.5)).offset(y: 5).blur(radius: 10))
    }

    static let signals = LookSignals(
        playable: Color(hex: 0xCFE0FF), land: Color(hex: 0x6BFF7A), ability: Color(hex: 0xFFE03A), payable: Color(hex: 0xFF9E4D),
        target: Color(hex: 0xFFFFFF), selected: Color(hex: 0xFFE3A3), attacking: Color(hex: 0xFF5A2E), blocking: Color(hex: 0xCFD6FF),
        source: Color(hex: 0xFFCE78), mine: Color(hex: 0xCFE0FF), theirs: Color(hex: 0xFF614A))
}

struct ObservatoryRow: View {
    let state: LookRow.State

    var body: some View {
        let shape = Capsule()
        switch state {
        case .plain: shape.fill(Color(hex: 0x3A5AA8, opacity: 0.28)).overlay(shape.strokeBorder(ObservatoryStyle.brass.opacity(0.4), lineWidth: 1))
        case .chosen: shape.fill(ObservatoryStyle.glow.opacity(0.24)).overlay(shape.strokeBorder(ObservatoryStyle.brassBright, lineWidth: 1.5))
        case .danger: shape.fill(Color(hex: 0x6E1712, opacity: 0.92)).overlay(shape.strokeBorder(Color(hex: 0xFF9A86, opacity: 0.7), lineWidth: 1))
        }
    }
}

struct ObservatoryTabFace: View {
    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20)
        shape.fill(LinearGradient(colors: [Color(hex: 0x1A2F66, opacity: 0.98), Color(hex: 0x0C1740, opacity: 0.98)], startPoint: .top, endPoint: .bottom)).overlay(shape.stroke(ObservatoryStyle.brass, lineWidth: 1.5))
    }
}

struct ObservatoryPlate: View {
    var body: some View {
        let shape = Capsule()
        shape.fill(Color(hex: 0x0D1B40, opacity: 0.94)).overlay(shape.strokeBorder(ObservatoryStyle.brass.opacity(0.7), lineWidth: 1))
    }
}

struct ObservatoryChip: View {
    let on: Bool

    var body: some View {
        let shape = Capsule()
        if on { shape.fill(LookSkin.current.goldFill) } else { shape.fill(Color(hex: 0x0D1B40)).overlay(shape.strokeBorder(ObservatoryStyle.brass.opacity(0.7), lineWidth: 1)) }
    }
}

struct ObservatorySpinnerSign: View {
    var body: some View {
        Circle().trim(from: 0, to: 0.6).stroke(ObservatoryStyle.brassBright, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).overlay(alignment: .top) { Circle().fill(.white).frame(width: 7, height: 7).offset(y: -3) }
    }
}
