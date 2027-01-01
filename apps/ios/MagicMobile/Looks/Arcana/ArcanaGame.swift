import SwiftUI
import UIKit

// Arcana's pieces inside a game and behind what opens over a page (LookGame.swift). All are cut from one sheet: a card with its corners
// bitten out, as the tarot's own border has them, edged in foil with a fine thread inside and a star in every bite. In a game it is the
// midnight card of the pack, by day the ivory one. Nothing here is a picture of one size, so a panel may grow and shrink.

/// A card whose corners are bitten out in quarter circles.
struct ArcanaCut: InsettableShape {
    var bite: CGFloat
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        // The bites keep their middle in the sheet's own corner, so an inner line runs beside the outer one all the way.
        let turn = min(bite, rect.width / 3, rect.height / 3) + inset, short = Angle.radians(asin(min(1, inset / turn)))
        func bitten(_ x: CGFloat, _ y: CGFloat, _ from: Double, _ path: inout Path) {
            path.addArc(center: CGPoint(x: x, y: y), radius: turn, startAngle: .degrees(from) - short, endAngle: .degrees(from - 90) + short, clockwise: true)
        }
        return Path { path in
            bitten(rect.minX, rect.minY, 90, &path)
            bitten(rect.maxX, rect.minY, 180, &path)
            bitten(rect.maxX, rect.maxY, 270, &path)
            bitten(rect.minX, rect.maxY, 360, &path)
            path.closeSubpath()
        }
    }

    func inset(by amount: CGFloat) -> ArcanaCut { ArcanaCut(bite: bite, inset: inset + amount) }
}

extension ArcanaStyle {
    /// Foil as a line: light and dark along it, as the edge of a card catches a lamp.
    static let foilEdge = LinearGradient(stops: [.init(color: Color(hex: 0xF9E2A2), location: 0), .init(color: Color(hex: 0xC9973A), location: 0.22), .init(color: Color(hex: 0xFFE9B0), location: 0.45),
                                                 .init(color: Color(hex: 0xB9852C), location: 0.7), .init(color: Color(hex: 0xF0CE7C), location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let velvet = LinearGradient(colors: [Color(hex: 0x1E2D6E), Color(hex: 0x121D52), Color(hex: 0x0D1644)], startPoint: .top, endPoint: .bottom)
    static let ivoryPage = LinearGradient(colors: [Color(hex: 0xFFFEF9), Color(hex: 0xFBF3E3)], startPoint: .top, endPoint: .bottom)
}

// MARK: Panels

struct ArcanaPanel: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(ArcanaCut(bite: bite(kind))) }

    private static func bite(_ kind: LookPanel.Kind) -> CGFloat { kind == .table ? 18 : kind == .menu ? 13 : 9 }

    var body: some View {
        let bite = Self.bite(kind), shape = ArcanaCut(bite: bite), night = LookSkin.night
        shape.fill(night ? ArcanaStyle.velvet : ArcanaStyle.ivoryPage)
            .overlay { if kind == .table { corners(night) } }
            .overlay { shape.inset(by: 5).stroke(night ? Color(hex: ArcanaStyle.foilLine, opacity: 0.55) : Color(hex: 0xC79A3A, opacity: 0.9), lineWidth: 0.75) }
            .overlay {
                if night { shape.inset(by: 1).stroke(ArcanaStyle.foilEdge, lineWidth: 2) } else { shape.inset(by: 0.75).stroke(ArcanaStyle.inkColor, lineWidth: 1.5) }
            }
            .overlay { if kind != .slip { stars(bite, night) } }
            .overlay(alignment: .top) { if kind == .table { ArcanaCrown(night: night).offset(y: -ArcanaCrown.rise + 1) } }
            .background { shape.fill(night ? Color(hex: 0x02040F, opacity: 0.75) : ArcanaStyle.inkColor.opacity(0.32)).offset(y: 7).blur(radius: 12) }
    }

    /// A star in every bitten corner.
    private func stars(_ bite: CGFloat, _ night: Bool) -> some View {
        let star = ArcanaStar().fill(night ? Color(hex: ArcanaStyle.foilLight) : Color(hex: 0xB98525)).frame(width: bite * 0.86, height: bite * 0.86).padding(bite * 0.02)
        return VStack { HStack { star; Spacer(minLength: 0); star }; Spacer(minLength: 0); HStack { star; Spacer(minLength: 0); star } }
    }

    /// The moon's halo in two corners of a large panel, woven into the velvet: seen, never read.
    private func corners(_ night: Bool) -> some View {
        GeometryReader { proxy in
            let size = min(190, proxy.size.width * 0.5), color = night ? Color(hex: 0x8FA6FF, opacity: 0.11) : Color(hex: 0xC79A3A, opacity: 0.16)
            ArcanaHalo().stroke(color, lineWidth: 1).frame(width: size, height: size).position(x: proxy.size.width, y: proxy.size.height)
            ArcanaHalo().stroke(color, lineWidth: 1).frame(width: size, height: size).position(x: 0, y: proxy.size.height)
        }
        .clipShape(ArcanaCut(bite: Self.bite(kind)))
    }

    /// What you can do is the sun's (gold, and green for a land); what pays is copper; what you picked and what fights is coral and red; what
    /// is aimed at or stands in the way is the moon's.
    static let signals = LookSignals(
        playable: Color(hex: 0xFFDF92), land: Color(hex: 0x63FF7C), ability: Color(hex: 0xCBA8FF), payable: Color(hex: 0xFF9440),
        target: Color(hex: 0xF2F6FF), selected: Color(hex: 0xFF6A48), attacking: Color(hex: 0xFF4630), blocking: Color(hex: 0x74B9FF),
        source: Color(hex: 0xFFD36E), mine: Color(hex: 0xFFE2A0), theirs: Color(hex: 0xFF614A))
}

/// Rings and rays, as an old chart draws a light in the sky.
struct ArcanaHalo: Shape {
    func path(in rect: CGRect) -> Path {
        let middle = CGPoint(x: rect.midX, y: rect.midY), far = min(rect.width, rect.height) / 2
        return Path { path in
            for ring in [0.42, 0.47, 0.98] { path.addEllipse(in: CGRect(x: middle.x - far * ring, y: middle.y - far * ring, width: far * ring * 2, height: far * ring * 2)) }
            for ray in 0..<48 {
                let angle = CGFloat(ray) / 48 * 2 * .pi, end: CGFloat = ray % 4 == 0 ? 0.92 : ray % 2 == 0 ? 0.78 : 0.64
                path.move(to: CGPoint(x: middle.x + cos(angle) * far * 0.53, y: middle.y + sin(angle) * far * 0.53))
                path.addLine(to: CGPoint(x: middle.x + cos(angle) * far * end, y: middle.y + sin(angle) * far * end))
            }
        }
    }
}

/// The sun that rises over the edge of a large panel.
private struct ArcanaCrown: View {
    static let rise: CGFloat = 17
    let night: Bool

