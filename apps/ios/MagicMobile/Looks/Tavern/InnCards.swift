import SwiftUI

// An ability where a card would stand, the back of a card, a picture that opens a page, a person, a deck's big name, in this world
// (LookCards.swift).

// MARK: An ability

/// A leather tag on a brass eyelet, never a card: its source burnt into the head, what it does large across the hide.
struct InnAbilityCard: View {
    let model: LookAbilityModel

    private var w: CGFloat { model.size.width }
    private var h: CGFloat { model.size.height }
    /// Few words stand large, many still fit.
    private var scale: CGFloat {
        let count = model.text.count, size: CGFloat = count < 14 ? 0.16 : count < 40 ? (model.source == nil ? 0.135 : 0.122) : count < 80 ? 0.102 : count < 150 ? 0.088 : 0.078
        return max(size, 12.5 / w)
    }

    private var tag: InnTagShape { InnTagShape(cut: w * 0.15) }
    private var head: CGFloat { model.source == nil ? w * 0.18 : h * 0.43 }

    var body: some View {
        ZStack(alignment: .top) {
            hide
            if let source = model.source {
                // Under the eyelet, so no face has a hole in it.
                TavernArtCrop(card: source, zoneName: "Stack", tagReserve: 0).frame(width: w, height: head - w * 0.1).clipped()
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    .padding(.top, w * 0.1)
            }
            words
        }
        .frame(width: w, height: h).clipShape(tag)
        .overlay { edges }
        .overlay(alignment: .top) { eyelet.padding(.top, w * 0.045) }
        .overlay(alignment: .bottomTrailing) { if let loyalty = model.loyalty { plaque(loyalty) } }
        .background { tag.fill(.black.opacity(0.55)).offset(y: w * 0.025).blur(radius: w * 0.03) }
    }

    private var hide: some View {
        let light: [Gradient.Stop] = [.init(color: Color(hex: 0xFFB870, opacity: 0.12), location: 0), .init(color: InnStyle.night.opacity(0.34), location: 0.45), .init(color: InnStyle.night.opacity(0.6), location: 1)]
        return InnHide(color: Color(hex: 0x6E3C26)).overlay { LinearGradient(stops: light, startPoint: .topLeading, endPoint: .bottomTrailing) }
    }

    private var words: some View {
        let foot = w * (model.loyalty == nil ? 0.09 : 0.2), top = model.source == nil ? head : head - w * 0.17
        return VStack(alignment: .leading, spacing: w * 0.025) {
            Text(model.name).font(InnStyle.font(.title, max(12, w * 0.092))).foregroundStyle(InnStyle.gilt).lineLimit(model.source == nil ? 1 : 2).minimumScaleFactor(0.7).lineSpacing(-3)
                .shadow(color: .black, radius: 1, y: 1).shadow(color: .black.opacity(0.8), radius: 4)
                .frame(maxWidth: .infinity, minHeight: w * 0.13, alignment: .bottomLeading)
            if model.source == nil { Spacer(minLength: 0) }
            LookAbilityWords(model: model, scale: scale, color: Color(hex: 0xFFEFD2)).shadow(color: .black.opacity(0.8), radius: 1, y: 1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, w * 0.095).padding(.bottom, foot).padding(.top, top)
    }

    /// Stitched in the colour of the card it comes from, its rim rolled.
    private var edges: some View {
        let stitched = tag.inset(by: w * 0.042)
        return ZStack {
            stitched.stroke(.black.opacity(0.5), style: seam).offset(y: 1)
            stitched.stroke(model.tint, style: seam)
            tag.strokeBorder(LinearGradient(colors: [Color(hex: 0xB87A50), Color(hex: 0x4A2415)], startPoint: .top, endPoint: .bottom), lineWidth: max(1.5, w * 0.014))
            tag.strokeBorder(InnStyle.outline, lineWidth: 0.75)
        }
    }

    private var seam: StrokeStyle { StrokeStyle(lineWidth: max(1.2, w * 0.011), lineCap: .round, dash: [max(3.4, w * 0.03), max(3, w * 0.025)]) }

    private var eyelet: some View {
        Circle().fill(InnStyle.night).overlay(Circle().stroke(InnStyle.brass, lineWidth: w * 0.03)).overlay(Circle().inset(by: -w * 0.016).stroke(.black.opacity(0.6), lineWidth: 0.75))
            .frame(width: w * 0.07, height: w * 0.07).padding(w * 0.02)
    }

    private func plaque(_ text: String) -> some View {
        Text(text).font(InnStyle.font(.title, max(13, w * 0.125))).foregroundStyle(Color(hex: 0x3A160A)).lineLimit(1).fixedSize()
            .padding(.horizontal, w * 0.055).padding(.vertical, w * 0.012)
            .background { InnChip(on: true) }.padding(w * 0.075)
    }
}

/// A luggage tag: the two upper corners cut off.
struct InnTagShape: InsettableShape {
    let cut: CGFloat
    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> InnTagShape { InnTagShape(cut: cut, inset: inset + amount) }

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: inset, dy: inset), cut = max(0, cut - inset * 0.586), round = max(1, self.cut * 0.45 - inset)
        let corners = [CGPoint(x: box.minX + cut, y: box.minY), CGPoint(x: box.maxX - cut, y: box.minY), CGPoint(x: box.maxX, y: box.minY + cut),
                       CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.minX, y: box.minY + cut)]
        return Path { path in
            path.move(to: CGPoint(x: box.midX, y: box.minY))
            for at in 1...6 { path.addArc(tangent1End: corners[at % 6], tangent2End: corners[(at + 1) % 6], radius: round) }
            path.closeSubpath()
        }
    }
}

