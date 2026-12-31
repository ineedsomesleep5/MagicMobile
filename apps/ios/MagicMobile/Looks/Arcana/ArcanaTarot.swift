import SwiftUI
import UIKit

/// The large tarot card: a commander under a gold arch among lilies, a name on its panel. The figure may step in front of the arch.
/// Drawn at 260 by 391.7; everything is a share of its width.
struct ArcanaTarot: View {
    static let ratio: CGFloat = 391.7 / 260

    let name: String?
    var card: ZoneCard?
    let title: String
    let width: CGFloat
    /// Room for what lies on the art's foot: night rises behind it.
    var foot: CGFloat = 0
    /// Shows that a touch changes it.
    var swap = false
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var shown: Picture?

    struct Picture { let name: String, art: UIImage, figure: HeroFigure? }
    /// Drawn last, so Home stands complete the moment you come back to it.
    @MainActor static var last: Picture?

    static func height(_ width: CGFloat) -> CGFloat { width * ratio }
    /// The art's window and the name's panel.
    static func window(_ width: CGFloat) -> CGRect { CGRect(x: width * 0.141, y: height(width) * 0.11, width: width * 0.717, height: height(width) * 0.733) }
    static func panel(_ width: CGFloat) -> CGRect { CGRect(x: width * 0.145, y: height(width) * 0.86, width: width * 0.71, height: height(width) * 0.076) }

    private var picture: Picture? { [shown, Self.last].compactMap { $0 }.first { $0.name == name } }
    /// A card with the player's own picture shows all of it: its art box may hold nothing but lettering.
    private var own: Bool { card?.card.isToken != true && name.map { CustomCardArt.shared.revision(forName: $0) != nil } == true }

    var body: some View {
        let height = Self.height(width), window = Self.window(width)
        ZStack(alignment: .topLeading) {
            Color(hex: ArcanaStyle.night).frame(width: window.width + 4, height: window.height + 4).offset(x: window.minX - 2, y: window.minY - 2)
            if name == nil {
                ArcanaEmblem(kind: .sun, size: width * 0.3).frame(width: window.width, height: window.height).offset(x: window.minX, y: window.minY)
            } else if let picture {
                art(picture.art, picture, window).transition(.opacity)
            }
            if foot > 0 {
                LinearGradient(stops: [.init(color: Color(hex: ArcanaStyle.night, opacity: 0), location: 0), .init(color: Color(hex: ArcanaStyle.night, opacity: 0.8), location: 0.5), .init(color: Color(hex: ArcanaStyle.night, opacity: 0.94), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(width: window.width, height: foot * 1.7).offset(x: window.minX, y: window.maxY - foot * 1.7)
            }
            Image("arcana-tarot").resizable().interpolation(.high).frame(width: width, height: height)
            if let picture, let figure = picture.figure?.figure, stepsOut(picture, window) {
                art(figure, picture, window)
                    .mask(alignment: .topLeading) {
                        LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 0.7)], startPoint: .top, endPoint: .bottom).frame(width: window.width, height: window.height).offset(x: window.minX, y: window.minY)
                    }
                    .transition(.opacity)
            }
            words
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .background { RoundedRectangle(cornerRadius: 9).fill(Color(hex: ArcanaStyle.night)).shadow(color: ArcanaStyle.inkColor.opacity(0.45), radius: 11, y: 11) }
        .background { if let name { loader(name).frame(width: 1, height: 1).clipped().opacity(0).id(name) } }
        .task(id: arrived.map(ObjectIdentifier.init)) {
            guard let art = arrived, let name else { return }
            let figure = await HeroFigure.of(art, name: name)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { shown = Picture(name: name, art: art, figure: figure) }
            if card == nil { Self.last = Picture(name: name, art: art, figure: figure) }
        }
    }

    /// The figure may stand in front of the arch only where it ends by itself: one that runs out of the window beside the arch would
    /// show the picture's straight edge on the frame.
    private func stepsOut(_ picture: Picture, _ window: CGRect) -> Bool {
        guard !own, let mask = picture.figure?.mask, mask.width > 1, mask.height > 1 else { return false }
        let place = place(picture, window), columns = [-place.minX, window.width - place.minX].map { min(mask.width - 1, max(0, Int($0 / place.width * CGFloat(mask.width)))) }
        let rows = 0..<max(1, Int(window.height * 0.26 / place.height * CGFloat(mask.height)))
        return !columns.contains { column in rows.contains { mask[column, $0] } }
    }

    private func place(_ picture: Picture, _ window: CGRect) -> CGRect {
        let ratio = picture.art.size.height > 0 ? picture.art.size.width / picture.art.size.height : 1.37
        let tall = max(window.height, window.width / ratio), wide = tall * ratio
        return CGRect(x: own ? (window.width - wide) / 2 : min(0, max(window.width - wide, window.width / 2 - wide * (picture.figure?.focus ?? 0.5))), y: 0, width: wide, height: tall)
    }

    /// The art fills the window, its figure in the middle as far as the picture allows; nothing of it leaves the window.
    private func art(_ image: UIImage, _ picture: Picture, _ window: CGRect) -> some View {
        let place = place(picture, window)
        return Image(uiImage: image).resizable().interpolation(.high).frame(width: place.width, height: place.height).offset(x: place.minX)
            .frame(width: window.width, height: window.height, alignment: .topLeading).clipped()
            .offset(x: window.minX, y: window.minY)
    }

    @ViewBuilder private func loader(_ name: String) -> some View {
        // The app's one route to a card's picture, the player's own choice included; this card draws it itself.
        if let card {
            NativeCardArtworkView(card: card, variant: .inspection, contentMode: .fill, artOnly: !own, settled: { arrived = $0 }) { _, _ in Color.clear }
        } else {
            NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fill, artOnly: !own, settled: { arrived = $0 }) { _, _ in Color.clear }
        }
    }

    /// A long name gets a taller panel of its own over the painted one, which hides this much of the window's foot.
    static func covered(_ title: String, width: CGFloat, swap: Bool) -> CGFloat {
        words(title, width: width, swap: swap).two ? max(0, window(width).maxY - (panel(width).maxY - tall)) : 0
    }
    private static let tall: CGFloat = 40
    private static func words(_ title: String, width: CGFloat, swap: Bool) -> (type: CGFloat, small: CGFloat, two: Bool) {
        let panel = panel(width), type = min(24, max(14, panel.height * 0.68)), small = max(13, type * 0.72)
        return (type, small, ArcanaArt.width(title, .title, small) > panel.width - (swap ? 30 : 12))
    }

    private var words: some View {
        let panel = Self.panel(width), (type, small, two) = Self.words(title, width: width, swap: swap), height = two ? Self.tall : panel.height
        return HStack(spacing: 5) {
            Group {
                if two { Text(title).font(ArcanaStyle.font(.word, 14)).lineLimit(2).minimumScaleFactor(13 / 14).multilineTextAlignment(.center) } else {
                    ArcanaStyle.words(title, .title, type).lineLimit(1).minimumScaleFactor(small / type).accessibilityLabel(title)
                }
            }
            .frame(maxWidth: .infinity)
            if swap { ArcanaIcon(symbol: "swap", size: 16) }
        }
        .foregroundStyle(ArcanaStyle.inkColor)
        .padding(.leading, 6).padding(.trailing, 5)
        .frame(width: panel.width, height: height)
        .background { if two { Color(hex: 0xFDF6E9).border(Color(hex: 0xC79A3A), width: 1.25) } }
        .offset(x: panel.minX, y: panel.maxY - height)
    }
}
