import SwiftUI
import UIKit

/// A player in The Gate: their commander steps out of a small stone gate, and the life stands on its sill.
struct GatePortrait: View {
    let model: LookPortraitModel
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var art: UIImage?
    @State private var cutout: FigureCutout?

    private var commander: String? { model.player.commanders?.compactMap(\.name).first { !$0.isEmpty } }

    // The gate is painted 396 by 340, its opening round (198, 211) with a radius of 127. With the sill it is 74 to 76 high.
    private var width: CGFloat { model.diameter * (model.viewer ? 1.27 : 1.4) }
    private var height: CGFloat { width * 74 / 76 }
    private var unit: CGFloat { width / 396 }
    private var radius: CGFloat { 128 * unit }
    private var middle: CGPoint { CGPoint(x: 198 * unit, y: 211 * unit) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            light
            opening
            Image(model.viewer ? "gate-ring-yours" : "gate-ring-theirs").resizable().interpolation(.high).frame(width: width, height: 340 * unit)
            if let ring { rim(ring) }
            if let figure = cutout?.figure, !model.out { free(figure) }
            life
            if model.commanderReady, !model.out { ready }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .saturation(model.out ? 0 : 1)
        .opacity(model.out ? 0.6 : 1)
        .frame(width: model.diameter, height: model.diameter)
        .overlay { if !model.viewer { name } }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: model.active)
        .task(id: art.map(ObjectIdentifier.init)) { await cut() }
        .accessibilityHidden(true)
    }

    private func cut() async {
        guard let art, let commander else { cutout = nil; return }
        let made = await FigureCutout.of(art, name: commander)
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { cutout = made }
    }

    // MARK: In the gate

    private var opening: some View {
        ZStack {
            RadialGradient(colors: model.viewer ? [Color(hex: 0xFFE9BD), Color(hex: 0xC9803A)] : [Color(hex: 0xCFE0FF), Color(hex: 0x48608F)],
                           center: .center, startRadius: radius * 0.2, endRadius: radius)
            if let round = cutout?.round {
                Image(uiImage: round).resizable().interpolation(.high)
            } else if let commander {
                NativeCardArtworkView(name: commander, variant: .inspection, contentMode: .fill, artOnly: true, settled: { art = $0 }) { _, _ in initial }
                    .frame(width: 2 * radius, height: 2 * radius)
            } else {
                initial
            }
        }
        .frame(width: 2 * radius, height: 2 * radius)
        .clipShape(Circle())
        .position(middle)
    }

    private func free(_ figure: UIImage) -> some View {
        let tall = radius * (FigureCutout.reachTop + 1)
        return Image(uiImage: figure).resizable().interpolation(.high)
            .frame(width: 2 * radius * FigureCutout.reachSide, height: tall)
            .position(x: middle.x, y: middle.y + radius - tall / 2)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    private var initial: some View {
        Text(verbatim: String(model.name.prefix(1)).uppercased())
            .font(GateStyle.font(.title, size: radius * 0.95)).foregroundStyle(GateStyle.ink)
            .padding(.bottom, radius * 0.4)
    }

    // MARK: Light

    private struct Ring { let color: Color, edge: Color, glow: Color }

    private var ring: Ring? {
        switch model.mark {
        case .attackable: Ring(color: Color(hex: 0xFF6B4A), edge: Color(hex: 0x6E1208), glow: Color(hex: 0xFF8A72))
        case .target: Ring(color: .white, edge: Color(hex: 0xC2281C), glow: Color(hex: 0xFF8A72))
        case .none:
            // Whose turn it is: light stands in their gate.
            !model.active || model.out ? nil : model.viewer ? Ring(color: Color(hex: 0xFFE08A), edge: GateStyle.goldLine, glow: Color(hex: 0xFFD873))
                : Ring(color: Color(hex: 0xDCEAFF), edge: Color(hex: 0x1D3D78), glow: Color(hex: 0x9CC4FF))
        }
    }

    private func rim(_ ring: Ring) -> some View {
        ZStack {
            Circle().stroke(ring.edge, lineWidth: 4.5)
            Circle().stroke(ring.color, lineWidth: 2.5)
        }
        .frame(width: 2 * radius, height: 2 * radius)
        .position(middle)
    }

    private var light: some View {
        let color = ring?.glow ?? GateStyle.shadow
        return Circle().fill(RadialGradient(stops: [.init(color: color.opacity(ring == nil ? 0.5 : 1), location: 0.6), .init(color: color.opacity(ring == nil ? 0.2 : 0.45), location: 0.8),
                                                    .init(color: color.opacity(0), location: 1)], center: .center, startRadius: 0, endRadius: width * 0.68))
            .frame(width: width * 1.36, height: width * 1.36)
            .position(x: middle.x + (ring == nil ? 3 : 0), y: middle.y)
    }

    // MARK: Life

    private var life: some View {
        let fill = model.out ? Color(hex: 0x5C6474) : model.low ? GateStyle.damage : model.viewer ? GateStyle.navy : GateStyle.theirs
        let line = model.out ? Color(hex: 0xC9CED8) : model.low ? GateStyle.damageLine : Color(hex: model.viewer ? 0xF0C25C : 0xDFE8F8)
        return Text(verbatim: model.out ? String(localized: "Out") : "\(model.life)")
            .font(GateStyle.font(.number, size: width * (model.out ? 0.25 : 0.37)))
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.5)
            .contentTransition(.numericText(value: Double(model.life)))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: model.life)
            .padding(.horizontal, width * 0.08)
            .frame(width: width * 58 / 76, height: width * 28 / 76)
            .background(GatePlate().fill(fill))
            .overlay(GatePlate().stroke(line, lineWidth: 1.5))
            .position(x: width / 2, y: width * 59 / 76)
    }

    private var ready: some View {
        GateCrown(width: width * 0.23)
            .frame(width: width * 0.36, height: width * 0.36)
            .background(Circle().fill(GateStyle.navy))
            .overlay(Circle().strokeBorder(Color(hex: 0x4DFF7A), lineWidth: 2))
            .overlay(Circle().strokeBorder(Color(hex: 0x0B5A26), lineWidth: 1).padding(-1))
            .position(x: width * 0.98, y: width * 0.24)
    }

    /// Carved into the stone beside their gate.
    private var name: some View {
        let size = model.diameter * 0.4
        return Text(verbatim: model.name)
            .font(GateStyle.font(.title, size: size)).foregroundStyle(GateStyle.ink)
            .lineLimit(1).minimumScaleFactor(13 / max(size, 13))
            .frame(width: model.diameter * 1.95, alignment: .leading)
            .offset(x: width / 2 + 5 + model.diameter * 0.975)
    }
}
