import SwiftUI
import UIKit

extension LookSkin {
    /// Tavern's pages: warm parchment words on dark oak, firelight gold for what matters, one ember call to action.
    static let tavern = LookSkin(
        text: InnStyle.ink, dimming: 0.76,
        gold: Color(hex: 0xFFDC92), ember: Color(hex: 0xFF7A2E), seam: Color(hex: 0xFF7A2E),
        win: Color(hex: 0x8FF0B4), loss: Color(hex: 0xFF9A8A),
        metal: InnStyle.brass,
        pewter: LinearGradient(colors: [Color(hex: 0xE4DCCB), Color(hex: 0x9C9284)], startPoint: .top, endPoint: .bottom),
        goldFill: InnStyle.brass, onGold: Color(hex: 0x3A1608),
        orange: LinearGradient(stops: [.init(color: Color(hex: 0xF0662A), location: 0), .init(color: Color(hex: 0xD8420F), location: 0.5), .init(color: Color(hex: 0xBC2D06), location: 1)],
                               startPoint: .top, endPoint: .bottom),
        orangeRim: Color(hex: 0xFFE2A8, opacity: 0.8),
        ground: Color(hex: 0x150906), glassTop: Color(hex: 0x34170F), glassBottom: Color(hex: 0x1D0C07),
        hairline: LinearGradient(colors: [Color(hex: 0xE2A94C, opacity: 0.5), Color(hex: 0xE2A94C, opacity: 0.24)], startPoint: .top, endPoint: .bottom),
        title: { size, _ in InnStyle.font(.title, size) },
        label: { InnStyle.label($0, $1) })
}

extension InnStyle {
    static let night = Color(hex: 0x0D0504), picked = Color(hex: 0xFFD08A), emberLine = Color(hex: 0xFF7A2E)

    private static let fire = LinearGradient(stops: [.init(color: Color(hex: 0xF0662A), location: 0), .init(color: Color(hex: 0xD8420F), location: 0.5),
                                                     .init(color: Color(hex: 0xBC2D06), location: 1)], startPoint: .top, endPoint: .bottom)
    /// Small words need the deeper fire to read.
    private static let deepFire = LinearGradient(stops: [.init(color: Color(hex: 0xD9501A), location: 0), .init(color: Color(hex: 0xC63A0C), location: 0.5),
                                                         .init(color: Color(hex: 0xA82805), location: 1)], startPoint: .top, endPoint: .bottom)
    static func fire(large: Bool) -> LinearGradient { large ? fire : deepFire }
    static let fireOff = LinearGradient(colors: [Color(hex: 0x5A3324), Color(hex: 0x3C1D12)], startPoint: .top, endPoint: .bottom)

    /// Rows, captions and body text. Alegreya Sans once it ships, else the system's own.
    static func label(_ size: CGFloat, _ weight: Font.Weight) -> Font {
        let cut = switch weight {
        case .ultraLight, .thin, .light, .regular, .medium: "AlegreyaSans-Medium"
        case .semibold, .bold: "AlegreyaSans-Bold"
        default: "AlegreyaSans-ExtraBold"
        }
        // Alegreya's letters are small for their size.
        if labelsShip { return .custom(cut, fixedSize: size * 1.1) }
        return .system(size: size, weight: weight)
    }
    private static let labelsShip = UIFont(name: "AlegreyaSans-Bold", size: 12) != nil
}

/// Words that stand straight on wood.
extension View {
    func innOnWood() -> some View { shadow(color: Color(hex: 0x0A0402, opacity: 0.95), radius: 1.5, y: 1) }
}
