import CoreImage
import SwiftUI
import UIKit

/// A commander's art for the head of a page: where its figure stands, and the figure alone, so it can step in front of the title.
/// Made once for each picture, off the main thread.
struct HeroFigure {
    /// The figure's middle, as a share of the art's width.
    let focus: CGFloat
    /// The art, a little brighter and richer the darker it is: it stands large on a near-black page.
    let art: UIImage
    let figure: UIImage?
    let mask: FigureFit.Mask?
    /// How bright the brightest patch of its lower half is, 0 to 1: words stand there, and dark art needs less shade under them.
    let brightness: Double

    private final class Box { let value: HeroFigure; init(_ value: HeroFigure) { self.value = value } }
    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.countLimit = 3
        return cache
    }()

    private static func brightness(_ art: CGImage) -> Double {
        let width = 12, height = 10, bytes = FigureCutout.pixels(art, width: width, height: height)
        let lower = (height * 2 / 5..<height).flatMap { y in (0..<width).map { x in
            let at = (y * width + x) * 4
            return (0.3 * Double(bytes[at]) + 0.59 * Double(bytes[at + 1]) + 0.11 * Double(bytes[at + 2])) / 255
        } }
        return lower.max() ?? 1
    }

    private static func lit(_ image: CGImage, dark: Double) -> UIImage {
        let picture = CIImage(cgImage: image).applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.12 + 0.5 * dark])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.08 + 0.22 * dark, kCIInputContrastKey: 1.03])
        return CIContext(options: [.cacheIntermediates: false]).createCGImage(picture, from: picture.extent).map(UIImage.init(cgImage:)) ?? UIImage(cgImage: image)
    }

    private actor Worker {
        func make(_ art: CGImage, key: NSString) -> HeroFigure {
            if let kept = cache.object(forKey: key) { return kept.value }
            let lifted = autoreleasepool { FigureCutout.lift(art) }
            let place = lifted.flatMap { FigureFit.place($0.mask, face: $0.face) }
            let brightness = HeroFigure.brightness(art), lit = { (image: CGImage) in autoreleasepool { HeroFigure.lit(image, dark: 1 - brightness) } }
            let made = HeroFigure(focus: place.flatMap { place in lifted.map { place.center.x / CGFloat($0.mask.width) } } ?? 0.5,
                                  art: lit(art), figure: lifted.map { lit($0.figure) }, mask: lifted?.mask, brightness: brightness)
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

    /// The letters the figure may pass in front of: those it hides so little of that they still read (a tail, a blade, a cloak's hem).
    /// Behind every other letter it stays behind. `letters` and `art`, where the picture lies, are both on the screen.
    static func crossed(_ mask: FigureFit.Mask, letters: [CGRect], art: CGRect) -> [CGRect] {
        let scale = CGFloat(mask.width) / art.width
        func cells(_ from: CGFloat, _ to: CGFloat, _ limit: Int) -> Range<Int> {
            let low = min(limit, max(0, Int(from * scale)))
            return low..<max(low, min(limit, Int(to * scale)))
        }
        return letters.filter { letter in
            let columns = cells(letter.minX - art.minX, letter.maxX - art.minX, mask.width), rows = cells(letter.minY - art.minY, letter.maxY - art.minY, mask.height)
            guard !columns.isEmpty, !rows.isEmpty else { return false }
            let filled = columns.reduce(0) { sum, x in sum + rows.reduce(0) { $0 + (mask[x, $1] ? 1 : 0) } }
            let share = Double(filled) / Double(columns.count * rows.count)
            return share > 0.03 && share < 0.3
        }
    }
}
