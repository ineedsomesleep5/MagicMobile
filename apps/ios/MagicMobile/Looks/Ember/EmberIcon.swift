import SwiftUI
import UIKit

/// The app's symbols as this world draws them: a bold line with a dark edge, baked once for each size and colour.
struct EmberIcon: View {
    let symbol: String
    var size: CGFloat = 22
    var color: UInt32 = EmberStyle.paper
    @Environment(\.displayScale) private var scale

    var body: some View {
        Image(uiImage: EmberPictures.kept("icon|\(symbol)|\(size)|\(color)|\(scale)") {
            EmberPictures.draw(CGSize(width: size + 6, height: size + 6), scale: scale) { _ in
                let setting = UIImage.SymbolConfiguration(pointSize: size, weight: .bold)
                let found = UIImage.sign(LookGlyph.line(symbol), configuration: setting)
                guard let found else { return }
                let fit = min(size / max(found.size.width, 1), size / max(found.size.height, 1)), box = CGSize(width: found.size.width * fit, height: found.size.height * fit)
                let place = CGRect(x: 3 + (size - box.width) / 2, y: 3 + (size - box.height) / 2, width: box.width, height: box.height)
                let edge = found.withTintColor(UIColor(cgColor: EmberStyle.cg(EmberStyle.ink)), renderingMode: .alwaysOriginal)
                for step in 0..<12 { let angle = CGFloat(step) * .pi / 6; edge.draw(in: place.offsetBy(dx: cos(angle) * 1.5, dy: sin(angle) * 1.5 + 0.4)) }
                found.withTintColor(UIColor(cgColor: EmberStyle.cg(color)), renderingMode: .alwaysOriginal).draw(in: place)
            }
        })
        .frame(width: size, height: size)
    }
}

/// A round brass button with its sign.
struct EmberIconFace: View {
    let symbol: String
    var lit = false
    var size: CGFloat = 40

    var body: some View {
        EmberCoin(lit: lit).frame(width: size, height: size).overlay { EmberIcon(symbol: symbol, size: size * 0.5) }
    }
}

/// The name ribbon of a plate, as wide as a page: `EmberTile`'s own, with the whole name on it.
struct EmberRibbon: View {
    let text: String
    let size: CGSize
    var letters: CGFloat = 26
    var tint = LookTint.many
    @Environment(\.displayScale) private var scale

    var body: some View {
        Image(uiImage: EmberPictures.kept("ribbon|\(text)|\(size.width)x\(size.height)|\(letters)|\(tint)|\(scale)") { paint() })
            .padding(-8).frame(width: size.width, height: size.height).accessibilityHidden(true)
    }

    private func paint() -> UIImage {
        EmberPictures.draw(CGSize(width: size.width + 16, height: size.height + 16), scale: scale) { cg in
            cg.translateBy(x: 8, y: 8)
            let w = size.width, m = w / 2, h = size.height - 6, enamel = EmberStyle.enamel(tint)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 3), blur: 7, color: EmberStyle.cg(0x03010A, 0.8))
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
            for side in ["M0 16L26 10V\(h - 6)L6 \(h + 6)L16 \(h * 0.62)Z", "M\(w) 16L\(w - 26) 10V\(h - 6)L\(w - 6) \(h + 6)L\(w - 16) \(h * 0.62)Z"] {
                let tail = EmberPath.make(side)
                cg.ember(stroke: tail, EmberStyle.ink, 4); cg.ember(fill: tail, enamel, from: CGPoint(x: 0, y: 10), to: CGPoint(x: 0, y: h))
            }
            let band = EmberPath.make("M14 12Q\(m) -4 \(w - 14) 12V\(h - 2)Q\(m) \(h - 18) 14 \(h - 2)Z")
            cg.ember(stroke: band, EmberStyle.ink, 5); cg.ember(fill: band, [0x2E1C2D, 0x180D18], from: .zero, to: CGPoint(x: 0, y: h))
            cg.endTransparencyLayer(); cg.restoreGState()
            cg.ember(stroke: EmberPath.make("M17 15Q\(m) -1 \(w - 17) 15"), enamel[0], 2.4); cg.ember(stroke: EmberPath.make("M17 \(h - 5)Q\(m) \(h - 21) \(w - 17) \(h - 5)"), enamel[1], 2.4)
            let room = w - 50, wide = max(EmberLetters.width(text), 0.01), least: CGFloat = 13
            var shown = text, size = min(letters, max(least, room / wide)), narrow = min(1, room / (wide * size))
            if narrow < 0.76 {
                // Longer than the page is wide: its first words.
                var words = text.split(separator: " ")
                while words.count > 1, EmberLetters.width(shown) * least * 0.76 > room { words.removeLast(); shown = words.joined(separator: " ") + "…" }
                while shown.count > 4, EmberLetters.width(shown) * least * 0.76 > room { shown = shown.dropLast(2) + "…" }
                size = least; narrow = max(0.76, min(1, room / (EmberLetters.width(shown) * size)))
            }
            let base = h / 2 + 5 + size * 0.34
            let path = EmberLetters.arch(shown, size: size, left: CGPoint(x: 14, y: base), right: CGPoint(x: w - 14, y: base), rise: 8, narrow: narrow)
            cg.saveGState(); cg.translateBy(x: 0, y: 1.4); cg.ember(stroke: path, EmberStyle.ink, 3); cg.restoreGState()
            cg.ember(fill: path, EmberStyle.name)
        }
    }
}
