import SwiftUI
import UIKit

/// The table: two boards of ink-dark wood, theirs cold, yours in the light of your deck, with a cut between them. Painted once
/// into one picture for each colour and screen, so a frame costs one image.
struct InkTable: View {
    let model: LookTableModel
    @Environment(\.displayScale) private var displayScale
    @State private var painted: UIImage?

    var body: some View {
        GeometryReader { proxy in
            let plan = InkTablePaint(size: proxy.size, seam: model.seam, accent: InkStyle.accent(model.yours), scale: min(displayScale, 3))
            ZStack {
                Color(hex: InkStyle.ink)
                if let image = InkTablePaint.known(plan) ?? painted {
                    Image(uiImage: image).resizable().transition(.opacity)
                }
            }
            .task(id: plan) {
                guard plan.isDrawable else { return }
                // A board opens before its commanders are looked up. Don't paint a colourless table for that moment.
                if model.yours == .none {
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled else { return }
                }
                let image = await InkTablePaint.picture(plan)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.15)) { painted = image }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct InkTablePaint: Hashable, Sendable {
    let size: CGSize
    /// The middle of the table on this screen. The painting's own is at 366 of 844; the two halves stretch to meet it.
    let seam: CGFloat
    let accent: UInt32
    let scale: CGFloat

    private static let own = CGSize(width: 390, height: 844), ownSeam: CGFloat = 366

    var isDrawable: Bool { size.width > 0 && seam > 0 && size.height > seam }

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 1
        return cache
    }()
    private var key: NSString { "\(size.width)|\(size.height)|\(seam)|\(accent)|\(scale)" as NSString }

    static func known(_ plan: InkTablePaint) -> UIImage? { cache.object(forKey: plan.key) }

    static func picture(_ plan: InkTablePaint) async -> UIImage {
        if let image = known(plan) { return image }
        let image = await Task.detached(priority: .userInitiated) { plan.draw() }.value
        cache.setObject(image, forKey: plan.key)
        return image
    }

    private func draw() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        // The painting has 1170 pixels across; more would only cost memory.
        format.scale = min(scale, (size.width > size.height ? 2048 : 1170) / size.width)
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let canvas = context.cgContext, whole = CGRect(origin: .zero, size: size)
            // The phone on its side has a painting of its own, its cut on the seam of the shared layout.
            let wide = size.width > size.height
            if wide { UIImage(named: "ink-table-wide")?.draw(in: whole) } else { halves(UIImage(named: "ink-table-base"), in: canvas) }
            canvas.saveGState()
            canvas.setBlendMode(.plusLighter)
            canvas.setAlpha(0.7)
            canvas.beginTransparencyLayer(auxiliaryInfo: nil)
            if wide { UIImage(named: "ink-table-wide-light")?.draw(in: whole) } else { halves(UIImage(named: "ink-table-light"), in: canvas) }
            UIColor(Color(hex: accent)).setFill()
            context.fill(whole, blendMode: .multiply)
            canvas.endTransparencyLayer()
            canvas.restoreGState()
        }
    }

    private func halves(_ image: UIImage?, in canvas: CGContext) {
        guard let image else { return }
        let above = seam / Self.ownSeam, below = (size.height - seam) / (Self.own.height - Self.ownSeam)
        for (clip, stretch) in [(CGRect(x: 0, y: 0, width: size.width, height: seam), above),
                                (CGRect(x: 0, y: seam, width: size.width, height: size.height - seam), below)] {
            canvas.saveGState()
            canvas.clip(to: clip)
            image.draw(in: CGRect(x: 0, y: seam - Self.ownSeam * stretch, width: size.width, height: Self.own.height * stretch))
            canvas.restoreGState()
        }
    }
}
