import SwiftUI
import UIKit

/// The table in Arcana: an ink-blue tarot cloth, a gold moon behind the opponent and a gold sun behind you, a lily in the free corner.
/// Painted once into one picture for each screen and pair of decks, off the main thread; nothing is blended while the game runs.
struct ArcanaTable: View {
    let model: LookTableModel
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var painted: UIImage?

    var body: some View {
        GeometryReader { proxy in
            let paint = ArcanaTablePaint(size: proxy.size, yours: ArcanaStyle.tableLight(model.yours, viewer: true),
                                         theirs: ArcanaStyle.tableLight(model.theirs, viewer: false), scale: scale)
            ZStack {
                Color(hex: 0x17245C)
                if let image = paint.kept ?? painted { Image(uiImage: image).resizable() }
                turn(proxy.size)
            }
            .task(id: paint) {
                // The commanders' colours arrive a moment after the board: don't paint a table nobody will see.
                if paint.kept == nil, model.yours == .none { try? await Task.sleep(for: .milliseconds(250)) }
                guard proxy.size.width > 0, proxy.size.height > 0, !Task.isCancelled else { return }
                let image = await paint.make()
                if !Task.isCancelled { painted = image }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The half that waits lies a little darker.
    private func turn(_ size: CGSize) -> some View {
        let seam = size.height > 0 ? model.seam / size.height : 0.45, from = max(0, seam - 0.12), to = min(1, seam + 0.12)
        func shade(_ top: Double, _ bottom: Double) -> LinearGradient {
            LinearGradient(stops: [.init(color: Color(hex: ArcanaStyle.shade, opacity: top), location: from), .init(color: Color(hex: ArcanaStyle.shade, opacity: bottom), location: to)],
                           startPoint: .top, endPoint: .bottom)
        }
        return ZStack {
            shade(0.15, 0).opacity(model.yourTurn ? 1 : 0)
            shade(0, 0.15).opacity(model.yourTurn ? 0 : 1)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: model.yourTurn)
    }
}

/// Everything that decides the picture. The cloth comes in three parts, so moon and sun stand behind the portraits on every screen.
struct ArcanaTablePaint: Hashable, Sendable {
    let size: CGSize
    let yours: UInt32, theirs: UInt32
    let scale: CGFloat

    /// The parts in their own points: the far one with its moon, the near one with its sun, the plain cloth between.
    private static let width: CGFloat = 390, far: CGFloat = 168, near: CGFloat = 242, plain: CGFloat = 140
    private static let moon = CGPoint(x: 194.7, y: 78.3), sun = CGPoint(x: 194.7, y: 86.2)

    private var key: NSString { "\(size.width)|\(size.height)|\(yours)|\(theirs)|\(scale)" as NSString }
    /// One screen's table is about 12 MB; a second is kept only while a game changes.
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 2
        return cache
    }()
    var kept: UIImage? { Self.cache.object(forKey: key) }

    func make() async -> UIImage {
        if let kept { return kept }
        let image = await Task.detached(priority: .userInitiated) { draw() }.value
        Self.cache.setObject(image, forKey: key)
        return image
    }

    func draw() -> UIImage {
        let wide = size.width > size.height
        let canvas = ArenaCanvas(screen: size, look: .arcana)
        let them = canvas.point(ArenaLayout.lookPortrait.opponentMedallion), you = canvas.point(ArenaLayout.lookPortrait.viewerMedallion)
        let format = UIGraphicsImageRendererFormat.preferred()
        // The parts have 1170 pixels across; more would only cost memory.
        format.scale = min(scale, (wide ? 1847 : 1170) / size.width)
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext, all = CGRect(origin: .zero, size: size)
            UIColor.arcana(0x17245C).setFill()
            cg.fill(all)
            guard !wide else {
                // Painted for the phone on its side, with the moon and the sun where the shared layout has the portraits.
                UIImage(named: "arcana-table-wide")?.draw(in: all)
                cg.setBlendMode(.softLight)
                light(theirs, 0.55, at: CGPoint(x: size.width * 0.45, y: size.height * 0.1), radius: size.width * 0.5, in: cg)
                light(yours, 0.5, at: CGPoint(x: size.width * 0.45, y: size.height * 0.85), radius: size.width * 0.5, in: cg)
                return
            }
            // The crescent looks out a little at the right of their portrait, and ends before their name. Each part is as large as it must be to reach the edges.
            let moon = CGPoint(x: them.x + canvas.length(1), y: them.y)
            let above = max(moon.x / Self.moon.x, (size.width - moon.x) / (Self.width - Self.moon.x), moon.y / Self.moon.y)
            let below = max(you.x / Self.sun.x, (size.width - you.x) / (Self.width - Self.sun.x), (size.height - you.y) / (Self.near - Self.sun.y))
            let farRect = CGRect(x: moon.x - Self.moon.x * above, y: moon.y - Self.moon.y * above, width: Self.width * above, height: Self.far * above)
            let nearRect = CGRect(x: you.x - Self.sun.x * below, y: you.y - Self.sun.y * below, width: Self.width * below, height: Self.near * below)

            let stretch = size.width / Self.width, blend = 28 * stretch
            if let cloth = UIImage(named: "arcana-table-cloth") {
                // Every other piece is turned over, so its edges meet themselves.
                var top = farRect.maxY, turned = false
                while top < nearRect.minY + blend {
                    let piece = CGRect(x: 0, y: top, width: size.width, height: Self.plain * stretch)
                    cg.saveGState()
                    if turned { cg.translateBy(x: 0, y: piece.minY + piece.maxY); cg.scaleBy(x: 1, y: -1) }
                    cloth.draw(in: piece)
                    cg.restoreGState()
                    top = piece.maxY
                    turned.toggle()
                }
            }
            cg.saveGState()
            if let fade = Self.fade(height: nearRect.height, blend: blend) { cg.clip(to: nearRect, mask: fade) }
            UIImage(named: "arcana-table-near")?.draw(in: nearRect)
            cg.restoreGState()
            UIImage(named: "arcana-table-far")?.draw(in: farRect)

            cg.setBlendMode(.softLight)
            light(theirs, 0.6, at: CGPoint(x: size.width / 2, y: size.height * 0.12), radius: size.width * 1.05, in: cg)
            light(yours, 0.5, at: CGPoint(x: size.width / 2, y: size.height * 0.72), radius: size.width * 1.1, in: cg)
        }
    }

    private func light(_ color: UInt32, _ strength: CGFloat, at center: CGPoint, radius: CGFloat, in cg: CGContext) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor.arcana(color, strength).cgColor, UIColor.arcana(color, 0).cgColor] as CFArray,
                                        locations: [0, 1]) else { return }
        cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    /// A grey strip that lets the near part in softly over its first `blend` points.
    private static func fade(height: CGFloat, blend: CGFloat) -> CGImage? {
        let rows = max(2, Int(height)), soft = max(1, Int(blend))
        // A mask is laid in upside down: its first row is the part's lowest.
        let grey = (0..<rows).map { UInt8(min(255, (rows - 1 - $0) * 255 / soft)) }
        guard let data = CGDataProvider(data: Data(grey) as CFData) else { return nil }
        return CGImage(width: 1, height: rows, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
