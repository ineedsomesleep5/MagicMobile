import SwiftUI
import UIKit

/// A breath run by the system's own animator. Stepping a glow from SwiftUI walks the whole board's view graph on every step:
/// on Caleb's phone (2026-12-30) that was a third of the main thread's work in a game, whatever else happened. Core
/// Animation runs this one outside the app, which does nothing while it breathes. `BoardBreath` stays for glows that need
/// their value in SwiftUI.
enum SystemBreath {
    static let key = "breath"

    /// From where the layer rests to `far` and back, forever. Every breath counts from the same moment, so glows with one period
    /// rise and fall together.
    static func animation(_ keyPath: String, from rest: Double, to far: Double, period: Double, hot: Bool) -> CABasicAnimation {
        let breath = CABasicAnimation(keyPath: keyPath)
        breath.fromValue = rest
        breath.toValue = far
        breath.duration = period
        breath.autoreverses = true
        breath.repeatCount = .infinity
        breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        // It sets out from its resting place when the others do: nothing jumps when a card appears or the board wakes.
        breath.beginTime = joins(now: CACurrentMediaTime(), period: period)
        // Kept while the app is in the background; it would be gone when the player returns.
        breath.isRemovedOnCompletion = false
        // A light this slow looks the same at a few steps a second, and the display rests in between.
        breath.preferredFrameRateRange = hot ? CAFrameRateRange(minimum: 8, maximum: 15, preferred: 15)
                                             : CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        return breath
    }

    /// The next moment every breath with this period sets out from where it rests.
    static func joins(now: TimeInterval, period: Double) -> TimeInterval {
        (now / (2 * period)).rounded(.up) * 2 * period
    }
}

/// A still picture whose light breathes: the hand's playable glow. Lit and still once the board is idle.
struct BreathingImage: UIViewRepresentable {
    let image: UIImage
    let period: Double
    let low: Double
    @ObservedObject private var heat = DeviceHeat.shared
    @ObservedObject private var activity = ScreenActivity.board

    init(image: UIImage, period: Double, low: Double) {
        self.image = image
        self.period = period
        self.low = low
    }

    func makeUIView(context: Context) -> LightView { LightView() }

    func updateUIView(_ view: LightView, context: Context) {
        view.show(image, breath: activity.isIdle ? nil : .init(period: period, low: low, hot: heat.isLight))
    }

    final class LightView: UIView {
        struct Breath: Equatable {
            let period: Double, low: Double, hot: Bool
        }

        private var breath: Breath?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            layer.contentsGravity = .resize
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        func show(_ image: UIImage, breath: Breath?) {
            layer.contents = image.cgImage
            guard breath != self.breath else { return }
            let resting = breath == nil && self.breath != nil
            let light = layer.presentation()?.opacity ?? 1
            self.breath = breath
            layer.removeAnimation(forKey: SystemBreath.key)
            if resting {
                // It settles at full light instead of jumping there.
                let settle = CABasicAnimation(keyPath: "opacity")
                settle.fromValue = light
                settle.toValue = 1
                settle.duration = 0.6
                layer.add(settle, forKey: "settle")
            }
            breathe()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            breathe()
        }

        private func breathe() {
            guard window != nil, let breath, layer.animation(forKey: SystemBreath.key) == nil else { return }
            layer.add(SystemBreath.animation("opacity", from: 1, to: breath.low, period: breath.period, hot: breath.hot), forKey: SystemBreath.key)
        }
    }
}

/// A soft band of colour that sweeps across and back: a commander's foil. With Reduce Motion it stays in the middle; once the
/// board is idle it waits past the edge.
struct SweepingBand: UIViewRepresentable {
    let colors: [Color]
    let period: Double
    let still: Bool
    @ObservedObject private var heat = DeviceHeat.shared
    @ObservedObject private var activity = ScreenActivity.board

    init(colors: [Color], period: Double, still: Bool) {
        self.colors = colors
        self.period = period
        self.still = still
    }

    func makeUIView(context: Context) -> BandView { BandView() }

    func updateUIView(_ view: BandView, context: Context) {
        let motion: BandView.Motion = still ? .middle : activity.isIdle ? .away : .sweeping(period: period, hot: heat.isLight)
        view.show(colors.map { UIColor($0) }, motion: motion)
    }

    final class BandView: UIView {
        enum Motion: Equatable {
            case middle, away
            case sweeping(period: Double, hot: Bool)
        }

        private let band = CAGradientLayer()
        private var colors: [UIColor] = []
        private var motion = Motion.away
        private var drawn: CGSize = .zero

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            band.startPoint = .zero
            band.endPoint = CGPoint(x: 1, y: 1)
            band.locations = [0, 0.32, 0.5, 0.68, 1]
            band.transform = CATransform3DMakeRotation(25 * .pi / 180, 0, 0, 1)
            layer.addSublayer(band)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        func show(_ colors: [UIColor], motion: Motion) {
            if colors != self.colors, let first = colors.first, let last = colors.last {
                self.colors = colors
                // It fades out in its own colours, so no grey shows at its edges.
                band.colors = ([first.withAlphaComponent(0)] + colors + [last.withAlphaComponent(0)]).map(\.cgColor)
            }
            guard motion != self.motion else { return }
            self.motion = motion
            place(leaving: motion == .away)
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != drawn else { return }
            drawn = bounds.size
            place(leaving: false)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if band.animation(forKey: SystemBreath.key) == nil { place(leaving: false) }
        }

        /// Its place and, while it sweeps, the sweep: from past one edge to past the other. It waits past the far edge.
        private func place(leaving: Bool) {
            guard drawn.width > 0 else { return }
            let seen = band.presentation()?.position.x
            let near = drawn.width * -0.35, far = drawn.width * 1.25
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            band.bounds = CGRect(x: 0, y: 0, width: drawn.width * 0.9, height: drawn.height * 1.6)
            band.position = CGPoint(x: motion == .middle ? drawn.width * 0.45 : far, y: drawn.height * 0.5)
            CATransaction.commit()
            band.removeAnimation(forKey: SystemBreath.key)
            if leaving, let seen {
                let leave = CABasicAnimation(keyPath: "position.x")
                leave.fromValue = seen
                leave.toValue = far
                leave.duration = 0.6
                band.add(leave, forKey: "leave")
            }
            guard window != nil, case .sweeping(let period, let hot) = motion else { return }
            band.add(SystemBreath.animation("position.x", from: far, to: near, period: period, hot: hot), forKey: SystemBreath.key)
        }
    }
}
