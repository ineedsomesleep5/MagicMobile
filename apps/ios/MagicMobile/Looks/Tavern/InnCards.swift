import SwiftUI

// An ability where a card would stand, the back of a card, a picture that opens a page, a person, a deck's big name, in this world
// (LookCards.swift).

// MARK: An ability

/// The inn's own sign, never a card: its source painted in the arch, its name on a beam across the middle, and what it does in dark ink
/// on parchment below.
struct InnAbilityCard: View {
    let model: LookAbilityModel

    private var w: CGFloat { model.size.width }
    private var h: CGFloat { model.size.height }
    /// The painted sign stands a little over the card's box, for its chains.
    private var over: CGFloat { h * 0.05 }
    /// Few words stand large, many still fit.
    private var scale: CGFloat {
        let count = model.text.count
        let size: CGFloat = count < 14 ? 0.15 : count < 40 ? (model.source == nil ? 0.13 : 0.116) : count < 80 ? 0.1 : count < 150 ? 0.086 : 0.077
        return max(size, 12.5 / w)
    }
    private var head: CGFloat { h * (model.source == nil ? 0.1 : model.text.count > 110 ? 0.31 : 0.38) }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: head + over)
                .background(alignment: .bottom) { picture }
            beam
            sheet
        }
        .frame(width: w, height: h + over)
        .clipShape(InnHungShape())
        .overlay { Image("inn-board").resizable().interpolation(.high) }
        .overlay(alignment: .bottom) { if let loyalty = model.loyalty { plaque(loyalty) } }
        .background { InnHungShape().fill(.black.opacity(0.6)).offset(y: w * 0.03).blur(radius: w * 0.035) }
        .frame(width: w, height: h, alignment: .bottom)
    }

    @ViewBuilder private var picture: some View {
        if let source = model.source {
            TavernArtCrop(card: source, zoneName: "Stack", tagReserve: 0).frame(width: w * 0.94, height: head).clipped()
                .overlay(alignment: .top) { LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom).frame(height: head * 0.3) }
        } else {
            InnPlank(dark: 0.45)
        }
    }

    /// The name, gilt on dark oak, between two lines in the colour of the card it comes from.
    private var beam: some View {
        let size = max(13, w * 0.094)
        return ViewThatFits(in: .horizontal) {
            Text(model.name).font(InnStyle.font(.title, size)).lineLimit(1).fixedSize()
            Text(model.name).font(InnStyle.font(.title, max(12.5, size * 0.9))).lineLimit(2).lineSpacing(-size * 0.28).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center).foregroundStyle(InnStyle.gilt).shadow(color: .black, radius: 0.5, y: 1)
        .padding(.horizontal, w * 0.085).padding(.vertical, w * 0.022)
        .frame(maxWidth: .infinity, minHeight: w * 0.165)
        .background { InnPlank(dark: 0.5) }
        .overlay(alignment: .top) { line }.overlay(alignment: .bottom) { line }
        .shadow(color: .black.opacity(0.55), radius: w * 0.02, y: w * 0.014)
        .zIndex(1)
    }

    private var line: some View { Rectangle().fill(model.tint).frame(height: max(1.5, w * 0.014)).overlay(alignment: .top) { Color.white.opacity(0.35).frame(height: 0.5) } }

    private var sheet: some View {
        LookAbilityWords(model: model, scale: scale, color: Color(hex: 0x2B1408))
            .multilineTextAlignment(model.text.count < 60 ? .center : .leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: model.text.count < 60 ? .center : .topLeading)
            .padding(.horizontal, w * 0.1).padding(.top, w * 0.045).padding(.bottom, w * (model.loyalty == nil ? 0.085 : 0.13))
            .background {
                Image("tavern-ui-parchment").resizable().scaledToFill()
                    .overlay { LinearGradient(stops: [.init(color: Color(hex: 0x6B3A12, opacity: 0.35), location: 0), .init(color: .clear, location: 0.22), .init(color: .clear, location: 0.7), .init(color: Color(hex: 0x6B3A12, opacity: 0.4), location: 1)], startPoint: .top, endPoint: .bottom) }
                    .overlay { LinearGradient(stops: [.init(color: Color(hex: 0x5A2E0E, opacity: 0.4), location: 0), .init(color: .clear, location: 0.16), .init(color: .clear, location: 0.84), .init(color: Color(hex: 0x5A2E0E, opacity: 0.4), location: 1)], startPoint: .leading, endPoint: .trailing) }
            }
            .clipped()
    }

    private func plaque(_ text: String) -> some View {
        Text(text).font(InnStyle.font(.title, max(13, w * 0.125))).foregroundStyle(Color(hex: 0x3A160A)).lineLimit(1).fixedSize()
            .padding(.horizontal, w * 0.055).padding(.vertical, w * 0.012)
            .background { InnChip(on: true) }.offset(y: w * 0.035)
    }
}

/// What the painted sign ("inn-board") frames: straight sides, its head and foot bowed out. A little under the wood all round.
struct InnHungShape: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        return Path { path in
            path.move(to: at(0.035, 0.137))
            path.addLine(to: at(0.15, 0.137))
            path.addQuadCurve(to: at(0.5, 0.068), control: at(0.31, 0.068))
            path.addQuadCurve(to: at(0.85, 0.137), control: at(0.69, 0.068))
            path.addLine(to: at(0.965, 0.137))
            path.addLine(to: at(0.965, 0.915))
            path.addLine(to: at(0.86, 0.915))
            path.addQuadCurve(to: at(0.5, 0.978), control: at(0.68, 0.978))
            path.addQuadCurve(to: at(0.14, 0.915), control: at(0.32, 0.978))
            path.addLine(to: at(0.035, 0.915))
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
