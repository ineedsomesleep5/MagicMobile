import SwiftUI

// Ink's pieces inside a game and behind what opens over a page (LookGame.swift). Everything is paper: a panel is a sheet torn out of
// the comic, black side up, its white fibre showing along the tear; a tab or a plate is a smaller scrap of the same sheet; what you
// chose is printed once more in the bright colour, a little beside itself.

/// A sheet torn along some of its edges and cut straight along the others. The same numbers always tear the same way.
struct InkRip: Shape {
    /// How deep each edge is torn; 0 is a cut.
    var top: CGFloat = 0
    var foot: CGFloat = 0
    var left: CGFloat = 0
    var right: CGFloat = 0
    /// How much higher the right end of the upper and lower edge stands than the left.
    var rise: CGFloat = 0
    var seed = 1

    func path(in rect: CGRect) -> Path {
        Path { path in
            func run(_ from: CGPoint, _ to: CGPoint, _ depth: CGFloat, _ inward: CGVector, _ edge: Int) {
                let length = hypot(to.x - from.x, to.y - from.y), steps = depth > 0 ? max(2, Int(length / 6.5)) : 1
                for step in 0..<steps {
                    let part = (CGFloat(step) + (step == 0 || depth == 0 ? 0 : Self.noise(step, seed + edge * 31 + 7) * 0.5)) / CGFloat(steps)
                    let bite = depth == 0 ? 0 : depth * Self.tear(step, seed + edge * 31)
                    path.addLine(to: CGPoint(x: from.x + (to.x - from.x) * part + inward.dx * bite, y: from.y + (to.y - from.y) * part + inward.dy * bite))
                }
            }
            let a = CGPoint(x: rect.minX, y: rect.minY + rise), b = CGPoint(x: rect.maxX, y: rect.minY)
            let c = CGPoint(x: rect.maxX, y: rect.maxY - rise), d = CGPoint(x: rect.minX, y: rect.maxY)
            path.move(to: CGPoint(x: a.x + left * 0.4, y: a.y + top * 0.5))
            run(a, b, top, CGVector(dx: 0, dy: 1), 0)
            run(b, c, right, CGVector(dx: -1, dy: 0), 1)
            run(c, d, foot, CGVector(dx: 0, dy: -1), 2)
            run(d, a, left, CGVector(dx: 1, dy: 0), 3)
            path.closeSubpath()
        }
    }

    /// Paper tears in long shallow runs with small sharp steps in them.
    private static func tear(_ step: Int, _ seed: Int) -> CGFloat {
        let at = CGFloat(step) / 5, low = Int(at), part = at - CGFloat(low)
        let run = noise(low, seed + 90) * (1 - part) + noise(low + 1, seed + 90) * part
        return run * 0.62 + noise(step, seed) * 0.38
    }

    private static func noise(_ step: Int, _ seed: Int) -> CGFloat {
        let wave = sin(Double(step) * 12.9898 + Double(seed) * 78.233) * 43758.5453
        return CGFloat(wave - wave.rounded(.down))
    }
}

// MARK: Panels

struct InkSheet: View {
    let kind: LookPanel.Kind
    @Environment(\.inkTint) private var tint

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(sheet(kind)) }

    private static func sheet(_ kind: LookPanel.Kind) -> InkRip {
        switch kind {
        case .table: InkRip(top: 8, foot: 9, rise: 5, seed: 3)
        case .menu: InkRip(top: 5, foot: 6, rise: 3, seed: 5)
        case .slip: InkRip(foot: 5, right: 4, rise: 2, seed: 8)
        }
    }

    var body: some View {
        let sheet = Self.sheet(kind)
        var fibre = sheet
        fibre.seed += 12
        return GeometryReader { proxy in
            let size = proxy.size, large = kind == .table
            ZStack(alignment: .topLeading) {
                if kind != .slip {
                    // The brush that struck the page goes on behind the torn sheet.
                    let wide = min(size.width * 0.5, 190), tall: CGFloat = large ? 54 : 34
                    Image("ink-mark-dab").resizable().foregroundStyle(Color(hex: InkStyle.accent(tint)))
                        .frame(width: wide, height: tall).rotationEffect(.degrees(-5))
                        .position(x: size.width - wide * 0.52, y: large ? 9 : 5)
                }
                sheet.fill(Color(hex: InkStyle.ink)).offset(x: 7, y: 9)
                fibre.fill(Color(hex: InkStyle.bone)).padding(.horizontal, -2).padding(.vertical, large ? -5 : -3.5)
                sheet.fill(Color(hex: 0x131217))
                if large {
                    Image("ink-halftone").resizable().foregroundStyle(Color(hex: 0x24222C))
                        .frame(width: size.width, height: size.width / 3).offset(y: size.height - size.width / 3)
                        .mask(alignment: .topLeading) { sheet.frame(width: size.width, height: size.height) }
                }
            }
        }
    }

    /// Told apart by hue at arm's length: on this table grey and blue are the ground and bone is every card's own writing.
    static let signals = LookSignals(
        playable: Color(hex: 0xF6EEDD), land: Color(hex: 0x2DFF63), ability: Color(hex: 0xFFE03A), payable: Color(hex: 0xFF9E4D),
        target: Color(hex: 0x19D3FF), selected: Color(hex: 0xB9F20D), attacking: Color(hex: 0xFF3B26), blocking: Color(hex: 0xA9B2FF),
        source: Color(hex: 0xF6EEDD), mine: Color(hex: 0xF6EEDD), theirs: Color(hex: 0xFF5A45))
}

