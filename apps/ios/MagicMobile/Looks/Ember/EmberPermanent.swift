import SwiftUI
import UIKit

/// A permanent in Ember: one finished picture (`EmberTile`) with its light behind it. The plate stands at once, then the art framed on its
/// head, then the figure that steps out of it, each only when it is ready.
struct EmberPermanent: View {
    let model: LookPermanentModel
    @Environment(\.displayScale) private var scale
    @State private var art: UIImage?

    private var phasedOut: Bool { model.card.isPhasedOut }
    /// A face-down card, a copy's own face: drawn by the shared crop behind the plate's opening.
    private var open: Bool {
        model.card.tokenCopySourceName != nil || model.card.card.faceDown == true || NativeCardArtworkPolicy.showsBack(card: model.card) || !NativeCardArtworkPolicy.permitsLookup(card: model.card)
    }

    @Environment(\.lookGold) private var gold

    var body: some View {
        let face = face
        ZStack {
            if !phasedOut { light }
            // What is done or chosen has a line of its own there.
            if gold.edge, !phasedOut, !model.isLand, [.none, .playable, .ability].contains(model.mark) { EmberGlow(outline: model.commander ? .commander : .tile, size: model.size, kind: .rim(model.size.width < 80 ? 2.25 : 3), color: LookGold.color) }
            if face.open { behindGlass(face) }
            EmberTileFace(face: face, size: model.size, art: art)
            if gold.foil { foil(face) }
        }
        .frame(width: model.size.width, height: model.size.height)
        .overlay { if phasedOut { phasedWord } }
        .rotationEffect(.degrees(model.tapped ? 7 : 0))
        .background {
            if !open {
                NativeCardArtworkView(card: model.card, variant: .board, contentMode: .fill, artOnly: true, settled: { art = $0 }) { _, _ in Color.clear }
                    .frame(width: 1, height: 1).clipped().opacity(0).accessibilityHidden(true)
            }
        }
        .accessibilityHidden(true)
    }

    private var face: EmberTile.Face {
        var face = EmberTile.Face(size: CGSize(width: (model.size.width * 2).rounded() / 2, height: (model.size.height * 2).rounded() / 2), scale: scale)
        face.land = model.isLand
        face.commander = model.commander && !model.isLand
        face.legendary = model.card.card.typeLine.localizedCaseInsensitiveContains("legendary")
        face.name = model.name
        face.tint = model.tint
        face.stats = switch model.stats {
        case .body(let power, let toughness, let hurt)?: .body(power, toughness, hurt)
        case .loyalty(let value)?: .loyalty(value)
        case .defense(let value)?: .defense(value)
        case nil: .none
        }
        face.count = model.count
        face.strip = switch model.seen { case .whole: 0; case .foot(let height): height.rounded(); case .head(let height): -height.rounded() }
        if !model.isLand {
            face.signs = model.keywords.compactMap { icon in
                if icon.iconType.uppercased() == "COMMANDER" { return nil }
                if icon.textBadge != nil { return .init(icon: LookGlyph.asset("person.2.fill", look: .ember) ?? "") }
                return CardImageURL.xmageIconAssetName(for: icon.iconType).map { .init(icon: $0) }
            }
        }
        face.counters = model.counters.map { badge in
            if badge.label == "+1/+1" { return .init(text: "+\(badge.count)", kind: 0) }
            if badge.label == "-1/-1" { return .init(text: "−\(badge.count)", kind: 1) }
            let word = ModernName.counter(badge.name)
            return .init(text: model.size.width < 80 ? "\(badge.count)" : badge.count > 1 ? "\(word) \(badge.count)" : word, kind: 2)
        }
        face.sick = model.sick && !model.isLand
        face.tapped = model.tapped
        face.copy = model.card.tokenCopySourceName != nil
        face.open = open
        return face
    }

    /// The gilded foil runs over the picture in the plate's opening.
    private func foil(_ face: EmberTile.Face) -> some View {
        let window = face.window.rect, unit = model.size.width / 112, shape = RoundedRectangle(cornerRadius: 5 * unit, style: .continuous)
        return LookGilt(outline: shape, model: model, line: false)
            .frame(width: window.width * unit, height: window.height * unit).clipShape(shape)
            .position(x: model.size.width / 2 + (window.midX - 60) * unit, y: model.size.height - (148 - window.midY) * unit)
    }

