import SwiftUI

// Modern's pieces inside a game and behind what opens over a page (LookGame.swift).

struct ModernPanel: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(shape(kind)) }

    private static func shape(_ kind: LookPanel.Kind) -> RoundedRectangle { RoundedRectangle(cornerRadius: kind == .table ? 4 : 3, style: .continuous) }

    var body: some View {
        let shape = Self.shape(kind)
        shape.fill(Color(hex: 0x0C0F15, opacity: 0.98))
            .overlay(shape.strokeBorder(ModernStyle.ink.opacity(0.16), lineWidth: 1))
            .background(shape.fill(.black.opacity(0.5)).offset(y: 5).blur(radius: 10))
    }

    static let signals = LookSignals(
        playable: Color(hex: 0xFFF6E8), land: Color(hex: 0x6BFF7A), ability: Color(hex: 0xFFE03A), payable: Color(hex: 0xFF9E4D),
        target: Color(hex: 0xFFFFFF), selected: Color(hex: 0xF4C968), attacking: Color(hex: 0xFF5A2E), blocking: Color(hex: 0xB9C8F4),
        source: Color(hex: 0xF4C968), mine: Color(hex: 0xFFF6E8), theirs: Color(hex: 0xFF614A))
}

struct ModernRow: View {
    let state: LookRow.State

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        switch state {
        case .plain: shape.fill(ModernStyle.ink.opacity(0.055)).overlay(shape.strokeBorder(Color.clear, lineWidth: 1))
        case .chosen: shape.fill(ModernStyle.ink.opacity(0.13)).overlay(shape.strokeBorder(ModernStyle.gold.opacity(0.8), lineWidth: 1.5))
        case .danger: shape.fill(Color(hex: 0x6E1712, opacity: 0.92)).overlay(shape.strokeBorder(Color(hex: 0xFF9A86, opacity: 0.7), lineWidth: 1))
        }
    }
}

struct ModernTabFace: View {
    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3)
        shape.fill(Color(hex: 0x0C0F15, opacity: 0.98)).overlay(shape.stroke(ModernStyle.ink.opacity(0.16), lineWidth: 1))
    }
}

struct ModernPlate: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        shape.fill(ModernStyle.ground.opacity(0.94)).overlay(shape.strokeBorder(ModernStyle.ink.opacity(0.16), lineWidth: 1))
    }
}

struct ModernChip: View {
    let on: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        if on { shape.fill(LookSkin.current.goldFill) } else { shape.fill(ModernStyle.ink.opacity(0.07)).overlay(shape.strokeBorder(ModernStyle.ink.opacity(0.2), lineWidth: 1)) }
    }
}

struct ModernSpinnerSign: View {
    var body: some View {
        Circle().trim(from: 0, to: 0.3).stroke(ModernStyle.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }
}
