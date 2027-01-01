import CoreImage
import SwiftUI
import UIKit

/// A commander's art for the head of a page: where its figure stands, and the figure alone, so it can step in front of the title.
/// Made once for each picture, off the main thread.
struct HeroFigure {
    /// Its head, in shares of the art from the upper left.
    let head: CGPoint
    /// Where the figure alone is balanced, across the art: between its head and the middle of its body.
    let stance: CGFloat
    /// The top of its head, as a share of the art's height.
    let crown: CGFloat
    /// The art, a little brighter and richer the darker it is: it stands large on a near-black page.
    let art: UIImage
    /// The art's colours alone, a few points large: stretched, it is a soft light.
    let haze: UIImage
    let figure: UIImage?
    let mask: FigureFit.Mask?
    /// How bright the brightest patch of its lower half is, 0 to 1: words stand there, and dark art needs less shade under them.
    let brightness: Double

    private final class Box { let value: HeroFigure; init(_ value: HeroFigure) { self.value = value } }
    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.countLimit = 4
        return cache
    }()

    /// Where the figure first stands from the top, in the columns round its middle.
    private static func crown(_ mask: FigureFit.Mask, focus: CGFloat) -> CGFloat {
        let middle = Int(focus * CGFloat(mask.width)), reach = max(2, mask.width / 14)
        let row = (0..<mask.height).first { y in (middle - reach...middle + reach).reduce(0) { $0 + (mask[$1, y] ? 1 : 0) } > reach / 3 }
        return CGFloat(row ?? mask.height / 8) / CGFloat(mask.height)
    }

    private static func brightness(_ art: CGImage) -> Double {
        let width = 12, height = 10, bytes = FigureCutout.pixels(art, width: width, height: height)
        let lower = (height * 2 / 5..<height).flatMap { y in (0..<width).map { x in
            let at = (y * width + x) * 4
            return (0.3 * Double(bytes[at]) + 0.59 * Double(bytes[at + 1]) + 0.11 * Double(bytes[at + 2])) / 255
        } }
        return lower.max() ?? 1
    }

    private static func haze(_ art: CGImage) -> UIImage {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        // Down in two steps: straight to a few points would pick single dots.
        func small(_ image: UIImage, _ size: CGSize) -> UIImage { UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) } }
        return small(small(UIImage(cgImage: art), CGSize(width: 48, height: 48)), CGSize(width: 5, height: 6))
    }

    private static func lit(_ image: CGImage, dark: Double) -> UIImage {
        let picture = CIImage(cgImage: image).applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.12 + 0.5 * dark])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.08 + 0.22 * dark, kCIInputContrastKey: 1.03])
        return CIContext(options: [.cacheIntermediates: false]).createCGImage(picture, from: picture.extent).map(UIImage.init(cgImage:)) ?? UIImage(cgImage: image)
    }

    private actor Worker {
        private nonisolated let queue = ArtQueue.make("hero")
        nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

        func make(_ art: CGImage, key: NSString) -> HeroFigure {
            if let kept = cache.object(forKey: key) { return kept.value }
            let gaze = ArtFocus.gaze(art), lifted = autoreleasepool { FigureCutout.lift(art, gaze: gaze) }
            let brightness = HeroFigure.brightness(art), lit = { (image: CGImage) in autoreleasepool { HeroFigure.lit(image, dark: 1 - brightness) } }
            let face = lifted?.face.flatMap { face in lifted.map { CGPoint(x: face.midX / CGFloat($0.mask.width), y: face.midY / CGFloat($0.mask.height)) } }
            let head = face ?? gaze ?? CGPoint(x: 0.5, y: 0.3)
            let made = HeroFigure(head: head, stance: lifted?.mask.middle().map { (head.x + $0) / 2 } ?? head.x, crown: lifted.map { HeroFigure.crown($0.mask, focus: head.x) } ?? 0.12,
                                  art: lit(art), haze: HeroFigure.haze(art), figure: lifted.map { lit($0.figure) }, mask: lifted?.mask, brightness: brightness)
            cache.setObject(Box(made), forKey: key)
            return made
        }
    }
    private static let worker = Worker()

    static func of(_ art: UIImage, name: String) async -> HeroFigure? {
        guard let picture = art.cgImage else { return nil }
        let key = FigureCutout.key(picture, name: name)
        if let kept = cache.object(forKey: key) { return kept.value }
        return await worker.make(picture, key: key)
    }

    /// How much of each letter the figure would hide. `letters` and `art`, where the picture lies, are both on the screen.
    static func hides(_ mask: FigureFit.Mask, letters: [CGRect], art: CGRect) -> [Double] {
        let scale = CGFloat(mask.width) / art.width
        func cells(_ from: CGFloat, _ to: CGFloat, _ limit: Int) -> Range<Int> {
            let low = min(limit, max(0, Int(from * scale)))
            return low..<max(low, min(limit, Int(to * scale)))
        }
        return letters.map { letter in
            let columns = cells(letter.minX - art.minX, letter.maxX - art.minX, mask.width), rows = cells(letter.minY - art.minY, letter.maxY - art.minY, mask.height)
            guard !columns.isEmpty, !rows.isEmpty else { return 0 }
            let filled = columns.reduce(0) { sum, x in sum + rows.reduce(0) { $0 + (mask[x, $1] ? 1 : 0) } }
            return Double(filled) / Double((letter.width * letter.height * scale * scale).rounded(.up))
        }
    }
}

/// A card's art, with its figure once that is known.
struct ModernArt {
    let name: String, art: UIImage, figure: HeroFigure?
    var head: CGPoint { figure?.head ?? ArtFocus.head(art) ?? CGPoint(x: 0.5, y: 0.3) }

    /// The last few, so a page or a cover seen before stands complete at once.
    @MainActor private static var kept: [(key: String, value: ModernArt)] = []
    private static func key(_ name: String, _ art: CardArtSelection) -> String { "\(name)|\(art.hashValue)" }
    @MainActor static func kept(_ name: String, _ art: CardArtSelection) -> ModernArt? { kept.first { $0.key == key(name, art) }?.value }
    @MainActor static func keep(_ value: ModernArt, _ art: CardArtSelection) {
        let key = key(value.name, art)
        kept = [(key, value)] + kept.filter { $0.key != key }.prefix(3)
    }
}

/// Loads a commander's art by the app's one route, the player's own choice of picture included, and hands it over to be drawn.
struct ModernArtLoader<Content: View>: View {
    let name: String?
    var art: CardArtSelection = .active
    /// A picture shipped with the app, in place of a card's.
    var shipped: String? = nil
    @ViewBuilder let content: (ModernArt?) -> Content
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var shown: ModernArt?

    var body: some View {
        content((shipped ?? name).flatMap { name in [shown, ModernArt.kept(name, art)].compactMap { $0 }.first { $0.name == name } })
            .background {
                if let name, shipped == nil {
                    NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fill, artOnly: true, art: art, settled: { arrived = $0 }) { _, _ in Color.clear }
                        .frame(width: 1, height: 1).clipped().opacity(0).id(name).accessibilityHidden(true)
                }
            }
            .task(id: shipped ?? arrived.map { "\(ObjectIdentifier($0))" }) {
                guard let picture = shipped.flatMap({ UIImage(named: $0) }) ?? arrived, let name = shipped ?? name else { return }
                // The art never waits for its figure: finding one takes a phone a second or two the first time after a start.
                await Patience.show({ await HeroFigure.of(picture, name: name) }) { figure in
                    let made = ModernArt(name: name, art: picture, figure: figure)
                    if figure != nil { ModernArt.keep(made, art) }
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { shown = made }
                }
            }
    }
}
