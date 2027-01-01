import SwiftUI

/// The small signs a look draws on the table in its own letters' colour: no system symbols.
struct LookSign: Shape {
    enum Kind { case sun, moon, storm, shown, looked }
    let kind: Kind

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height), center = CGPoint(x: rect.midX, y: rect.midY)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + (x - 0.5) * side, y: center.y + (y - 0.5) * side) }
        var path = Path()
        switch kind {
        case .sun:
            path.addEllipse(in: CGRect(x: center.x - side * 0.24, y: center.y - side * 0.24, width: side * 0.48, height: side * 0.48))
            for ray in 0..<8 {
                let angle = CGFloat(ray) * .pi / 4, across = CGFloat.pi / 2
                let root = CGPoint(x: center.x + cos(angle) * side * 0.32, y: center.y + sin(angle) * side * 0.32)
                let half = CGVector(dx: cos(angle + across) * side * 0.065, dy: sin(angle + across) * side * 0.065)
                path.move(to: CGPoint(x: root.x + half.dx, y: root.y + half.dy))
                path.addLine(to: CGPoint(x: center.x + cos(angle) * side * 0.5, y: center.y + sin(angle) * side * 0.5))
                path.addLine(to: CGPoint(x: root.x - half.dx, y: root.y - half.dy))
                path.closeSubpath()
            }
        case .moon:
            path.move(to: at(0.62, 0.06))
            path.addCurve(to: at(0.94, 0.68), control1: at(0.36, 0.42), control2: at(0.58, 0.78))
            path.addCurve(to: at(0.62, 0.06), control1: at(0.56, 1.14), control2: at(-0.32, 0.72))
            path.closeSubpath()
        case .storm:
            for (index, point) in [(0.60, 0.0), (0.20, 0.56), (0.46, 0.56), (0.36, 1.0), (0.82, 0.38), (0.54, 0.38)].enumerated() {
                if index == 0 { path.move(to: at(point.0, point.1)) } else { path.addLine(to: at(point.0, point.1)) }
            }
            path.closeSubpath()
        case .shown, .looked:
            path.move(to: at(0, 0.5))
            path.addQuadCurve(to: at(1, 0.5), control: at(0.5, 0.0))
            path.addQuadCurve(to: at(0, 0.5), control: at(0.5, 1.0))
            path.closeSubpath()
            // An open eye shows everybody the card; a lidded one is yours alone.
            let pupil: CGFloat = kind == .shown ? 0.16 : 0.10
            path.addEllipse(in: CGRect(x: center.x - side * pupil, y: center.y - side * pupil, width: side * pupil * 2, height: side * pupil * 2))
        }
        return path
    }
}

/// A sign and its number on the look's own chip.
struct LookSignChip: View {
    let kind: LookSign.Kind
    var count: Int?

    var body: some View {
        HStack(spacing: 5) {
            LookSign(kind: kind).fill(style: FillStyle(eoFill: kind == .shown || kind == .looked)).frame(width: 15, height: 15)
            if let count { Text("\(count)").font(ArenaMenuStyle.font(14, .bold)).monospacedDigit() }
        }
        .foregroundStyle(LookChip.words(on: false))
        .padding(.horizontal, count == nil ? 6 : 9).frame(minHeight: 27).background { LookChip() }.fixedSize()
    }
}

/// Day or night and the storm count, one over the other between the table's own ornament and your portrait.
struct LookTableSigns: View {
    let dayNight: String?
    let stormCount: Int?

    var body: some View {
        VStack(spacing: 5) {
            if let dayNight {
                LookSignChip(kind: dayNight == "night" ? .moon : .sun)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(dayNight == "night" ? String(localized: "It's night") : String(localized: "It's day"))
            }
            if let stormCount, stormCount > 0 {
                LookSignChip(kind: .storm, count: stormCount)
                    .accessibilityElement(children: .ignore).accessibilityLabel(String(localized: "Storm count \(stormCount)"))
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("board.tableHints")
    }
}
