import SwiftUI

/// One of our own icons (`LookGlyph`) with a dark edge, baked once.
struct EmberIcon: View {
    let symbol: String
    var size: CGFloat = 22
    var color: UInt32 = EmberStyle.paper
    /// Without it on a light plate.
    var edged = true
    @Environment(\.displayScale) private var scale

    var body: some View {
        Image(uiImage: EmberPictures.kept("icon|\(symbol)|\(size)|\(color)|\(edged)|\(scale)") {
            EmberPictures.draw(CGSize(width: size + 6, height: size + 6), scale: scale) { _ in
                let setting = UIImage.SymbolConfiguration(pointSize: size, weight: .bold)
                guard let found = UIImage.sign(LookGlyph.line(symbol), configuration: setting) else { return }
                let fit = min(size / max(found.size.width, 1), size / max(found.size.height, 1)), box = CGSize(width: found.size.width * fit, height: found.size.height * fit)
                let place = CGRect(x: 3 + (size - box.width) / 2, y: 3 + (size - box.height) / 2, width: box.width, height: box.height)
                if edged {
                    let edge = found.withTintColor(UIColor(cgColor: EmberStyle.cg(EmberStyle.ink)), renderingMode: .alwaysOriginal)
                    for step in 0..<12 { let angle = CGFloat(step) * .pi / 6; edge.draw(in: place.offsetBy(dx: cos(angle) * 1.5, dy: sin(angle) * 1.5 + 0.4)) }
                }
                found.withTintColor(UIColor(cgColor: EmberStyle.cg(color)), renderingMode: .alwaysOriginal).draw(in: place)
            }
        })
        .frame(width: size, height: size)
    }
}

/// A small button: a slanted key with its sign, cyan while what it opens is open.
struct EmberIconFace: View {
    let symbol: String
    var lit = false
    var size: CGFloat = 42

    var body: some View {
        EmberPlate(slant: size * 0.15, on: lit).frame(width: size, height: size * 0.94)
            .overlay { EmberIcon(symbol: symbol, size: size * 0.54, color: lit ? EmberStyle.ink : EmberStyle.paper, edged: false) }
            .frame(width: size, height: size)
    }
}
