import SwiftUI
import UIKit

/// The table in Ember: an inked tavern table at night, seen from above like the cards on it (Caleb picked it of four, 2027-01-01). The moon
/// lies cold on their half, a candle stands on yours, and one seam of light runs between. The table is a single picture; only the seam and the candle move, and only while the phone is cool,
/// nobody has asked for stillness, and somebody is playing.
struct EmberTable: View {
    let model: LookTableModel
    @AppStorage(BoardFXLevel.key) private var level = BoardFXLevel.defaultValue
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.arenaWorldMotion) private var motion
    @ObservedObject private var activity = ScreenActivity.board
    @ObservedObject private var heat = DeviceHeat.shared

    private var moves: Bool {
        !reduceMotion && motion != .off && (BoardFXLevel(rawValue: level) ?? .full) == .full && !heat.isLight && !activity.isIdle && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, wide = size.width > size.height, line = EmberSeam.line(model.seam, wide: wide)
            // Between your cards and the button that hides your hand; on its side over your portrait.
            let candle = wide ? size.height * 0.755 : min(size.height * 688 / 844, size.height - 150 * size.width / 390)
            ZStack(alignment: .topLeading) {
                EmberRoom(size: size)
                waiting(size, line)
                EmberLights(seam: line, width: size.width, high: wide ? size.height * 0.11 : size.width * 110 / 390, unit: wide ? size.height / 640 : size.width / 390, candle: candle, moves: moves)
                    .frame(width: size.width, height: size.height)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The half that waits lies a little darker.
    private func waiting(_ size: CGSize, _ line: CGFloat) -> some View {
        let seam = size.height > 0 ? line / size.height : 0.43
        func shade(_ top: Bool) -> some View {
            LinearGradient(stops: [.init(color: Color(hex: 0x05030A, opacity: top ? 0.24 : 0), location: max(0, seam - 0.08)), .init(color: Color(hex: 0x05030A, opacity: top ? 0 : 0.2), location: min(1, seam + 0.08))],
                           startPoint: .top, endPoint: .bottom)
        }
        return ZStack {
            shade(true).opacity(model.yourTurn ? 1 : 0)
            shade(false).opacity(model.yourTurn ? 0 : 1)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: model.yourTurn)
    }
}

/// The painted table, as wide as the screen; a tall screen shows it a little larger. The phone on its side has a
/// painting of its own.
struct EmberRoom: View {
    let size: CGSize
    var picture = "ember-table"

    var body: some View {
        if size.width > size.height {
            Image("ember-table-wide").resizable().frame(width: size.width, height: size.height)
        } else {
            let high = max(size.height, size.width * 1848 / 854), wide = high * 854 / 1848
            Image(picture).resizable().frame(width: wide, height: high).offset(x: (size.width - wide) / 2)
                .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
        }
    }
}

enum EmberSeam {
    /// The buttons stand in the middle row; the light runs along its upper edge. On its side there are none, and it runs right between the fields.
    static func line(_ middle: CGFloat, wide: Bool = false) -> CGFloat { wide ? middle : middle - 23 }
}

/// The seam and the candle as plain layers: the system's own compositor moves them, a few steps a second, and no view is drawn again.
struct EmberLights: UIViewRepresentable {
    let seam: CGFloat
    let width: CGFloat
    /// How high the seam's light is: lower on its side, where the fields lie closer.
    let high: CGFloat
    /// How large the candle is drawn, against a phone 390 wide.
    let unit: CGFloat
    /// Where its middle is. Nil without one.
    var candle: CGFloat? = nil
    let moves: Bool

    func makeUIView(context: Context) -> EmberLightsView { EmberLightsView() }
    func updateUIView(_ view: EmberLightsView, context: Context) { view.show(seam: seam, width: width, high: high, unit: unit, candle: candle, moves: moves) }
}

final class EmberLightsView: UIView {
    private let seams = (1...3).map { index in
        let layer = CALayer()
        layer.contents = UIImage(named: "ember-seam-\(index)")?.cgImage
        return layer
    }
    private let candle = CALayer(), glow = CALayer()
    private var moving = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        candle.contents = UIImage(named: "ember-candle")?.cgImage
        glow.contents = EmberPictures.kept("candle-glow") {
            EmberPictures.draw(CGSize(width: 64, height: 64), scale: 2) { cg in
                let colors = [EmberStyle.cg(0xFFE0A0, 0.85), EmberStyle.cg(0xFF9A3C, 0.42), EmberStyle.cg(0xFF8A2A, 0.14), EmberStyle.cg(0xFF8A2A, 0)]
                guard let blend = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.2, 0.55, 1]) else { return }
                cg.drawRadialGradient(blend, startCenter: CGPoint(x: 32, y: 32), startRadius: 0, endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
            }
        }.cgImage
        for (index, seam) in seams.enumerated() { seam.opacity = index == 0 ? 1 : 0; layer.addSublayer(seam) }
        layer.addSublayer(glow); layer.addSublayer(candle)
    }
    required init?(coder: NSCoder) { nil }

    func show(seam line: CGFloat, width: CGFloat, high: CGFloat, unit: CGFloat, candle middle: CGFloat?, moves: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let wide = width * 430 / 390
        for seam in seams { seam.frame = CGRect(x: (width - wide) / 2, y: line - high / 2, width: wide, height: high) }
        candle.isHidden = middle == nil; glow.isHidden = middle == nil
        if let middle {
            // The dish is 47 points wide; its middle lies at (150, 148) in a picture of 372 by 312.
            let scale = 47 * unit / 272, light = 150 * unit, x = 32 * unit
            candle.frame = CGRect(x: x - 150 * scale, y: middle - 148 * scale, width: 372 * scale, height: 312 * scale)
            glow.frame = CGRect(x: x - light / 2, y: middle - light / 2, width: light, height: light)
        }
        CATransaction.commit()
        if moves != moving || (moves && seams[0].animation(forKey: "seam") == nil) { moving = moves; animate() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // The system drops a layer's animations while the app is away.
        if window != nil, moving { animate() }
    }

    private func animate() {
        for layer in seams + [glow] { layer.removeAllAnimations() }
        guard moving, window != nil else { return }
        let slow = CAFrameRateRange(minimum: 8, maximum: 15, preferred: 10)
        for (index, seam) in seams.enumerated() {
            // One after the other, never all gone: the line itself lies still, its jags and its light change.
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = (0...3).map { ($0 + 3 - index) % 3 == 0 ? 1 : 0.12 }
            fade.keyTimes = [0, 0.3333, 0.6667, 1]
            fade.duration = 7.5; fade.repeatCount = .infinity; fade.calculationMode = .linear
            fade.preferredFrameRateRange = slow
            seam.add(fade, forKey: "seam")
        }
        let flicker = CAKeyframeAnimation(keyPath: "opacity")
        flicker.values = [0.92, 1, 0.84, 0.97, 0.88, 1, 0.92]
        flicker.duration = 4.1; flicker.repeatCount = .infinity
        flicker.preferredFrameRateRange = slow
        glow.add(flicker, forKey: "flicker")
    }
}
