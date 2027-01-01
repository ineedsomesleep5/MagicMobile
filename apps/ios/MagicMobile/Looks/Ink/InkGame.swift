import SwiftUI

// Ink's pieces inside a game and behind what opens over a page (LookGame.swift).

struct InkSheet: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(shape(kind)) }

    private static func shape(_ kind: LookPanel.Kind) -> InkSlab { InkSlab(cut: kind == .table ? 14 : 9, rise: kind == .table ? 6 : 3) }

    var body: some View {
        let shape = Self.shape(kind)
        shape.fill(Color(hex: InkStyle.ink, opacity: 0.97))
            .overlay(shape.strokeBorder(Color(hex: InkStyle.bone), lineWidth: 2))
            .background(shape.fill(.black.opacity(0.5)).offset(y: 5).blur(radius: 10))
    }

    static let signals = LookSignals(
        playable: Color(hex: 0xF6EEDD), land: Color(hex: 0x6BFF7A), ability: Color(hex: 0xFFE03A), payable: Color(hex: 0xFF9E4D),
        target: Color(hex: 0xFFFFFF), selected: Color(hex: 0xFFE08F), attacking: Color(hex: 0xFF5A2E), blocking: Color(hex: 0xA9B2FF),
        source: Color(hex: 0xFFD680), mine: Color(hex: 0xF6EEDD), theirs: Color(hex: 0xFF614A))
}

struct InkRow: View {
    let state: LookRow.State

    var body: some View {
        let shape = InkSlab(cut: 7, rise: 2)
        switch state {
        case .plain: shape.fill(Color(hex: InkStyle.bone, opacity: 0.08)).overlay(shape.strokeBorder(Color(hex: InkStyle.bone, opacity: 0.35), lineWidth: 1))
        case .chosen: shape.fill(Color(hex: InkStyle.bone, opacity: 0.22)).overlay(shape.strokeBorder(Color(hex: InkStyle.bone), lineWidth: 1.5))
        case .danger: shape.fill(Color(hex: 0x6E1712, opacity: 0.92)).overlay(shape.strokeBorder(Color(hex: 0xFF9A86, opacity: 0.7), lineWidth: 1))
        }
    }
}

struct InkTabFace: View {
    var body: some View {
        let shape = InkSlab(cut: 5, rise: 3)
        shape.fill(Color(hex: InkStyle.ink, opacity: 0.97)).overlay(shape.stroke(Color(hex: InkStyle.bone), lineWidth: 2))
    }
}

struct InkPlate: View {
    var body: some View {
        let shape = InkSlab(cut: 6, rise: 2)
        shape.fill(Color(hex: InkStyle.ink, opacity: 0.94)).overlay(shape.strokeBorder(Color(hex: InkStyle.bone, opacity: 0.6), lineWidth: 1))
    }
}

struct InkChip: View {
    let on: Bool

    var body: some View {
        let shape = InkSlab(cut: 5, rise: 2)
        if on { shape.fill(LookSkin.current.goldFill) } else { shape.fill(Color(hex: InkStyle.ink)).overlay(shape.strokeBorder(Color(hex: InkStyle.bone, opacity: 0.55), lineWidth: 1)) }
    }
}

struct InkSpinnerSign: View {
    var body: some View {
        InkSlab(cut: 6, rise: 3).trim(from: 0, to: 0.72).stroke(Color(hex: InkStyle.bone), style: StrokeStyle(lineWidth: 4, lineCap: .butt))
    }
}