/// One answer on a panel: a flat cut of lighter paper. Chosen, the bright print under it shows at two sides.
struct InkRow: View {
    let state: LookRow.State
    @Environment(\.inkTint) private var tint

    var body: some View {
        let shape = InkSlab(cut: 7, rise: 1.5)
        Group {
            switch state {
            case .plain:
                shape.fill(Color(hex: 0x2A2833))
            case .chosen:
                shape.fill(Color(hex: InkStyle.accent(tint))).offset(x: -4, y: 3)
                    .overlay(shape.fill(Color(hex: 0x3A3846)))
            case .danger:
                shape.fill(Color(hex: InkStyle.destroy)).offset(x: -4, y: 3)
                    .overlay(shape.fill(Color(hex: 0x4A1310)))
            }
        }
        // The cut edge lies outside the answer's own frame, so three lines of words still have paper above, below and beside them.
        .padding(.horizontal, -3).padding(.vertical, -1.5)
    }
}

// MARK: Small pieces over the table

/// A scrap torn off on the left, its right side against the card or the table's edge.
struct InkTabFace: View {
    var body: some View {
        InkRip(left: 7, rise: 3, seed: 21).fill(Color(hex: InkStyle.bone)).padding(.leading, -5).padding(.vertical, -2)
            .overlay(InkRip(left: 6, rise: 3, seed: 27).fill(Color(hex: InkStyle.ink)))
    }
}

/// A strip torn off at both ends.
struct InkPlate: View {
    var body: some View {
        InkRip(left: 8, right: 8, rise: 2, seed: 33).fill(Color(hex: InkStyle.bone)).padding(.horizontal, -5).padding(.vertical, -1.5)
            .overlay(InkRip(left: 7, right: 7, rise: 2, seed: 39).fill(Color(hex: InkStyle.ink)))
    }
}

/// A word that narrows a list: a dab of the brush when it does, a plain cut of paper while it doesn't.
struct InkChip: View {
    let on: Bool
    @Environment(\.inkTint) private var tint

    var body: some View {
        if on {
            Image("ink-mark-dab").resizable().foregroundStyle(Color(hex: InkStyle.accent(tint))).padding(.horizontal, -5).padding(.vertical, -3)
        } else {
            InkSlab(cut: 7, rise: 2).fill(Color(hex: 0x2A2833))
        }
    }
}

/// One fast stroke round, open where the brush left the paper.
struct InkSpinnerSign: View {
    @Environment(\.inkTint) private var tint

    var body: some View {
        Image("ink-mark-ring").resizable().foregroundStyle(Color(hex: InkStyle.accent(tint)))
            // The stroke dries out behind the brush, so its turning shows.
            .mask { AngularGradient(stops: [.init(color: .clear, location: 0.04), .init(color: .black, location: 0.3), .init(color: .black, location: 0.94), .init(color: .clear, location: 0.95)], center: .center) }
    }
}

// MARK: Signs

/// The signs on Ink's small buttons: the brush's cross, and arrows cut with a blade. Anything else is the system's sign.
struct InkGlyph: View {
    let symbol: String
    let size: CGFloat

    var body: some View {
        switch symbol {
        case "xmark": Image("ink-mark-cross").resizable().frame(width: size * 1.15, height: size * 1.15)
        case "chevron.left": InkArrow().frame(width: size * 0.72, height: size * 1.1)
        case "chevron.right": InkArrow().frame(width: size * 0.72, height: size * 1.1).rotationEffect(.degrees(180))
        case "chevron.up": InkArrow().frame(width: size * 0.72, height: size * 1.1).rotationEffect(.degrees(90))
        case "chevron.down": InkArrow().frame(width: size * 0.72, height: size * 1.1).rotationEffect(.degrees(-90))
        default: Image(systemName: symbol).font(.system(size: size, weight: .heavy))
        }
    }
}

/// An arrow head to the left in two cuts, the upper one the longer.
private struct InkArrow: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y) }
        return Path { path in
            path.addLines([at(0, 0.52), at(1, -0.02), at(0.9, 0.27), at(0.52, 0.5), at(0.96, 0.76), at(0.84, 1)])
            path.closeSubpath()
        }
    }
}
