import SwiftUI
import UIKit

/// The table in Modern: one open slate, their half in a cool light and yours in your deck's. Painted once into one picture, off the
/// main thread, and kept; nothing is blended while the game runs.
struct ModernTable: View {
    let model: LookTableModel
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var painted: (key: String, image: UIImage)?

    var body: some View {
        GeometryReader { proxy in
            let paint = Paint(size: proxy.size, seam: model.seam, scale: scale, yours: ModernStyle.tableLight(model.yours),
                              theirs: ModernStyle.theirTableLight(against: model.yours))
            ZStack {
                if let image = paint.kept ?? painted?.image {
                    Image(uiImage: image).resizable()
                } else {
                    paint.sketch
                }
                turn
            }
            .task(id: paint) {
                // The commanders' colours arrive a moment after the board: don't paint a table nobody will see.
                if paint.kept == nil { try? await Task.sleep(for: .milliseconds(60)) }
                guard proxy.size.width > 0, !Task.isCancelled, let image = await paint.make(), !Task.isCancelled else { return }
                painted = (paint.key, image)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The half that waits lies a little darker.
    private var turn: some View {
        GeometryReader { proxy in
            let seam = proxy.size.height > 0 ? model.seam / proxy.size.height : 0.45
            ZStack {
                shade(from: max(0, seam - 0.12), to: min(1, seam + 0.12), top: true).opacity(model.yourTurn ? 1 : 0)
                shade(from: max(0, seam - 0.12), to: min(1, seam + 0.12), top: false).opacity(model.yourTurn ? 0 : 1)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: model.yourTurn)
        }
    }
    private func shade(from: CGFloat, to: CGFloat, top: Bool) -> some View {
        LinearGradient(stops: [.init(color: .black.opacity(top ? 0.16 : 0), location: from), .init(color: .black.opacity(top ? 0 : 0.16), location: to)],
                       startPoint: .top, endPoint: .bottom)
    }

    /// Everything that decides the picture.
    private struct Paint: Hashable {
        let size: CGSize, seam: CGFloat, scale: CGFloat
        let yours: UInt32, theirs: UInt32

        var key: String { "\(Int(size.width))x\(Int(size.height))|\(Int(seam))|\(scale)|\(yours)|\(theirs)" }
        var kept: UIImage? { Self.cache.object(forKey: key as NSString) }

        func hash(into hasher: inout Hasher) { hasher.combine(key) }
        static func == (a: Paint, b: Paint) -> Bool { a.key == b.key }

        /// One screen's table is about 12 MB; a second is kept only while a game changes.
        private static let cache: NSCache<NSString, UIImage> = {
            let cache = NSCache<NSString, UIImage>()
            cache.countLimit = 2
            return cache
        }()

        /// Stands in until the first picture is ready: the same two lights, without the stone.
        var sketch: some View {
            ZStack {
                Color(hex: ModernStyle.tableGround)
                LinearGradient(colors: [Color(hex: theirs, opacity: 0.38), Color(hex: yours, opacity: 0.3)], startPoint: .top, endPoint: .bottom)
            }
        }

        func make() async -> UIImage? {
            if let kept { return kept }
            let image = await Task.detached(priority: .userInitiated) { paint() }.value
            if let image { Self.cache.setObject(image, forKey: key as NSString) }
            return image
        }

        /// Two grey pictures of the same slate, one lit from their side and one from yours: each takes its colour, then they add up.
        private func paint() -> UIImage? {
            let wide = size.width > size.height
            guard let far = UIImage(named: wide ? "modern-table-wide-theirs" : "modern-table-theirs"),
                  let near = UIImage(named: wide ? "modern-table-wide-yours" : "modern-table-yours") else { return nil }
            // Drawn on 390 x 844 with the seam at 383. It fills the screen and keeps its seam on the board's.
            let drawn = CGSize(width: 390, height: 844), middle: CGFloat = 383
            let stretch = max(seam / middle, (size.height - seam) / (drawn.height - middle))
            let place = wide ? CGRect(origin: .zero, size: size) : CGRect(x: 0, y: seam - middle * stretch, width: size.width, height: drawn.height * stretch)
            let format = UIGraphicsImageRendererFormat.preferred()
            format.scale = wide ? min(scale, 2048 / size.width) : scale
            format.opaque = true
            format.preferredRange = .standard
            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cg = context.cgContext, all = CGRect(origin: .zero, size: size)
                UIColor(Color(hex: ModernStyle.tableGround)).setFill()
                cg.fill(all)
                for (light, color) in [(far, theirs), (near, yours)] {
                    cg.saveGState()
                    cg.setBlendMode(.screen)
                    cg.beginTransparencyLayer(auxiliaryInfo: nil)
                    light.draw(in: place)
                    UIColor(Color(hex: color)).setFill()
                    cg.setBlendMode(.multiply)
                    cg.fill(all)
                    cg.endTransparencyLayer()
                    cg.restoreGState()
                }
            }
        }
    }
}
