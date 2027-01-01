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
    var choice = CardArtSelection.active
    /// A picture shipped with the app, on a page without a commander.
    var shipped: ArenaHomeArt?
    /// Room for what lies on the art's foot: night rises behind it.
    var foot: CGFloat = 0
    /// Shows that a touch changes it.
    var swap = false
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var shown: Picture?

    struct Picture { let name: String, art: UIImage, figure: HeroFigure?; var choice = CardArtSelection.active }
    /// Drawn last, so Home stands complete the moment you come back to it.
    @MainActor static var last: Picture?

    static func height(_ width: CGFloat) -> CGFloat { width * ratio }
    /// The art's window and the name's panel.
    static func window(_ width: CGFloat) -> CGRect { CGRect(x: width * 0.141, y: height(width) * 0.11, width: width * 0.717, height: height(width) * 0.733) }
    static func panel(_ width: CGFloat) -> CGRect { CGRect(x: width * 0.145, y: height(width) * 0.86, width: width * 0.71, height: height(width) * 0.076) }

    private var picture: Picture? { [shown, Self.last].compactMap { $0 }.first { $0.name == name && $0.choice == choice } }
    /// A card with the player's own picture shows all of it: its art box may hold nothing but lettering.
    private var own: Bool { card?.card.isToken != true && name.map { CustomCardArt.shared.revision(forName: $0) != nil } == true }

    var body: some View {
        let height = Self.height(width), window = Self.window(width)
        ZStack(alignment: .topLeading) {
            Color(hex: ArcanaStyle.night).frame(width: window.width + 4, height: window.height + 4).offset(x: window.minX - 2, y: window.minY - 2)
            if let shipped {
                ArenaFocusedArt(art: shipped).frame(width: window.width, height: window.height).clipped().offset(x: window.minX, y: window.minY)
            } else if name == nil {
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
            // The art never waits for its figure: finding one takes a phone a second or two the first time after a start.
            await Patience.show({ await HeroFigure.of(art, name: name) }) { figure in
                let picture = Picture(name: name, art: art, figure: figure, choice: choice)
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { shown = picture }
                if card == nil, figure != nil { Self.last = picture }
            }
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
        if own {
            let tall = max(window.height, window.width / ratio)
            return CGRect(x: (window.width - tall * ratio) / 2, y: 0, width: tall * ratio, height: tall)
        }
        return FigureFit.cover(ratio, window: window.size, head: picture.figure?.head ?? ArtFocus.head(picture.art))
    }

    /// The art fills the window, its figure in the middle as far as the picture allows; nothing of it leaves the window.
    private func art(_ image: UIImage, _ picture: Picture, _ window: CGRect) -> some View {
        let place = place(picture, window)
        return Image(uiImage: image).resizable().interpolation(.high).frame(width: place.width, height: place.height).offset(x: place.minX, y: place.minY)
            .frame(width: window.width, height: window.height, alignment: .topLeading).clipped()
            .offset(x: window.minX, y: window.minY)
    }

    @ViewBuilder private func loader(_ name: String) -> some View {
        // The app's one route to a card's picture, the player's own choice included; this card draws it itself.
        if let card {
            NativeCardArtworkView(card: card, variant: .inspection, contentMode: .fill, artOnly: !own, settled: { arrived = $0 }) { _, _ in Color.clear }
        } else {
            NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fill, artOnly: !own, art: choice, settled: { arrived = $0 }) { _, _ in Color.clear }
        }
    }

    /// How a name stands on its panel: on the painted one; on a taller one of its own, over two lines; or, the longest, on a banner across
    /// the whole card in the narrow face. No name is cut.
    private enum Banner { case one, two, whole }

    /// How much of the window's foot a taller panel hides.
    static func covered(_ title: String, width: CGFloat, swap: Bool) -> CGFloat {
        let banner = banner(title, width: width, swap: swap)
        return banner == .one ? 0 : max(0, window(width).maxY - (panel(width).maxY - tall(banner)))
    }
    private static func tall(_ banner: Banner) -> CGFloat { banner == .whole ? 54 : 40 }
    private static func type(_ width: CGFloat) -> (large: CGFloat, small: CGFloat) {
        let large = min(24, max(14, panel(width).height * 0.68))
        return (large, max(13, large * 0.72))
    }

    private static func banner(_ title: String, width: CGFloat, swap: Bool) -> Banner {
        let room = panel(width).width - (swap ? 32 : 12)
        if ArcanaArt.width(title, .title, type(width).small) <= room { return .one }
        let longest = title.split(separator: " ").map { ArcanaArt.width(String($0), .word, 13) }.max() ?? 0
        let wide = room + (swap ? min(20, width - 8 - panel(width).width) : 0)
        return longest <= wide && ArcanaArt.width(title, .word, 14) <= wide * 1.7 ? .two : .whole
    }

    private var words: some View {
        let panel = Self.panel(width), banner = Self.banner(title, width: width, swap: swap), (large, small) = Self.type(width)
        let height = banner == .one ? panel.height : Self.tall(banner), wide = banner == .whole ? width - 8 : banner == .two && swap ? min(width - 8, panel.width + 20) : panel.width
        return HStack(spacing: 5) {
            Group {
                switch banner {
                case .one: ArcanaStyle.words(title, .title, large).lineLimit(1).minimumScaleFactor(small / large).accessibilityLabel(title)
                case .two: ArcanaStyle.words(title, .word, 14).lineLimit(2).minimumScaleFactor(13 / 14)
                case .whole: Text(ArcanaStyle.curly(title)).font(ArcanaStyle.font(.name, width > 180 ? 18 : 14)).lineLimit(3).minimumScaleFactor(0.72)
                }
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            if swap { ArcanaIcon(symbol: "swap", size: 16) }
        }
        .foregroundStyle(ArcanaStyle.inkColor)
        .padding(.leading, 6).padding(.trailing, 5)
        .frame(width: wide, height: height)
        .background { if banner != .one { Color(hex: 0xFDF6E9).border(Color(hex: 0xC79A3A), width: 1.25) } }
        .offset(x: panel.midX - wide / 2, y: panel.maxY - height)
    }
}
