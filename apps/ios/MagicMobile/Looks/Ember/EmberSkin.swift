import SwiftUI

extension LookSkin {
    /// Ember's pages: a dark room, cream words, brass for what is chosen, and orange for the one main action.
    static let ember = LookSkin(
        text: EmberStyle.text, dimming: 0.74,
        gold: Color(hex: 0xFFD27A), ember: Color(hex: 0xFF7A2A), seam: Color(hex: 0xFF7A2A),
        win: Color(hex: 0x7CF0A0), loss: Color(hex: 0xFF9A8A),
        metal: EmberStyle.brassFill, pewter: EmberStyle.blend([0xC9D2EC, 0x6A7090]),
        goldFill: EmberStyle.blend([0xFFE9B0, 0xE0A244]), onGold: Color(hex: 0x2A1206),
        orange: EmberStyle.orangeFill, orangeRim: Color(hex: 0xFFE3A0),
        ground: Color(hex: 0x0E0812), glassTop: Color(hex: 0x2C1B33), glassBottom: Color(hex: 0x140B1A),
        hairline: EmberStyle.blend([0xE0A244, 0x7A4517]),
        title: { size, _ in EmberStyle.font(.title, size) },
        label: { EmberStyle.font(.label, $0 * 1.06, EmberStyle.weight($1)) })
}