// MARK: The back of a card

/// Oxblood leather, stitched, with the inn's oak leaf cast in brass.
struct InnCardBack: View {
    var body: some View {
        GeometryReader { proxy in
            let shape = RoundedRectangle(cornerRadius: proxy.size.width * 0.06, style: .continuous)
            Image("inn-sleeve").resizable().interpolation(.high).clipShape(shape)
                .overlay { shape.strokeBorder(InnStyle.outline, lineWidth: max(0.5, proxy.size.width * 0.008)) }
        }
    }
}

// MARK: A picture that opens a page

/// A way through: the picture stands in an oak doorway, its name cut into the sill.
struct InnDoor: View {
    let title: String
    let wide: Bool
    let art: AnyView

    var body: some View {
        let round: CGFloat = wide ? 34 : 24, post: CGFloat = wide ? 9 : 7
        let arch = UnevenRoundedRectangle(topLeadingRadius: round, bottomLeadingRadius: 5, bottomTrailingRadius: 5, topTrailingRadius: round, style: .continuous)
        VStack(spacing: 0) {
            Color.clear.overlay { art }.clipped()
                .overlay(alignment: .top) { LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom).frame(height: 26) }
            ViewThatFits(in: .horizontal) {
                ForEach(wide ? [24, 20] : [18, 16, 14.5], id: \.self) { size in Text(title).font(InnStyle.font(.title, size)).lineLimit(1).fixedSize() }
                Text(title).font(InnStyle.font(.title, wide ? 20 : 15)).multilineTextAlignment(.center).lineLimit(2).lineSpacing(-4).minimumScaleFactor(0.85)
                    // Two lines stand clear of the sill.
                    .padding(.bottom, post - 2)
            }
                .foregroundStyle(InnStyle.gilt).shadow(color: .black.opacity(0.95), radius: 1, y: -1).shadow(color: .black.opacity(0.7), radius: 2.5, y: 1)
                .padding(.horizontal, post + 12).padding(.vertical, 4).frame(maxWidth: .infinity, minHeight: wide ? 50 : 40)
                .background { InnPlank(dark: 0.18) }
                .overlay { HStack { InnNail(size: 6); Spacer(minLength: 0); InnNail(size: 6) }.padding(.horizontal, post + 2) }
        }
        .clipShape(arch)
        // The posts and the lintel.
        .overlay { Image("inn-oak").resizable().mask { arch.strokeBorder(lineWidth: post) } }
        .overlay { arch.strokeBorder(LinearGradient(colors: [Color(hex: 0xFFB060, opacity: 0.35), .clear, .black.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: post) }
        .overlay { arch.inset(by: post).stroke(.black.opacity(0.65), lineWidth: 1.5) }
        .overlay { arch.strokeBorder(InnStyle.outline, lineWidth: 1) }
        .background { arch.fill(.black.opacity(0.55)).offset(y: 4).blur(radius: 5) }
    }
}

// MARK: A person

/// A stool from above: a taken one has its own leather and its player's first letter, a free one waits in plain hide.
struct InnSeat: View {
    let initial: String?
    let seat: Int
    let size: CGFloat

    private static let cushions: [Color] = [Color(hex: 0xA8332A), Color(hex: 0x2F6397), Color(hex: 0x3B7A4B), Color(hex: 0xA86A2C)]

    var body: some View {
        Image("inn-stool").resizable().scaledToFit()
            .overlay { if initial != nil { Circle().fill(Self.cushions[abs(seat) % 4]).padding(size * 0.09).offset(y: size * 0.035).blendMode(.multiply) } }
            .compositingGroup()
            .brightness(initial == nil ? -0.06 : 0)
            .overlay { if let initial { Text(initial).font(InnStyle.font(.title, size * 0.46)).foregroundStyle(Color(hex: 0xFFEFD2)).innOnWood().offset(y: size * 0.03) } }
            .frame(width: size, height: size).shadow(color: .black.opacity(0.7), radius: size * 0.07, x: 1, y: size * 0.07)
    }
}

// MARK: The deck's name on its page

/// Gold leaf pressed into the hide.
struct InnDeckName: View {
    let text: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            words(46).lineLimit(1).fixedSize()
            words(38).lineLimit(2).minimumScaleFactor(0.6)
        }
    }

    private func words(_ size: CGFloat) -> some View {
        Text(text).font(InnStyle.font(.title, size)).lineSpacing(-size * 0.14).multilineTextAlignment(.leading).foregroundStyle(InnStyle.gilt)
            .shadow(color: .black.opacity(0.95), radius: 1, y: 1.5).shadow(color: InnStyle.night.opacity(0.85), radius: 9, y: 2)
    }
}
