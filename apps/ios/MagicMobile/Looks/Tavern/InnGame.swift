import SwiftUI

// Tavern's pieces inside a game and behind what opens over a page (LookGame.swift).

struct InnPanel: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(shape(kind)) }

    private static func shape(_ kind: LookPanel.Kind) -> RoundedRectangle { RoundedRectangle(cornerRadius: kind == .table ? 18 : 12, style: .continuous) }

    var body: some View {
        let shape = Self.shape(kind)
        shape.fill(InnStyle.leather)
            .overlay(shape.strokeBorder(InnStyle.brass, lineWidth: 2))
            .background(shape.fill(.black.opacity(0.5)).offset(y: 5).blur(radius: 10))
    }

    static let signals = LookSignals(
        playable: Color(hex: 0xFFD98A), land: Color(hex: 0x6BFF7A), ability: Color(hex: 0xFFF04A), payable: Color(hex: 0xFF9E4D),
        target: Color(hex: 0xFFF0B8), selected: Color(hex: 0xFFE08F), attacking: Color(hex: 0xFF5A2E), blocking: Color(hex: 0xBFE6E2),
        source: Color(hex: 0xFFD680), mine: Color(hex: 0xFFE7B4), theirs: Color(hex: 0xFF614A))
}

struct InnRow: View {
    let state: LookRow.State

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        switch state {
        case .plain: shape.fill(Color.black.opacity(0.28)).overlay(shape.strokeBorder(InnStyle.track.opacity(0.45), lineWidth: 1))
        case .chosen: shape.fill(Color(hex: 0x8A5A30, opacity: 0.75)).overlay(shape.strokeBorder(InnStyle.brass, lineWidth: 1.5))
        case .danger: shape.fill(Color(hex: 0x6E1712, opacity: 0.92)).overlay(shape.strokeBorder(Color(hex: 0xFF9A86, opacity: 0.7), lineWidth: 1))
        }
    }
}

struct InnTabFace: View {
    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8)
        shape.fill(InnStyle.leather).overlay(shape.stroke(InnStyle.brass, lineWidth: 2))
    }
}

struct InnPlate: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        shape.fill(InnStyle.leatherOff).overlay(shape.strokeBorder(InnStyle.brass, lineWidth: 1))
    }
}

struct InnChip: View {
    let on: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        if on { shape.fill(LookSkin.current.goldFill) } else { shape.fill(InnStyle.leatherOff).overlay(shape.strokeBorder(InnStyle.track.opacity(0.7), lineWidth: 1)) }
    }
}

struct InnSpinnerSign: View {
    var body: some View {
        Circle().trim(from: 0, to: 0.75).stroke(InnStyle.brass, style: StrokeStyle(lineWidth: 4, lineCap: .round))
    }
}
