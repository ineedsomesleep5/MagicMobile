import SwiftUI
import UIKit

extension LookSkin {
    /// Observatory's pages: a night sky over blue lacquer, engraved brass, one lamp of a button. Gold words are what is chosen or yours.
    static let observatory = LookSkin(
        text: ObservatoryStyle.title, dimming: 0.78,
        gold: Color(hex: 0xFFE2A0), ember: Color(hex: 0xFFD080), seam: Color(hex: 0xFFD98A),
        win: Color(hex: 0xFFE3A3), loss: Color(hex: 0xFFA595),
        metal: LinearGradient(colors: [Color(hex: 0xFFF6DC), Color(hex: 0xFFD98A), Color(hex: 0xB98F52)], startPoint: .top, endPoint: .bottom),
        pewter: LinearGradient(colors: [Color(hex: 0xD3DCF8), Color(hex: 0x8D9ACB)], startPoint: .top, endPoint: .bottom),
        goldFill: LinearGradient(colors: [Color(hex: 0xFFF0C8), Color(hex: 0xF6BF62)], startPoint: .top, endPoint: .bottom),
        onGold: Color(hex: 0x131A45),
        orange: ObservatoryStyle.lamp, orangeRim: Color(hex: 0xFFF6DC, opacity: 0.8),
        ground: ObservatoryStyle.page, glassTop: Color(hex: 0x142353), glassBottom: Color(hex: 0x0B1436),
        hairline: LinearGradient(colors: [ObservatoryStyle.brass.opacity(0.6), ObservatoryStyle.brass.opacity(0.35)], startPoint: .top, endPoint: .bottom),
        title: { ObservatoryStyle.titleFont($0, $1) },
        label: { ObservatoryStyle.label($0, $1) })
}

extension ObservatoryStyle {
    /// The foot of every page.
    static let page = Color(hex: 0x070D28)
    /// A picked word and the open page; words not picked.
    static let lit = Color(hex: 0xFFE2A0), rest = Color(hex: 0xC3CDF0), closed = Color(hex: 0xAEB9EA)
    static let wire = Color(hex: 0xB98F52), casing = Color(hex: 0x3A2A12), wireLit = Color(hex: 0xFFD98A)
    static let shade = Color(hex: 0x030618)

    /// Larger Text on a page: words grow by up to a fifth, which every page has room for. The board's own sizes stay.
    private static var larger: CGFloat {
        min(1.2, max(1, UIFontMetrics(forTextStyle: .body).scaledValue(for: 17, compatibleWith: .current) / 17))
    }

