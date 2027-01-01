import SwiftUI

// What isn't a printed card but stands like one (LookCards.swift), in this world's plates.

/// An ability: its source's art at the head, its name on a plate across it, what it does as the largest thing under it.
struct EmberAbilityCard: View {
    let model: LookAbilityModel

    private var w: CGFloat { model.size.width }
    private var scale: CGFloat { model.text.count < 48 ? 0.135 : model.text.count < 96 ? 0.118 : 0.102 }
    private var picture: CGFloat { model.source == nil ? 0 : model.size.height * 0.36 }

    var body: some View {
        let slant = w * 0.045, shape = EmberPlateShape(slant: slant)
        ZStack(alignment: .top) {
            EmberPlate(slant: slant, line: max(2, w * 0.018), drop: Color(hex: EmberStyle.cyan, opacity: 0.85))
            if let source = model.source {
                TavernArtCrop(card: source, zoneName: "Stack", tagReserve: 0).frame(width: w, height: picture).frame(height: model.size.height, alignment: .top).clipShape(shape.inset(by: 2))
            }
            VStack(spacing: w * 0.045) {
                name.padding(.top, model.source == nil ? w * 0.07 : picture - w * 0.085)
                LookAbilityWords(model: model, scale: scale, color: EmberStyle.text).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center).padding(.horizontal, w * 0.08)
                if let loyalty = model.loyalty { EmberLine(text: loyalty, size: max(22, w * 0.22), fill: .gold, align: .center) }
            }
            .padding(.bottom, w * 0.07)
        }
        .frame(width: w, height: model.size.height)
        // One thing to a light around it: the light must not stand around each letter too.
        .compositingGroup()
    }

    /// On a small card a title's second half goes, before the letters get too small to read.
    private var short: String { w < 170 && model.name.count > 18 ? String(model.name.prefix { $0 != "," }) : model.name }

    private var name: some View {
        HStack(spacing: w * 0.03) {
            if let icon = model.icon { Image(uiImage: icon).resizable().renderingMode(.template).scaledToFit().frame(width: w * 0.1, height: w * 0.1).foregroundStyle(Color(hex: EmberStyle.cyan)) }
            EmberLine(text: short, size: max(14, w * 0.115), edge: 0, align: .center)
        }
        .padding(.horizontal, w * 0.07).frame(width: w * 1.02, height: max(22, w * 0.17))
        .background {
            ZStack {
                EmberPlateShape(slant: w * 0.03).fill(Color(hex: EmberStyle.night)).background { EmberPlateShape(slant: w * 0.03).stroke(Color(hex: EmberStyle.ink), lineWidth: 5) }
                EmberPlateShape(slant: w * 0.03).stroke(model.tint, lineWidth: max(1.6, w * 0.014))
            }
        }
    }
}

/// Our card face down: purple with slanted stripes, a cyan line, and our letter in metal. Strong from 24 points on.
struct EmberCardBack: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height, outer = RoundedRectangle(cornerRadius: w * 0.07, style: .circular)
            outer.fill(EmberStyle.blend([0x43196A, EmberStyle.night], from: .topLeading, to: .bottomTrailing))
                .overlay {
                    Path { path in
                        for step in -5..<9 {
                            let x = CGFloat(step) * w / 4.5
                            path.addLines([CGPoint(x: x, y: 0), CGPoint(x: x + w / 9, y: 0), CGPoint(x: x + w / 9 - w * 0.5, y: h), CGPoint(x: x - w * 0.5, y: h)]); path.closeSubpath()
                        }
                    }
                    .fill(Color(hex: EmberStyle.magenta, opacity: 0.22))
                }
                .overlay { RoundedRectangle(cornerRadius: w * 0.05, style: .circular).inset(by: w * 0.07).stroke(Color(hex: EmberStyle.cyan), lineWidth: max(1, w * 0.028)) }
                .overlay { EmberInk(text: "M", size: (w * 0.62).rounded(), fill: .gold, edge: 0.07).offset(x: -w * 0.02) }
                .frame(width: w, height: h)
                .clipShape(outer)
                .overlay(outer.strokeBorder(Color(hex: EmberStyle.ink), lineWidth: max(0.75, w * 0.02)))
        }
    }
}

/// A picture that opens a page.
struct EmberDoor: View {
    let title: String
    let wide: Bool
    let art: AnyView

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: proxy.size.width - 6, height: proxy.size.height - 7), shape = EmberPlateShape(slant: wide ? 16 : 11)
            ZStack {
                shape.fill(Color(hex: 0x9A2260)).offset(x: 5, y: 6)
                shape.stroke(Color(hex: EmberStyle.ink), lineWidth: 5.5)
                Color(hex: EmberStyle.night).overlay { art }
                    .overlay(LinearGradient(stops: [.init(color: Color(hex: EmberStyle.ink, opacity: 0), location: 0.4), .init(color: Color(hex: EmberStyle.ink, opacity: 0.92), location: 1)], startPoint: .top, endPoint: .bottom)).clipShape(shape)
                shape.stroke(EmberStyle.edge(false), lineWidth: 2.4)
            }
            .overlay { EmberPanelWords(title: title, size: wide ? 34 : 25, room: size.width - 24) }
            .frame(width: size.width, height: size.height)
        }
    }
}

/// A person by their letter, on a small plate of their chair's colour. An empty chair is the edge alone.
struct EmberSeat: View {
    let initial: String?
    let seat: Int
    let size: CGFloat

    var body: some View {
        let slant = size * 0.16, color = [EmberStyle.magenta, EmberStyle.cyan, EmberStyle.gold, 0x9A6BFF] as [UInt32]
        if let initial {
            EmberPlate(slant: slant, edge: Color(hex: color[abs(seat) % 4]), line: max(1.6, size * 0.06)).overlay { EmberInk(text: initial, size: size * 0.66, edge: 0, room: size * 0.66) }
        } else {
            EmberPlateShape(slant: slant).fill(Color(hex: EmberStyle.ink, opacity: 0.5)).overlay { EmberPlateShape(slant: slant).stroke(Color(hex: EmberStyle.lilac, opacity: 0.7), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
        }
    }
}

/// The deck's name on its page.
struct EmberDeckName: View {
    let text: String

    var body: some View {
        GeometryReader { proxy in EmberHeadline(text: text, size: 44, room: proxy.size.width, lean: -2).frame(height: proxy.size.height, alignment: .bottomLeading) }
            .frame(height: 68).accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}
