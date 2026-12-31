import SwiftUI
import UIKit

/// A commander's art for the head of a page: where its figure stands, and the figure alone, so it can step in front of the title.
/// Made once for each picture, off the main thread.
struct HeroFigure {
    /// The figure's middle, as a share of the art's width.
    let focus: CGFloat
    let figure: UIImage?
    let mask: FigureFit.Mask?

    private final class Box { let value: HeroFigure; init(_ value: HeroFigure) { self.value = value } }
    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.countLimit = 3
        return cache
    }()

    private actor Worker {
        func make(_ art: CGImage, key: NSString) -> HeroFigure {
            if let kept = cache.object(forKey: key) { return kept.value }
            let lifted = autoreleasepool { FigureCutout.lift(art) }
            let place = lifted.flatMap { FigureFit.place($0.mask, face: $0.face) }
            let made = HeroFigure(focus: place.flatMap { place in lifted.map { place.center.x / CGFloat($0.mask.width) } } ?? 0.5,
                                  figure: lifted.map { UIImage(cgImage: $0.figure) }, mask: lifted?.mask)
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

    /// Whether the figure may stand in front of words in `box` (shares of the art's width and height): it covers a little of them, in
    /// narrow pieces, so every word still reads. Otherwise it stays behind.
    static func mayCover(_ mask: FigureFit.Mask, box: CGRect) -> Bool {
        let columns = Int(box.minX * CGFloat(mask.width))..<max(Int(box.minX * CGFloat(mask.width)) + 1, Int(box.maxX * CGFloat(mask.width)))
        let rows = Int(box.minY * CGFloat(mask.height))..<max(Int(box.minY * CGFloat(mask.height)) + 1, Int(box.maxY * CGFloat(mask.height)))
        var covered = 0, run = 0, longest = 0
        for x in columns {
            let filled = rows.reduce(0) { $0 + (mask[x, $1] ? 1 : 0) }
            if filled * 10 > rows.count * 4 { covered += 1; run += 1; longest = max(longest, run) } else { run = 0 }
        }
        let share = CGFloat(covered) / CGFloat(columns.count)
        return share > 0.03 && share < 0.26 && CGFloat(longest) / CGFloat(columns.count) < 0.15
    }
}
