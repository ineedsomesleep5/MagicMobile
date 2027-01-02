import SwiftUI

extension LookSkin {
    /// Ember's pages: a neon night, white words, gold for what counts, cyan for what is chosen, yellow for the one main action.
    static let ember = LookSkin(
        text: EmberStyle.text, dimming: 0.78,
        gold: Color(hex: EmberStyle.gold), ember: Color(hex: EmberStyle.magenta), seam: Color(hex: EmberStyle.magenta),
        win: Color(hex: EmberStyle.cyan), loss: Color(hex: EmberStyle.rose),
        metal: EmberStyle.blend([0xFFFFFF, 0xFFFFFF, 0x9BE8FF]), pewter: EmberStyle.blend([EmberStyle.pale, 0x7A6AA0]),
        goldFill: EmberStyle.blend([EmberStyle.cyan, EmberStyle.cyan]), onGold: Color(hex: EmberStyle.ink),
        orange: EmberStyle.blend([EmberStyle.cyan, 0x1683E0]), orangeRim: Color(hex: EmberStyle.frost),
        ground: Color(hex: EmberStyle.ink), glassTop: Color(hex: 0x1D1238), glassBottom: Color(hex: EmberStyle.night),
        hairline: EmberStyle.blend([EmberStyle.magenta, 0x7A1C58]),
        // The face is narrow: it stands larger than another, and never under 14 points.
        title: { size, _ in EmberStyle.font(.title, max(14, size * 1.14)) },
        label: { EmberStyle.font(.label, max(14, $0 * 1.12), EmberStyle.weight($1)) })
}
