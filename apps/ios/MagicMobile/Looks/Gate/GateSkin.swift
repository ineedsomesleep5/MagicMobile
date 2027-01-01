import SwiftUI

extension LookSkin {
    /// The Gate's pages: dark blue words on pale stone. Gold light can't be read there, so the accent is the bronze that outlines it.
    static let gate = LookSkin(
        text: GateStyle.ink, dimming: 0.8,
        gold: GateStyle.goldLine, ember: Color(hex: 0xFFC14A), seam: Color(hex: 0xFFC14A),
        win: GateStyle.goldLine, loss: Color(hex: 0xA3261B),
        metal: LinearGradient(colors: [Color(hex: 0x8A4B00), Color(hex: 0x6E3F07)], startPoint: .top, endPoint: .bottom),
        pewter: LinearGradient(colors: [Color(hex: 0x655C4A), Color(hex: 0x4C4232)], startPoint: .top, endPoint: .bottom),
        goldFill: GateStyle.goldFace, onGold: GateStyle.ink,
        orange: GateStyle.goldFace, orangeRim: Color(hex: 0x8A5410),
        ground: GateStyle.wall, glassTop: Color(hex: 0xF3E9DC), glassBottom: Color(hex: 0xEBDECE),
        hairline: LinearGradient(colors: [GateStyle.stoneSide.opacity(0.65), GateStyle.stoneSide.opacity(0.5)], startPoint: .top, endPoint: .bottom),
        light: true,
        title: { size, _ in GateStyle.font(.title, size: size) },
        label: { GateStyle.labelFont($1, size: $0) })
}

extension GateStyle {
    static let wall = Color(hex: 0xEADCCB)
    /// The foot of the page, in one colour until its picture stands there.
    static let foot = Color(hex: 0x2F4A86), footInk = Color(hex: 0xD5E0F4), footOpen = Color(hex: 0xFFCF6E)
    static let night = Color(hex: 0x081022)

    static func labelFont(_ weight: Font.Weight, size: CGFloat) -> Font {
        switch weight {
        case .heavy, .black: font(.number, size: size)
        case .bold: font(.label, size: size)
        default: font(.text, size: size)
        }
    }
}

// MARK: Behind every page

/// The wall every page hangs on. The sky and the lintel above it belong to the header, the blue foot to the tab bar. Home's scene is
/// drawn by Home itself, which knows where its gate must stand; here is only the night it ends in.
struct GateGround: View {
    let page: LookPage

    /// Morning light on the wall.
    private var hall: some View { GateStyle.wall.overlay { Image("gate-hall").resizable().interpolation(.high) } }

    /// The same wall after sunset, for a sheet over the table.
    private var night: some View {
        LinearGradient(colors: [Color(hex: 0x1C3361), Color(hex: 0x0F1C38)], startPoint: .top, endPoint: .bottom)
            .overlay { Image("gate-hall").resizable().saturation(0).blendMode(.softLight).opacity(0.5) }
    }

    var body: some View {
        switch page {
        case .home:
            GeometryReader { proxy in
                // Upright the painting ends in the night under the stairs; the phone on its side has no painting, and its words are dark.
                let sky: [Gradient.Stop] = proxy.size.width > proxy.size.height
                    ? [.init(color: Color(hex: 0x8FB4E4), location: 0), .init(color: Color(hex: 0xCBD8EE), location: 0.34), .init(color: Color(hex: 0xF4EADB), location: 0.72), .init(color: Color(hex: 0xEBDCC4), location: 1)]
                    : [.init(color: Color(hex: 0x7FA9DE), location: 0), .init(color: Color(hex: 0xC4CFE6), location: 0.4), .init(color: GateStyle.night, location: 0.75)]
                LinearGradient(stops: sky, startPoint: .top, endPoint: .bottom)
            }
        case .decks:
            // The arcade's arches are the picture here.
            GateStyle.wall.overlay { Image("gate-wall").resizable() }
        case .tables, .ranked, .profile, .settings, .play, .draft, .room, .sheet, .choice:
            if LookSkin.night { night } else { hall }
        }
    }
}