    var body: some View {
        let gold = night ? AnyShapeStyle(ArcanaStyle.foilEdge) : AnyShapeStyle(Color(hex: 0xC08B28))
        ZStack(alignment: .bottom) {
            ArcanaRays().fill(gold)
            Circle().fill(night ? Color(hex: 0x1E2D6E) : Color(hex: 0xFFFEF9)).frame(width: 21, height: 21).overlay { Circle().strokeBorder(gold, lineWidth: 1.75) }.offset(y: 10.5)
        }
        .frame(width: 54, height: Self.rise).clipped()
    }

    private struct ArcanaRays: Shape {
        func path(in rect: CGRect) -> Path {
            let foot = CGPoint(x: rect.midX, y: rect.maxY)
            return Path { path in
                for ray in 0...10 {
                    let angle = CGFloat.pi * (1 + CGFloat(ray) / 10), end: CGFloat = ray % 2 == 0 ? 26 : 19, side: CGFloat = 0.11
                    path.move(to: CGPoint(x: foot.x + cos(angle - side) * 12, y: foot.y + sin(angle - side) * 12))
                    path.addLine(to: CGPoint(x: foot.x + cos(angle) * min(end, rect.height / max(0.64, -sin(angle))), y: foot.y + sin(angle) * min(end, rect.height / max(0.64, -sin(angle)))))
                    path.addLine(to: CGPoint(x: foot.x + cos(angle + side) * 12, y: foot.y + sin(angle + side) * 12))
                    path.closeSubpath()
                }
            }
        }
    }
}

// MARK: On a panel

/// An answer, a line of a list: a small card of its own. What is chosen is lit silk with a star at either end.
struct ArcanaRow: View {
    let state: LookRow.State