    /// Marcellus has one weight, so a page's bold and plain titles are the same letters. The stand-in gets a little more weight.
    static func titleFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        titleShips ? font(.title, size: size * 1.06 * larger) : .system(size: size, weight: [.semibold, .bold, .heavy, .black].contains(weight) ? .medium : .regular, design: .serif)
    }
    private static let titleShips = !UIFont.fontNames(forFamilyName: "Marcellus").isEmpty

    /// Rows, captions and body. Alegreya Sans is drawn small for its size and has no semibold.
    static func label(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        labelShips ? Font(shippedLabel(size, weight) as CTFont) : .system(size: size, weight: weight)
    }

    private static func shippedLabel(_ size: CGFloat, _ weight: Font.Weight) -> UIFont {
        let heavy: UIFont.Weight = switch weight {
        case .black: .black
        case .heavy, .bold: .heavy
        case .semibold: .bold
        default: .medium
        }
        // Its own figures hang below the line; pages want them to stand on it.
        let lining: [UIFontDescriptor.FeatureKey: Int] = [.type: kNumberCaseType, .selector: kUpperCaseNumbersSelector]
        let descriptor = UIFontDescriptor(fontAttributes: [.family: "Alegreya Sans", .traits: [UIFontDescriptor.TraitKey.weight: heavy], .featureSettings: [lining]])
        return UIFont(descriptor: descriptor, size: size * 1.08 * larger)
    }

    /// A bold name for a narrow place: no word of it breaks in the middle. Its longest word sets the size; a very long one takes the
    /// narrow letters of the board's names, down to 11 points, and one that is still too wide ends in an ellipsis.
    static func fitted(_ name: String, size: CGFloat, width: CGFloat) -> (text: String, font: Font, size: CGFloat) {
        let words = name.split(separator: " ").map(String.init), room = width - 1
        func fits(_ word: String, _ font: UIFont) -> Bool { ceil(NSAttributedString(string: word, attributes: [.font: font]).size().width) <= room }
        for step in stride(from: size, through: min(size, 12.5), by: -0.5) {
            let font = labelShips ? shippedLabel(step, .bold) : UIFont.systemFont(ofSize: step, weight: .bold)
            if words.allSatisfy({ fits($0, font) }) { return (name, label(step, .bold), step) }
        }
        var fit = min(size, 13)
        while fit > 11, !words.allSatisfy({ fits($0, uiFont(.name, size: fit)) }) { fit -= 0.5 }
        let narrow = uiFont(.name, size: fit)
        let whole = words.map { word in
            guard !fits(word, narrow) else { return word }
            var cut = word
            while !cut.isEmpty, !fits(cut + "…", narrow) { cut.removeLast() }
            return cut + "…"
        }
        return (whole.joined(separator: " "), font(.name, size: fit), fit)
    }
    private static let labelShips = !UIFont.fontNames(forFamilyName: "Alegreya Sans").isEmpty
}

/// What stands behind a page: the observatory's dome over the menu's pages, plain lacquer under sheets and choices.
struct ObservatoryGround: View {
    let page: LookPage

    var body: some View {
        switch page {
        case .home:
            // Upright, Home hangs its own scene over this; on its side it stands under the same sky as the other pages.
            GeometryReader { proxy in
                ObservatoryStyle.page
                    .overlay(alignment: .top) {
                        if proxy.size.width > proxy.size.height { Image("observatory-sky").resizable().frame(width: proxy.size.width, height: proxy.size.width * 844 / 390) }
                    }
                    .clipped()
            }
        case .decks, .play, .tables, .ranked, .profile, .settings:
            GeometryReader { proxy in
                ObservatoryStyle.page
                    .overlay(alignment: .top) {
                        Image("observatory-sky").resizable().frame(width: proxy.size.width, height: max(proxy.size.height, proxy.size.width * 844 / 390))
                    }
                    .clipped()
            }
        case .draft, .room:
            GeometryReader { proxy in
                let wide = max(proxy.size.width, proxy.size.height * 0.5)
                ZStack(alignment: .top) {
                    LinearGradient(stops: [.init(color: Color(hex: 0x0A1540), location: 0), .init(color: Color(hex: 0x16295C), location: 0.45), .init(color: ObservatoryStyle.page, location: 1)], startPoint: .top, endPoint: .bottom)
                    Image("observatory-sky").resizable().frame(width: proxy.size.width, height: max(proxy.size.height, proxy.size.width * 844 / 390))
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.2), .init(color: .clear, location: 0.46)], startPoint: .top, endPoint: .bottom))
                    Image("observatory-chart").resizable().frame(width: wide, height: wide * 1.5).opacity(0.13)
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0.1), .init(color: .black, location: 0.5)], startPoint: .top, endPoint: .bottom))
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top).clipped()
            }
        case .sheet, .choice:
            LinearGradient(stops: [.init(color: Color(hex: 0x142353), location: 0), .init(color: Color(hex: 0x0C163F), location: 0.46), .init(color: ObservatoryStyle.page, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .overlay {
                    if page == .sheet {
                        GeometryReader { proxy in
                            let wide = max(proxy.size.width, proxy.size.height * 0.67)
                            Image("observatory-chart").resizable().frame(width: wide, height: wide * 1.5).opacity(0.1).frame(width: proxy.size.width, height: proxy.size.height).clipped()
                        }
                    }
                }
        }
    }
}