    /// The card's own face behind the plate's opening.
    private func behindGlass(_ face: EmberTile.Face) -> some View {
        let window = face.window.rect, unit = face.land ? model.size.width / 66 : model.size.width / 112
        let origin = face.land ? CGPoint(x: window.minX * unit, y: model.size.height - (82.5 - window.minY) * unit)
            : CGPoint(x: model.size.width / 2 + (window.minX - 60) * unit, y: model.size.height - (148 - window.minY) * unit)
        return TavernArtCrop(card: model.card, zoneName: model.zoneName, copyTag: false)
            .frame(width: window.width * unit, height: window.height * unit)
            .clipShape(RoundedRectangle(cornerRadius: (face.land ? 6.4 : 5) * unit, style: .continuous))
            .saturation(face.sick ? 0.3 : 1).brightness(face.tapped ? -0.25 : 0)
            .position(x: origin.x + window.width * unit / 2, y: origin.y + window.height * unit / 2)
    }

    private var phasedWord: some View {
        EmberInk(text: String(localized: "Phased out"), size: max(12, model.size.width * 0.15), fill: .plain(0xBFE9FF), room: model.size.width - 2)
    }

    // MARK: Light

    /// What you may do is light alone; what is done or chosen adds a line round the plate.
    @ViewBuilder private var light: some View {
        let signals = LookSignals.current, small = model.size.width < 80
        let light: (color: Color, strength: Double, line: CGFloat)? = switch model.mark {
        case .none: nil
        case .playable: (signals.playable, 0.95, 0)
        case .ability: (signals.ability, 0.85, 0)
        case .payable: (signals.payable, 0.9, 1.5)
        case .selected: (signals.selected, 0.9, 2.5)
        case .target: (signals.target, 0.85, 2.5)
        case .attacking: (signals.attacking, 1, 2.5)
        case .blocking: (signals.blocking, 0.9, 2.5)
        }
        if let light {
            let outline: EmberGlow.Outline = model.isLand ? .land : model.commander ? .commander : .tile
            EmberGlow(outline: outline, size: model.size, kind: .glow(blur: small ? 9 : 14, spread: small ? 2.5 : 4), color: light.color.opacity(light.strength))
            if light.line > 0 { EmberGlow(outline: outline, size: model.size, kind: .rim(small ? light.line : light.line + 0.5), color: light.color) }
        }
    }
}

/// One plate as a picture: what is known of it at once, then with its art, then with the figure that steps out.
struct EmberTileFace: View {
    let face: EmberTile.Face
    let size: CGSize
    /// The card's art, once it is here.
    let art: UIImage?
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var shown: (name: String, image: UIImage)?

    private struct Job: Equatable { let face: EmberTile.Face, art: ObjectIdentifier? }

    var body: some View {
        let hang = EmberTile.Measure(size: face.size).hang
        // A card on its way, or one that changes its size, is the same picture as before until its own is ready.
        let image = EmberPictures.find("tile|" + face.key) ?? (shown?.name == face.name ? shown?.image : nil) ?? (face.open ? nil : EmberPictures.find("last|\(face.name)|\(face.window)"))
        Image(uiImage: image ?? EmberPictures.kept("plate|" + face.key) { EmberTile.paint(face, nil) }).resizable()
            .frame(width: size.width + 2 * hang, height: size.height + 2 * hang)
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false).accessibilityHidden(true)
            .task(id: Job(face: face, art: art.map(ObjectIdentifier.init))) { await draw() }
    }

    private func draw() async {
        guard !face.open, let art, let image = art.cgImage else { return }
        // Only what has a body stands out: everything else is a picture.
        let face = face, key = face.key, name = face.name, picture = FigureCutout.key(image, name: face.name) as String, window = face.window, cut = window == .figure, fine = face.fine
        func paint(_ figure: EmberFigure, last: Bool, animated: Bool) async {
            guard let made = await EmberPainter.shared.paint(face, figure, key: "\(key)|\(picture)|\(figure.figure != nil)"), !Task.isCancelled else { return }
            if last { EmberPictures.keep(made, "tile|" + face.key); EmberPictures.keep(made, "last|\(name)|\(window)") }
            withAnimation(animated && !reduceMotion ? .easeOut(duration: 0.25) : nil) { shown = (name, made) }
        }
        if let kept = EmberFigure.kept(picture, window: window, cut: cut, fine: fine) { await paint(kept, last: true, animated: false); return }
        if let framed = await EmberFigure.of(art, picture: picture, window: window, cut: false, fine: fine) { await paint(framed, last: !cut, animated: false) }
        guard cut, !Task.isCancelled, let figure = await EmberFigure.of(art, picture: picture, window: window, cut: true, fine: fine) else { return }
        await paint(figure, last: true, animated: figure.figure != nil)
    }
}