    var body: some View {
        let shape = ArcanaCut(bite: 7), night = LookSkin.night
        shape.fill(fill(night))
            .overlay { shape.inset(by: state == .chosen ? 1 : 0.5).stroke(line(night), lineWidth: state == .chosen ? 2 : 1) }
            .overlay { if state == .chosen { HStack { star(night); Spacer(minLength: 0); star(night) }.padding(.horizontal, -8.5) } }
            // A long answer reaches from edge to edge: the card gives its words a little air of its own.
            .padding(.vertical, -2)
    }

    private func star(_ night: Bool) -> some View {
        ArcanaStar().fill(Color(hex: night ? ArcanaStyle.foilLight : 0xB98525)).frame(width: 15, height: 15)
            .background { ArcanaStar().stroke(night ? Color(hex: ArcanaStyle.tab) : Color(hex: ArcanaStyle.paper), style: StrokeStyle(lineWidth: 3, lineJoin: .round)) }
    }

    private func fill(_ night: Bool) -> LinearGradient {
        let colors: [UInt32] = switch state {
        case .plain: night ? [0x17235C, 0x0F194A] : [0xFFFEFA, 0xFAF1E0]
        case .chosen: night ? [0x3A4FA6, 0x24357F] : [0xFFF4D5, 0xFBE3AC]
        case .danger: night ? [0x8E2A1C, 0x641509] : [0xFFEDE4, 0xF9D9CB]
        }
        return LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom)
    }

    private func line(_ night: Bool) -> AnyShapeStyle {
        switch state {
        case .plain: night ? AnyShapeStyle(Color(hex: ArcanaStyle.foilLine, opacity: 0.5)) : AnyShapeStyle(ArcanaStyle.inkColor.opacity(0.45))
        case .chosen: night ? AnyShapeStyle(ArcanaStyle.foilEdge) : AnyShapeStyle(Color(hex: 0xB07C1E))
        case .danger: AnyShapeStyle(Color(hex: night ? 0xFF9A82 : ArcanaStyle.deepCoral, opacity: 0.85))
        }
    }
}

// MARK: Over the table

/// A half moon at the table's edge.
struct ArcanaTabFace: View {
    var body: some View {
        let shape = ArcanaHalfMoon(closed: true), line = ArcanaHalfMoon(closed: false)
        shape.fill(ArcanaStyle.velvet)
            .overlay { line.stroke(ArcanaStyle.foilEdge, lineWidth: 2) }
            .overlay { line.stroke(Color(hex: ArcanaStyle.foilLine, opacity: 0.55), lineWidth: 0.75).padding(.leading, 4).padding(.vertical, 4) }
            .background { shape.fill(Color(hex: ArcanaStyle.shade, opacity: 0.6)).offset(x: -1, y: 3).blur(radius: 4) }
    }

    private struct ArcanaHalfMoon: Shape {
        let closed: Bool

        func path(in rect: CGRect) -> Path {
            let turn = min(rect.width * 0.72, rect.height / 2), box = rect.insetBy(dx: 1, dy: 1)
            return Path { path in
                path.move(to: CGPoint(x: rect.maxX, y: box.minY))
                path.addLine(to: CGPoint(x: box.minX + turn, y: box.minY))
                path.addCurve(to: CGPoint(x: box.minX, y: box.minY + turn), control1: CGPoint(x: box.minX + turn * 0.42, y: box.minY), control2: CGPoint(x: box.minX, y: box.minY + turn * 0.42))
                path.addLine(to: CGPoint(x: box.minX, y: box.maxY - turn))
                path.addCurve(to: CGPoint(x: box.minX + turn, y: box.maxY), control1: CGPoint(x: box.minX, y: box.maxY - turn * 0.42), control2: CGPoint(x: box.minX + turn * 0.42, y: box.maxY))
                path.addLine(to: CGPoint(x: rect.maxX, y: box.maxY))
                if closed { path.closeSubpath() }
            }
        }
    }
}

/// A slip of the night sky with a star at either end.
struct ArcanaPlate: View {
    var body: some View {
        let shape = ArcanaCut(bite: 8), night = LookSkin.night
        shape.fill(night ? ArcanaStyle.velvet : ArcanaStyle.ivoryPage)
            .overlay { shape.inset(by: 0.75).stroke(night ? AnyShapeStyle(ArcanaStyle.foilEdge) : AnyShapeStyle(ArcanaStyle.inkColor), lineWidth: 1.5) }
            .overlay { HStack { star(night); Spacer(minLength: 0); star(night) }.padding(.horizontal, -6) }
            .background { shape.fill(Color(hex: ArcanaStyle.shade, opacity: night ? 0.6 : 0.25)).offset(y: 3).blur(radius: 5) }
    }

