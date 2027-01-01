import SwiftUI

// The Gate's pieces inside a game and behind what opens over a page (LookGame.swift).

struct GatePanel: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(shape(kind)) }

    private static func shape(_ kind: LookPanel.Kind) -> RoundedRectangle { RoundedRectangle(cornerRadius: kind == .table ? 8 : 6, style: .continuous) }

    var body: some View {
        let shape = Self.shape(kind)
        shape.fill(LookSkin.current.glassBottom)
            .overlay(shape.strokeBorder(LookSkin.current.gold.opacity(0.8), lineWidth: 1.5))
            .background(shape.fill(.black.opacity(0.5)).offset(y: 5).blur(radius: 10))
    }

    static let signals = LookSignals(
        playable: Color(hex: 0xFFF6CF), land: Color(hex: 0x6BFF7A), ability: Color(hex: 0xFFC400), payable: Color(hex: 0xFF9E4D),
        target: Color(hex: 0xFFFFFF), selected: Color(hex: 0xFFE08A), attacking: Color(hex: 0xFF5A2E), blocking: Color(hex: 0x9DB8FF),
        source: Color(hex: 0xFFC14A), mine: Color(hex: 0xFFF6CF), theirs: Color(hex: 0xFF614A))
}

struct GateRow: View {
    let state: LookRow.State

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        switch state {
        case .plain: shape.fill(ArenaMenuStyle.veil(0.08)).overlay(shape.strokeBorder(ArenaMenuStyle.veil(0.25), lineWidth: 1))
        case .chosen: shape.fill(LookSkin.current.gold.opacity(0.25)).overlay(shape.strokeBorder(LookSkin.current.gold, lineWidth: 1.5))
        case .danger: shape.fill(Color(hex: 0x6E1712, opacity: 0.92)).overlay(shape.strokeBorder(Color(hex: 0xFF9A86, opacity: 0.7), lineWidth: 1))
        }
    }
}

struct GateTabFace: View {
    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 4)
        shape.fill(LookSkin.current.glassBottom).overlay(shape.stroke(LookSkin.current.gold.opacity(0.8), lineWidth: 1.5))
    }
}

struct GatePlateFace: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        shape.fill(GateStyle.navy.opacity(0.95)).overlay(shape.strokeBorder(GateStyle.gold.opacity(0.7), lineWidth: 1))
    }
}

struct GateChip: View {
    let on: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        if on { shape.fill(LookSkin.current.goldFill) } else { shape.fill(ArenaMenuStyle.veil(0.07)).overlay(shape.strokeBorder(ArenaMenuStyle.veil(0.35), lineWidth: 1)) }
    }
}

struct GateSpinnerSign: View {
    var body: some View {
        GateArch().trim(from: 0, to: 0.8).stroke(LookSkin.current.gold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }
}
