import SwiftUI
import UIKit

/// The table: a stone terrace above the clouds with a line of light across it, in the colour of your deck. Painted once into one
/// picture for each colour and screen, so a frame costs one image.
struct GateTable: View {
    let model: LookTableModel
    @Environment(\.displayScale) private var displayScale
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var painted: UIImage?

    var body: some View {
        GeometryReader { proxy in
            let plan = GateTablePaint(size: proxy.size, seam: model.seam, yours: model.yours, theirs: model.theirs, scale: min(displayScale, 3))
            ZStack {
                if let image = GateTablePaint.known(plan) ?? painted {
                    Image(uiImage: image).resizable().transition(.opacity)
                } else {
                    // The same stone without its picture, for the first moment.
                    LinearGradient(colors: [Color(hex: 0xC4BBB6), Color(hex: 0xD2C0AE)], startPoint: .top, endPoint: .bottom)
                }
                waiting(plan)
            }
            .task(id: plan) {
                guard plan.isDrawable else { return }
                // A board opens before its commanders are looked up. Don't paint a table for that moment.
                if model.yours == .none {
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled else { return }
                }
                let image = await GateTablePaint.picture(plan)
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { painted = image }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The half that waits lies in a light shade; the words on it stay easy to read.
    private func waiting(_ plan: GateTablePaint) -> some View {
        let shade = GateStyle.shadow.opacity(0.11), line = max(0, min(plan.line, plan.size.height))
        return VStack(spacing: 0) {
            shade.frame(height: line).opacity(model.yourTurn ? 1 : 0)
            shade.opacity(model.yourTurn ? 0 : 1)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: model.yourTurn)
    }
}

struct GateTablePaint: Hashable, Sendable {
    let size: CGSize
    let seam: CGFloat
    let yours: LookTint, theirs: LookTint
    let scale: CGFloat

    /// The painting, in points: the line of light at 366, the carved edges above 76 and below 640 with the bird bath, plain floor between.
    private static let own = CGSize(width: 390, height: 844), ownLine: CGFloat = 366, head: CGFloat = 76, foot: CGFloat = 640

    var isDrawable: Bool { size.width > 0 && line > 0 && size.height > line }

    /// The light runs along the upper edge of the buttons, which hang from it: 22 above the middle of the shared layout's 383.
    /// With the phone on its side there are no buttons there, and it runs right between the fields.
    var line: CGFloat { wide ? seam : seam * 361 / 383 }
    private var wide: Bool { size.width > size.height }

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 1
        return cache
    }()
    private var key: NSString { "\(size.width)|\(size.height)|\(seam)|\(yours)|\(theirs)|\(scale)" as NSString }

    static func known(_ plan: GateTablePaint) -> UIImage? { cache.object(forKey: plan.key) }

    static func picture(_ plan: GateTablePaint) async -> UIImage {
        if let image = known(plan) { return image }
        let image = await Task.detached(priority: .userInitiated) { plan.draw() }.value
        cache.setObject(image, forKey: plan.key)
        return image
    }

    private func draw() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        // The painting has 1170 pixels across; more would only cost memory.
        format.scale = min(scale, max(1, (wide ? 1847 : 1170) / size.width))
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let canvas = context.cgContext
            UIColor(Color(hex: 0xCBBDB0)).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            if wide {
                UIImage(named: "gate-table-wide")?.draw(in: CGRect(origin: .zero, size: size))
            } else {
                stone(in: canvas)
                zenith(in: canvas)
            }
            light(in: canvas)
        }
    }

    /// Carved edges and the round bath keep their shape; only the plain floor stretches to meet the line and the screen.
    private func stone(in canvas: CGContext) {
        guard let image = UIImage(named: "gate-table") else { return }
        let across = size.width / Self.own.width
        // On a wide screen the edges stay as slim as their half allows.
        let up = min(across, line * 0.3 / Self.head), down = min(across, (size.height - line) * 0.55 / (Self.own.height - Self.foot))
        let head = Self.head * up, foot = size.height - (Self.own.height - Self.foot) * down
        let bands: [(from: ClosedRange<CGFloat>, to: ClosedRange<CGFloat>)] = [(0...Self.head, 0...head), (Self.head...Self.ownLine, head...line),
                                                                               (Self.ownLine...Self.foot, line...foot), (Self.foot...Self.own.height, foot...size.height)]
        for band in bands {
            let stretch = (band.to.upperBound - band.to.lowerBound) / (band.from.upperBound - band.from.lowerBound)
            canvas.saveGState()
            // Half a point more: no gap where two bands meet.
            canvas.clip(to: CGRect(x: 0, y: band.to.lowerBound, width: size.width, height: band.to.upperBound - band.to.lowerBound + 0.5))
            image.draw(in: CGRect(x: 0, y: band.to.lowerBound - band.from.lowerBound * stretch, width: size.width, height: Self.own.height * stretch))
            canvas.restoreGState()
        }
    }

    /// The sky deepens upwards, as it does over the menus: the clock and the battery are white and stand on it.
    private func zenith(in canvas: CGContext) {
        let colors = [0x5C82C4, 0x6388C8, 0xFFFFFF].map { UIColor(Color(hex: $0)).cgColor }
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, 0.55, 1]) else { return }
        canvas.saveGState()
        canvas.setBlendMode(.multiply)
        canvas.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 76), options: [])
        canvas.restoreGState()
    }

    /// A wash of each commander's colour on their half, strongest at the line; then the line itself, white between two darker edges.
    private func light(in canvas: CGContext) {
        let mine = GateStyle.seam(yours), other = GateStyle.seam(theirs)
        func glow(_ hex: UInt32, reach: CGFloat, strength: CGFloat, up: Bool) {
            let color = UIColor(Color(hex: hex)), stops = [strength, strength * 0.4, 0].map { color.withAlphaComponent($0).cgColor }
            guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops as CFArray, locations: [0, 0.4, 1]) else { return }
            canvas.drawLinearGradient(gradient, start: CGPoint(x: 0, y: line), end: CGPoint(x: 0, y: line + (up ? -reach : reach)), options: [])
        }
        glow(other.light, reach: line * 0.6, strength: 0.3, up: true)
        glow(mine.light, reach: (size.height - line) * 0.55, strength: 0.3, up: false)
        glow(mine.light, reach: 15, strength: 0.9, up: true)
        glow(mine.light, reach: 15, strength: 0.9, up: false)
        UIColor(Color(hex: mine.line)).setFill()
        canvas.fill(CGRect(x: 0, y: line - 2.5, width: size.width, height: 5))
        UIColor.white.setFill()
        canvas.fill(CGRect(x: 0, y: line - 1.5, width: size.width, height: 3))
    }
}
