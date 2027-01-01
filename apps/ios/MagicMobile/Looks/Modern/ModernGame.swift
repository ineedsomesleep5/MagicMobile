import SwiftUI
import UIKit

// Modern's pieces inside a game and behind what opens over a page (LookGame.swift), in a magazine's own signs: a page begins under a
// heavy rule, a list is lines with a fine line between, an aside hangs on a bar at its left, a chosen word is marked as with a pen.

/// The rule a page begins under: a heavy line and a hair line.
struct ModernRuleHead: View {
    var heavy: CGFloat = 3

    var body: some View {
        VStack(spacing: 2) {
            Rectangle().fill(ModernStyle.ink).frame(height: heavy)
            Rectangle().fill(ModernStyle.ink.opacity(0.5)).frame(height: 0.5)
        }
        .accessibilityHidden(true)
    }
}

/// A page laid on the table.
struct ModernPanel: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(Rectangle()) }

    var body: some View {
        ZStack {
            ModernHalo(corner: 2, blur: kind == .slip ? 10 : 22, spread: kind == .slip ? 0 : 3, color: .black.opacity(0.8)).offset(y: kind == .slip ? 3 : 8)
            LinearGradient(stops: [.init(color: Color(hex: 0x1B2029), location: 0), .init(color: Color(hex: 0x10131A), location: 0.35), .init(color: Color(hex: 0x0B0D12), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .top) { if kind != .slip { ModernRuleHead(heavy: kind == .table ? 4 : 3) } }
        .overlay(alignment: .leading) { if kind == .slip { Rectangle().fill(ArenaMenuStyle.gold).frame(width: 3) } }
        .overlay(alignment: .bottom) { Rectangle().fill(ModernStyle.ink.opacity(0.3)).frame(height: 0.5) }
    }

    /// Yours is warm white, theirs is red. Green plays a land, blue blocks, orange pays, and a target is the one cold ring.
    static let signals = LookSignals(
        playable: Color(hex: 0xFFF6E8), land: Color(hex: 0x66F08A), ability: Color(hex: 0xD3B4FF), payable: Color(hex: 0xFF9E4D),
        target: Color(hex: 0x86E6FF), selected: Color(hex: 0xFFD060), attacking: Color(hex: 0xFF5A2E), blocking: Color(hex: 0x8FAEFF),
        source: Color(hex: 0xFFD060), mine: Color(hex: 0xFFF6E8), theirs: Color(hex: 0xFF614A))
}

/// A line of a list. What is chosen hangs on a bar and is lit from it.
struct ModernRow: View {
    let state: LookRow.State

    var body: some View {
        ZStack(alignment: .leading) {
            switch state {
            case .plain: ModernStyle.ink.opacity(0.035)
            case .chosen: lit(ArenaMenuStyle.gold, 0.26)
            case .danger: lit(Color(hex: 0xFF4A38), 0.4)
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(ModernStyle.ink.opacity(state == .plain ? 0.24 : 0)).frame(height: 0.5) }
    }

    private func lit(_ color: Color, _ strength: Double) -> some View {
        LinearGradient(colors: [color.opacity(strength), color.opacity(strength * 0.2)], startPoint: .leading, endPoint: .trailing)
            .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 3) }
    }
}

/// A page's mark, looking out at the edge.
struct ModernTabFace: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: 0x1B2029), Color(hex: 0x0B0D12)], startPoint: .top, endPoint: .bottom)
            .overlay(alignment: .leading) { Rectangle().fill(ArenaMenuStyle.gold).frame(width: 2.5) }
            .background { ModernHalo(corner: 1, blur: 7, color: .black.opacity(0.7)).offset(y: 2) }
    }
}

/// An aside: a few words on a bar.
struct ModernPlate: View {
    var body: some View {
        ModernStyle.ground.opacity(0.95)
            .overlay(alignment: .leading) { Rectangle().fill(ArenaMenuStyle.gold).frame(width: 3) }
            .background { ModernHalo(corner: 1, blur: 9, color: .black.opacity(0.7)).offset(y: 3) }
    }
}

/// A word that narrows a list: a fine line under it, or marked as with a pen.
struct ModernChip: View {
    let on: Bool

    var body: some View {
        if on { LookSkin.current.goldFill } else {
            Color.clear.overlay(alignment: .bottom) { Rectangle().fill(ModernStyle.ink.opacity(0.42)).frame(height: 1) }
        }
    }
}

/// The wait: a printer's star, its points fading one after another.
struct ModernSpinnerSign: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                ForEach(0..<6, id: \.self) { index in
                    Point().fill(ModernStyle.ink.opacity(1 - Double(index) * 0.145)).frame(width: side * 0.25, height: side * 0.44)
                        .offset(y: -side * 0.27).rotationEffect(.degrees(Double(index) * -60))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    /// A drop, its thin end at the star's middle.
    private struct Point: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            let round = rect.width / 2
            path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + round), control: CGPoint(x: rect.midX - round * 0.35, y: rect.midY))
            path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + round), radius: round, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.midX + round * 0.35, y: rect.midY))
            return path
        }
    }
}
