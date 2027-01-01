import SwiftUI
import UIKit

/// The table in Observatory: blue lacquer under an engraved arc, warm on your side, and the orrery at your left, whose planets are the
/// colours of your deck. Painted once into one picture, off the main thread, and kept; nothing is blended while the game runs.
struct ObservatoryTable: View {
    let model: LookTableModel
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var painted: UIImage?

    var body: some View {
        GeometryReader { proxy in
            let paint = Paint(width: Int(proxy.size.width.rounded(.up)), height: Int(proxy.size.height.rounded(.up)), scale: scale, yours: model.yours)
            ZStack {
                if let image = paint.kept ?? painted {
                    Image(uiImage: image).resizable()
                } else {
                    // The same light without the brass, until the first picture is ready.
                    LinearGradient(colors: [Color(hex: 0x1D4384), Color(hex: 0x1B2F62), Color(hex: 0x3A3444)], startPoint: .top, endPoint: .bottom)
                }
                turn(height: proxy.size.height)
            }
            .task(id: paint) {
                // The commander's colours arrive a moment after the board: don't paint a table nobody will see.
                if paint.kept == nil { try? await Task.sleep(for: .milliseconds(60)) }
                guard paint.width > 0, paint.height > 0, !Task.isCancelled, let image = await paint.make(), !Task.isCancelled else { return }
                painted = image
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The half that waits lies a little darker.
    private func turn(height: CGFloat) -> some View {
        let seam = height > 0 ? model.seam / height : 0.45, from = max(0, seam - 0.12), to = min(1, seam + 0.12), dark = Color(hex: 0x020516)
        return ZStack {
            LinearGradient(stops: [.init(color: dark.opacity(0.18), location: from), .init(color: dark.opacity(0), location: to)], startPoint: .top, endPoint: .bottom)
                .opacity(model.yourTurn ? 1 : 0)
            LinearGradient(stops: [.init(color: dark.opacity(0), location: from), .init(color: dark.opacity(0.18), location: to)], startPoint: .top, endPoint: .bottom)
                .opacity(model.yourTurn ? 0 : 1)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: model.yourTurn)
    }

    /// Everything that decides the picture.
    private struct Paint: Hashable {
        let width: Int, height: Int, scale: CGFloat
        let yours: LookTint

        private var key: NSString { "\(width)x\(height)|\(scale)|\(yours.rawValue)" as NSString }
        var kept: UIImage? { Self.cache.object(forKey: key) }

        /// One screen's table is about 12 MB; a second is kept only while a game changes.
        private static let cache: NSCache<NSString, UIImage> = {
            let cache = NSCache<NSString, UIImage>()
            cache.countLimit = 2
            return cache
        }()

        func make() async -> UIImage? {
            if let kept { return kept }
            let image = await Task.detached(priority: .userInitiated) { paint() }.value
            if let image { Self.cache.setObject(image, forKey: key) }
            return image
        }

        /// Where each colour's planet stands on the orrery, drawn 100 by 108.
        private static let planets: [(tint: LookTint, x: CGFloat, y: CGFloat)] = [(.white, 27.6, 64.6), (.blue, 41, 24.8), (.black, 77.5, 60.8), (.red, 47.5, 101), (.green, 5.5, 37)]

        private func paint() -> UIImage? {
            let wide = width > height
            guard let table = UIImage(named: wide ? "observatory-table-wide" : "observatory-table")?.cgImage, let orrery = UIImage(named: "observatory-orrery") else { return nil }
            let size = CGSize(width: width, height: height), unit = size.width / 390
            // The arc keeps its shape; only the plain lacquer under it stretches to the screen's height.
            let head = CGFloat(table.height) * 0.3, drawnHead = 844 * 0.3 * unit
            guard let top = table.cropping(to: CGRect(x: 0, y: 0, width: CGFloat(table.width), height: head)),
                  let rest = table.cropping(to: CGRect(x: 0, y: head - 1, width: CGFloat(table.width), height: CGFloat(table.height) - head + 1)) else { return nil }
            let format = UIGraphicsImageRendererFormat.preferred()
            format.scale = wide ? min(scale, CGFloat(table.width) / size.width) : scale
            format.opaque = true
            format.preferredRange = .standard
            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cg = context.cgContext
                cg.interpolationQuality = .high
                if wide {
                    UIImage(cgImage: table).draw(in: CGRect(origin: .zero, size: size))
                } else {
                    UIImage(cgImage: rest).draw(in: CGRect(x: 0, y: drawnHead - 1, width: size.width, height: max(1, size.height - drawnHead + 1)))
                    UIImage(cgImage: top).draw(in: CGRect(x: 0, y: 0, width: size.width, height: drawnHead))
                }
                // At your left hand, cut off by the table's edge.
                let k = wide ? 0.72 * size.height / 440 : 0.93 * unit
                let place = CGRect(x: wide ? 2 * k : 0, y: size.height * (wide ? 0.63 : 657 / 844), width: 100 * k, height: 108 * k)
                let clear = CGColor(srgbRed: 0.008, green: 0.02, blue: 0.086, alpha: 0), space = CGColorSpace(name: CGColorSpace.sRGB)
                let shade = CGPoint(x: place.minX + 48 * k, y: place.midY + 5 * k)
                if let dark = clear.copy(alpha: 0.6), let gradient = CGGradient(colorsSpace: space, colors: [dark, dark, clear] as CFArray, locations: [0, 0.78, 1]) {
                    cg.drawRadialGradient(gradient, startCenter: shade, startRadius: 0, endCenter: shade, endRadius: 64 * k, options: [])
                }
                orrery.draw(in: place)
                // A deck of one colour lights one planet.
                guard yours != .many, yours != .none,
                      let gradient = CGGradient(colorsSpace: space, colors: [CGColor(srgbRed: 0.3, green: 0.33, blue: 0.45, alpha: 0.7), CGColor(srgbRed: 0.024, green: 0.03, blue: 0.1, alpha: 0.86)] as CFArray,
                                                locations: [0, 0.6]) else { return }
                for planet in Self.planets where planet.tint != yours {
                    let middle = CGPoint(x: place.minX + planet.x * k, y: place.minY + planet.y * k), radius = 7 * k
                    cg.saveGState()
                    cg.addEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius))
                    cg.clip()
                    cg.drawRadialGradient(gradient, startCenter: CGPoint(x: middle.x - 2 * k, y: middle.y - 3 * k), startRadius: 0, endCenter: middle, endRadius: radius, options: .drawsAfterEndLocation)
                    cg.restoreGState()
                }
            }
        }
    }
}