    private func star(_ night: Bool) -> some View {
        ArcanaStar().fill(Color(hex: night ? ArcanaStyle.foilLight : 0xB98525)).frame(width: 14, height: 14)
            .background { ArcanaStar().stroke(night ? Color(hex: ArcanaStyle.tab) : Color(hex: ArcanaStyle.paper), style: StrokeStyle(lineWidth: 3, lineJoin: .round)) }
    }
}

/// A word that narrows a list: on, a piece of foil; off, a thread of it.
struct ArcanaChip: View {
    let on: Bool
    @Environment(\.displayScale) private var scale

    var body: some View {
        let shape = Capsule(style: .circular), night = LookSkin.night
        if on {
            GeometryReader { proxy in
                let size = CGSize(width: proxy.size.width.rounded(), height: proxy.size.height.rounded())
                if size.width > 4, size.height > 4 {
                    Image(uiImage: ArcanaArt.foilChip(size, scale: scale)).padding(-ArcanaArt.edge).frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
        } else {
            shape.fill(night ? ArcanaStyle.velvet : ArcanaStyle.ivoryPage)
                .overlay { shape.strokeBorder(night ? Color(hex: 0xDEB660, opacity: 0.75) : ArcanaStyle.inkColor.opacity(0.75), lineWidth: 1.25) }
        }
    }
}

/// The moon goes round: new, half, full and back.
struct ArcanaSpinnerSign: View {
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { proxy in Image(uiImage: ArcanaArt.moons(min(proxy.size.width, proxy.size.height).rounded(), night: LookSkin.night, scale: scale)).resizable() }
    }
}

extension ArcanaArt {
    /// A capsule of real foil with a dark and a light edge.
    static func foilChip(_ size: CGSize, scale: CGFloat) -> UIImage {
        made("foilChip", size, edge: edge, scale: scale) { cg in
            let box = CGRect(origin: .zero, size: size), shape = rounded(box, size.height / 2)
            cg.saveGState()
            shadow(cg, y: 1, blur: 2, .arcana(ArcanaStyle.ink, 0.5), scale: scale)
            UIColor.arcana(ArcanaStyle.foil).setFill()
            shape.fill()
            cg.restoreGState()
            foil(shape, in: cg)
            fill(shape, [.arcana(0xFFF3C8, 0.62), .arcana(0xF3CE78, 0.3)], [0, 1], from: .zero, to: CGPoint(x: 0, y: size.height), in: cg)
            for (inset, color) in [(0.6, UIColor.arcana(0x8A6420)), (1.9, .arcana(0xFFF6D8, 0.7))] as [(CGFloat, UIColor)] {
                let line = rounded(box.insetBy(dx: inset, dy: inset), size.height / 2 - inset)
                line.lineWidth = 1.1
                color.setStroke()
                line.stroke()
            }
        }
    }

    /// Eight moons in a ring, from full to new and back: turned, they wax and wane.
    static func moons(_ side: CGFloat, night: Bool, scale: CGFloat) -> UIImage {
        made("moons|\(night)", CGSize(width: side, height: side), scale: scale) { cg in
            let gold = UIColor.arcana(night ? ArcanaStyle.foilLight : 0xA8741A), ring = side * 0.38
            for step in 0..<8 {
                let angle = CGFloat(step) / 8 * 2 * .pi - .pi / 2, radius = side * (0.125 - 0.009 * CGFloat(step))
                let middle = CGPoint(x: side / 2 + cos(angle) * ring, y: side / 2 + sin(angle) * ring), share = 1 - CGFloat(step) / 7
                gold.withAlphaComponent(0.28).setFill()
                cg.fillEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2))
                let path = UIBezierPath()
                path.addArc(withCenter: middle, radius: radius, startAngle: angle - .pi / 2, endAngle: angle + .pi / 2, clockwise: true)
                for point in 1...16 {
                    let turn = CGFloat.pi / 2 - CGFloat(point) / 16 * .pi, x = radius * (1 - 2 * share) * cos(turn), y = radius * sin(turn)
                    path.addLine(to: CGPoint(x: middle.x + x * cos(angle) - y * sin(angle), y: middle.y + x * sin(angle) + y * cos(angle)))
                }
                path.close()
                gold.setFill()
                path.fill()
            }
        }
    }
}
