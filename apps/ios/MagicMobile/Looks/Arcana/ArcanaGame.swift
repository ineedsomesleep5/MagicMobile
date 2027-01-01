import SwiftUI

// Arcana's pieces inside a game and behind what opens over a page (LookGame.swift).

struct ArcanaPanel: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(shape(kind)) }

    private static func shape(_ kind: LookPanel.Kind) -> RoundedRectangle { RoundedRectangle(cornerRadius: kind == .table ? 20 : 14, style: .continuous) }

    var body: some View {
        let shape = Self.shape(kind)
        shape.fill(LookSkin.current.glassBottom)
            .overlay(shape.strokeBorder(LookSkin.current.gold.opacity(0.9), lineWidth: 1.5))
            .background(shape.fill(.black.opacity(0.5)).offset(y: 5).blur(radius: 10))
    }

    static let signals = LookSignals(
        playable: Color(hex: 0xFFE2A0), land: Color(hex: 0x6BFF7A), ability: Color(hex: 0xFFE03A), payable: Color(hex: 0xFF9E4D),
        target: Color(hex: 0xE6EEFF), selected: Color(hex: 0xFFD36E), attacking: Color(hex: 0xFF5A2E), blocking: Color(hex: 0xD5E0FF),
        source: Color(hex: 0xFFD36E), mine: Color(hex: 0xFFE2A0), theirs: Color(hex: 0xFF614A))
}

struct ArcanaRow: View {
    let state: LookRow.State

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        switch state {
        case .plain: shape.fill(ArenaMenuStyle.veil(0.07)).overlay(shape.strokeBorder(LookSkin.current.gold.opacity(0.4), lineWidth: 1))
        case .chosen: shape.fill(LookSkin.current.gold.opacity(0.22)).overlay(shape.strokeBorder(LookSkin.current.gold, lineWidth: 1.5))
        case .danger: shape.fill(Color(hex: 0x6E1712, opacity: 0.92)).overlay(shape.strokeBorder(Color(hex: 0xFF9A86, opacity: 0.7), lineWidth: 1))
        }
    }
}

struct ArcanaTabFace: View {
    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14)
        shape.fill(LookSkin.current.glassBottom).overlay(shape.stroke(LookSkin.current.gold.opacity(0.9), lineWidth: 1.5))
    }
}

struct ArcanaPlate: View {
    var body: some View {
        let shape = Capsule()
        shape.fill(LookSkin.current.glassBottom.opacity(0.95)).overlay(shape.strokeBorder(LookSkin.current.gold.opacity(0.7), lineWidth: 1))
    }
}

struct ArcanaChip: View {
    let on: Bool

    var body: some View {
        let shape = Capsule()
        if on { shape.fill(LookSkin.current.goldFill) } else { shape.fill(ArenaMenuStyle.veil(0.06)).overlay(shape.strokeBorder(LookSkin.current.gold.opacity(0.7), lineWidth: 1)) }
    }
}

struct ArcanaSpinnerSign: View {
    var body: some View {
        ArcanaStar().fill(LookSkin.current.gold)
    }
}
