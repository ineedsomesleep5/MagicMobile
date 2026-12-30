import SwiftUI

/// Bars that swell where you are (Caleb, 2026-12-30: "I like seeing where it's at"): the app's one gauge, straight for a
/// setting or a season, bent into a dial for the bracket.
enum SwellStyle {
    static let brackets: [Color] = [Color(red: 0.56, green: 0.84, blue: 0.76), Color(red: 0.56, green: 0.78, blue: 0.91), Color(red: 0.98, green: 0.84, blue: 0.52),
                                    Color(red: 1, green: 0.62, blue: 0.32), Color(red: 1, green: 0.48, blue: 0.40)]
    /// Between two brackets, a mix of both: 2.5 is half blue, half gold.
    static func bracket(_ level: Double) -> Color {
        let at = min(4, max(0, level - 1)), low = min(3, Int(at))
        return brackets[low].mixed(with: brackets[low + 1], by: at - Double(low))
    }
    static func swell(_ distance: Double, _ spread: Double) -> Double { exp(-pow(distance / spread, 2)) }
}

private extension Color {
    func mixed(with other: Color, by amount: Double) -> Color {
        let (a, b) = (UIColor(self).components, UIColor(other).components)
        return Color(red: a.0 + (b.0 - a.0) * amount, green: a.1 + (b.1 - a.1) * amount, blue: a.2 + (b.2 - a.2) * amount)
    }
}
private extension UIColor {
    var components: (Double, Double, Double) {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b))
    }
}

/// The small gauge beside a bracket's name.
struct BracketSwell: View {
    let bracket: CommanderBracket
    var width: CGFloat = 84
    var body: some View {
        Canvas { context, size in
            let count = 21
            for index in 0..<count {
                let level = 1 + Double(index) / Double(count - 1) * 4, swell = SwellStyle.swell(level - Double(bracket.rawValue), 0.62)
                let height = 4 + 11 * swell, x = CGFloat(index) / CGFloat(count - 1) * (size.width - 2.5)
                context.opacity = 0.24 + 0.76 * swell
                context.fill(Path(roundedRect: CGRect(x: x, y: (size.height - height) / 2, width: 2.5, height: height), cornerRadius: 1.25),
                             with: .color(SwellStyle.bracket(level)))
            }
        }
        .frame(width: width, height: 15)
        .accessibilityHidden(true)
    }
}

/// The bracket dial: 1 to 5 round an arc, the bars tallest where the deck sits. Drag along it, or tap a number.
struct BracketDial: View {
    @Binding var bracket: CommanderBracket
    /// The lowest bracket the deck's list allows; lower ones can still be looked at.
    var editable = true
    @State private var level = 3.0
    @State private var dragging = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    private static let size = CGSize(width: 340, height: 226), centre = CGPoint(x: 170, y: 186), radius: CGFloat = 112
    private static func angle(_ level: Double) -> Double { (-92 + 46 * (level - 1)) * .pi / 180 }
    private static func point(_ level: Double, _ radius: CGFloat) -> CGPoint {
        CGPoint(x: centre.x + sin(angle(level)) * radius, y: centre.y - cos(angle(level)) * radius)
    }

    var body: some View {
        ZStack {
            DialBars(level: level).animation(dragging || reduceMotion ? nil : .spring(duration: 0.35), value: level)
            ForEach(CommanderBracket.allCases) { item in
                Button { choose(item) } label: {
                    Text("\(item.rawValue)").font(ArenaMenuStyle.title(item == bracket ? 24 : 17))
                        .foregroundStyle(item == bracket ? SwellStyle.bracket(Double(item.rawValue)) : ArenaMenuStyle.dim)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(!editable)
                .accessibilityLabel(item.title).accessibilityAddTraits(item == bracket ? .isSelected : [])
                .accessibilityIdentifier("bracket.dial.\(item.rawValue)")
                .position(Self.point(Double(item.rawValue), Self.radius + 54))
            }
            VStack(spacing: 4) {
                Text("\(bracket.rawValue)").font(ArenaMenuStyle.title(78)).foregroundStyle(SwellStyle.bracket(Double(bracket.rawValue)))
                    .contentTransition(.numericText()).frame(height: 66)
                Text(bracket.name).font(ArenaMenuStyle.title(28)).foregroundStyle(ArenaMenuStyle.text)
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(bracket.title)
            .position(x: Self.centre.x, y: Self.centre.y - 26)
            .allowsHitTesting(false)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 6).onChanged { value in
            guard editable else { return }
            dragging = true
            let degrees = atan2(value.location.x - Self.centre.x, Self.centre.y - value.location.y) * 180 / .pi
            level = min(5, max(1, 1 + (degrees + 92) / 46))
            if let next = CommanderBracket(rawValue: Int(level.rounded())), next != bracket { bracket = next; GameAudio.shared.play(.uiTap) }
        }.onEnded { _ in dragging = false; level = Double(bracket.rawValue) })
        .onAppear { level = Double(bracket.rawValue) }
        .onChange(of: bracket) { _, next in if !dragging { level = Double(next.rawValue) } }
    }

    private func choose(_ item: CommanderBracket) { GameAudio.shared.play(.uiTap); bracket = item }

    private struct DialBars: View, Animatable {
        var level: Double
        var animatableData: Double { get { level } set { level = newValue } }
        var body: some View {
            Canvas { context, _ in
                let count = 69
                for index in 0..<count {
                    let at = 0.82 + Double(index) / Double(count - 1) * 4.36, swell = SwellStyle.swell(at - level, 0.42)
                    let whole = abs(at - at.rounded()) < 0.033, color = SwellStyle.bracket(at)
                    var bar = Path()
                    bar.move(to: BracketDial.point(at, BracketDial.radius))
                    bar.addLine(to: BracketDial.point(at, BracketDial.radius + (whole ? 13 : 8) + 26 * swell))
                    var layer = context
                    layer.opacity = 0.26 + 0.74 * swell
                    if swell > 0.5 { layer.addFilter(.shadow(color: color.opacity(0.55), radius: 5)) }
                    layer.stroke(bar, with: .color(color), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                }
                let needle = BracketDial.point(level, BracketDial.radius - 13)
                let gem = Path(roundedRect: CGRect(x: -5, y: -5, width: 10, height: 10), cornerRadius: 2)
                    .applying(CGAffineTransform(rotationAngle: .pi / 4).concatenating(CGAffineTransform(translationX: needle.x, y: needle.y)))
                context.addFilter(.shadow(color: SwellStyle.bracket(level), radius: 6))
                context.fill(gem, with: .color(Color(red: 1, green: 0.96, blue: 0.89)))
            }
            .accessibilityHidden(true)
        }
    }
}
