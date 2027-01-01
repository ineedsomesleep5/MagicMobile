import SwiftUI

// What isn't a printed card but stands like one (LookCards.swift), as a plate of this world.

/// An ability: its source's art in the plate's window, its name on the ribbon, what it does as the largest thing under it.
struct EmberAbilityCard: View {
    let model: LookAbilityModel

    private var w: CGFloat { model.size.width }
    private var scale: CGFloat { model.text.count < 48 ? 0.122 : model.text.count < 96 ? 0.106 : 0.092 }
    private var picture: CGFloat { model.source == nil ? 0 : model.size.height * 0.36 }

    var body: some View {
        let cut = w * 0.09
        ZStack(alignment: .top) {
            EmberPlate(cut: cut, rim: max(2, w * 0.022), metal: EmberStyle.blend([0xD5DDF2, 0x6A7090, 0x2D2F48]), foot: 3)
            if let source = model.source {
                TavernArtCrop(card: source, zoneName: "Stack", tagReserve: 0).frame(width: w * 0.95, height: picture).clipShape(EmberPlateShape(cut: cut * 0.85)).padding(.top, w * 0.025)
            }
            VStack(spacing: w * 0.045) {
                name.padding(.top, model.source == nil ? w * 0.09 : picture - w * 0.085)
                LookAbilityWords(model: model, scale: scale, color: EmberStyle.text).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center).padding(.horizontal, w * 0.07)
                if let loyalty = model.loyalty { EmberLine(text: loyalty, size: max(20, w * 0.2), fill: .number, align: .center) }
            }
            .padding(.bottom, w * 0.07)
        }
        .frame(width: w, height: model.size.height)
    }

    private var name: some View {
        HStack(spacing: w * 0.03) {
            if let icon = model.icon { Image(uiImage: icon).resizable().renderingMode(.template).scaledToFit().frame(width: w * 0.1, height: w * 0.1).foregroundStyle(EmberStyle.warm) }
            EmberLine(text: model.name, size: max(12, w * 0.095), fill: .plain(EmberStyle.name), align: .center)
        }
        .padding(.horizontal, w * 0.07).frame(width: w, height: max(22, w * 0.17))
        .background {
            Rectangle().fill(EmberStyle.blend([0x2E1C2D, 0x180D18])).overlay(alignment: .top) { model.tint.frame(height: max(1.5, w * 0.014)) }.overlay(alignment: .bottom) { model.tint.opacity(0.6).frame(height: max(1.5, w * 0.014)) }
                .padding(.vertical, -1).background(Rectangle().fill(Color(hex: EmberStyle.ink)).padding(.vertical, -2.5)).padding(.horizontal, -w * 0.012)
        }
    }
}

/// Our card face down: a dark plate in brass, cut by the seam of light, with our letter on it. Strong from 24 points on.
struct EmberCardBack: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height, outer = RoundedRectangle(cornerRadius: w * 0.07, style: .circular)
            outer.fill(EmberStyle.blend([0x2C1B33, 0x160C1C]))
                .overlay { RadialGradient(colors: [Color(hex: 0xFF6A1E, opacity: 0.5), Color(hex: 0xFF6A1E, opacity: 0)], center: UnitPoint(x: 0.1, y: 0.5), startRadius: 0, endRadius: w * 0.7) }
                .overlay { RadialGradient(colors: [Color(hex: 0x2BC4FF, opacity: 0.42), Color(hex: 0x2BC4FF, opacity: 0)], center: UnitPoint(x: 0.9, y: 0.5), startRadius: 0, endRadius: w * 0.7) }
                .overlay { Image("ember-seam-1").resizable().frame(width: w * 1.5, height: w * 0.62) }
                .overlay { EmberPlateShape(cut: w * 0.14).inset(by: w * 0.085).stroke(EmberStyle.brassFill, lineWidth: max(1, w * 0.034)) }
                .overlay { EmberInk(text: "M", size: (w * 0.56).rounded(), fill: .number, edge: 0.07) }
            .frame(width: w, height: h)
            .clipShape(outer)
            .overlay(outer.strokeBorder(Color(hex: EmberStyle.ink), lineWidth: max(0.75, w * 0.02)))
        }
    }
}

/// A picture that opens a page: a plate with its name on the ribbon.
struct EmberDoor: View {
    let title: String
    let wide: Bool
    let art: AnyView

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, cut: CGFloat = wide ? 18 : 14, band: CGFloat = wide ? 54 : 44
            ZStack(alignment: .bottom) {
                EmberPlate(cut: cut, rim: 4, metal: EmberStyle.blend([0xFFE3A0, 0xC98A33, 0x5E3410]))
                Color.clear.overlay { art }.clipShape(EmberPlateShape(cut: cut * 0.8)).padding(5)
                EmberRibbon(text: title, size: CGSize(width: size.width + 8, height: band), letters: wide ? 24 : 18).offset(y: -size.height * 0.07)
            }
            .frame(width: size.width, height: size.height)
        }
    }
}

/// A person by their letter, in a small arch of their chair's enamel. An empty chair is the arch alone.
struct EmberSeat: View {
    let initial: String?
    let seat: Int
    let size: CGFloat

    var body: some View {
        let arch = EmberArch()
        if let initial {
            arch.fill(EmberStyle.brassFill).background { arch.stroke(Color(hex: EmberStyle.ink), lineWidth: 3) }
                .overlay { arch.fill(EmberStyle.blend([[0xB52A18, 0x5A120C], [0x1B7A88, 0x0A3540], [0x6B4AA0, 0x2C1B4C], [0x1E7A43, 0x0B3A20]][abs(seat) % 4])).padding(size * 0.1) }
                .overlay { EmberInk(text: initial, size: size * 0.46, edge: 0.08, room: size * 0.66).offset(y: size * 0.04) }
        } else {
            arch.fill(Color(hex: 0x05030A, opacity: 0.45)).overlay { arch.stroke(Color(hex: 0xE0A244, opacity: 0.55), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
        }
    }
}

/// The deck's name on its page, on the plate's ribbon.
struct EmberDeckName: View {
    let text: String

    var body: some View {
        GeometryReader { proxy in EmberRibbon(text: text, size: CGSize(width: min(proxy.size.width, 360), height: 64), letters: 26).frame(width: proxy.size.width) }
            .frame(height: 64).accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}
