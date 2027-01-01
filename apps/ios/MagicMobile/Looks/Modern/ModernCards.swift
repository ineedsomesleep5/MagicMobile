import SwiftUI

// An ability where a card would stand, the back of a card, a picture that opens a page, a person, a deck's big name, in this world
// (LookCards.swift).

/// An ability as a page with one thing to say: its words large under the picture it comes from, a heavy rule in its card's colour.
struct ModernAbilityCard: View {
    let model: LookAbilityModel

    private var w: CGFloat { model.size.width }
    /// Few words are set larger.
    private var scale: CGFloat { model.text.count < 48 ? 0.122 : model.text.count < 96 ? 0.108 : 0.095 }
    private var picture: CGFloat { model.source == nil ? 0 : model.size.height * 0.34 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(hex: 0x1F2530), Color(hex: 0x0C0F15)], startPoint: .top, endPoint: .bottom)
            if let source = model.source {
                TavernArtCrop(card: source, zoneName: "Stack", tagReserve: 0).frame(width: w, height: picture).clipped()
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            }
            VStack(alignment: .leading, spacing: w * 0.03) {
                HStack(alignment: .firstTextBaseline, spacing: w * 0.03) {
                    if let icon = model.icon { Image(uiImage: icon).resizable().scaledToFit().frame(width: w * 0.1, height: w * 0.1) }
                    Text(model.name).font(ModernStyle.font(.serif(.heavy), size: max(12, w * 0.1))).tracking(-w * 0.002).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1).minimumScaleFactor(0.6)
                }
                .shadow(color: .black.opacity(0.9), radius: 2, y: 1)
                LookAbilityWords(model: model, scale: scale, color: ModernStyle.ink).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if let loyalty = model.loyalty {
                    Text(loyalty).font(ModernStyle.font(.serif(.heavy), size: max(20, w * 0.24))).tracking(-w * 0.006).foregroundStyle(ModernStyle.accentFill(0xF2DCAE))
                        .frame(maxWidth: .infinity, maxHeight: w * 0.2, alignment: .trailing)
                }
            }
            .padding(.horizontal, w * 0.075).padding(.bottom, w * 0.06).padding(.top, model.source == nil ? w * 0.09 : picture - w * 0.1)
        }
        .frame(width: w, height: model.size.height)
        .overlay(alignment: .top) { Rectangle().fill(model.tint).frame(height: max(3, w * 0.03)) }
        .overlay(Rectangle().strokeBorder(ModernStyle.ink.opacity(0.34), lineWidth: 0.75))
        .background { ModernHalo(corner: 1, blur: 10, color: .black.opacity(0.75)).offset(y: 4) }
    }
}

/// Our card face down: a cover with nothing on it but one letter, as large as the page, over an ember light. Strong from 24 points on.
struct ModernCardBack: View {
    /// Without the letter, for a pile that lies half off the screen under its number.
    var bare = false

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height, shape = RoundedRectangle(cornerRadius: w * 0.06, style: .continuous)
            ZStack {
                LinearGradient(colors: [Color(hex: 0x222937), Color(hex: 0x0D1017)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(hex: 0xF0501A, opacity: 0.85), Color(hex: 0xA72508, opacity: 0.45), Color(hex: 0xA72508, opacity: 0)], center: UnitPoint(x: 0.5, y: 1.08), startRadius: 0, endRadius: h * 0.62)
                if !bare {
                    Text(verbatim: "M").font(ModernStyle.font(.serif(.heavy), size: w * 0.84)).foregroundStyle(ModernStyle.accentFill(0xF2DCAE)).fixedSize()
                        .shadow(color: .black.opacity(0.5), radius: w * 0.03, y: w * 0.015)
                    VStack {
                        rule(w)
                        Spacer(minLength: 0)
                        rule(w)
                    }
                    .padding(w * 0.11)
                }
            }
            .frame(width: w, height: h)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color(hex: 0xF2DCAE, opacity: 0.6), lineWidth: max(0.5, w * 0.012)))
        }
    }

    private func rule(_ w: CGFloat) -> some View { Rectangle().fill(Color(hex: 0xF2DCAE)).frame(height: max(1, w * 0.035)) }
}

/// A story on the page: a rule, its picture running out into the paper, its headline in front.
struct ModernDoor: View {
    let title: String
    let wide: Bool
    let art: AnyView

    var body: some View {
        // The picture is laid over a clear page, so whatever its own size is, the page keeps its own.
        Color.clear
            .overlay { art }
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .black.opacity(0.28), location: 0.86), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) { Rectangle().fill(ModernStyle.ink).frame(height: 3) }
            .overlay(alignment: .bottomLeading) {
                Text(title).font(ModernStyle.font(.serif(.heavy), size: wide ? 40 : 25)).tracking(wide ? -1.3 : -0.7).foregroundStyle(ModernStyle.ink)
                    .multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.65).lineSpacing(-2)
                    .shadow(color: .black.opacity(0.9), radius: 5, y: 1).padding(.trailing, 6).padding(.bottom, 4)
            }
    }
}

/// A person by their letter, set as a page sets its first one. Each chair has its own ink; an empty one is a fine ring.
struct ModernSeat: View {
    let initial: String?
    let seat: Int
    let size: CGFloat

    private var ink: UInt32 { [0xF2DCAE, 0xB9D2F5, 0xF6BFA6, 0xC4DFB4][abs(seat) % 4] }

    var body: some View {
        if let initial {
            Text(initial).font(ModernStyle.font(.serif(.heavy), size: size * 0.66)).foregroundStyle(ModernStyle.accentFill(ink)).fixedSize().offset(y: -size * 0.02)
                .frame(width: size, height: size)
                .background(Circle().fill(LinearGradient(colors: [Color(hex: 0x2A313F), Color(hex: 0x12161E)], startPoint: .top, endPoint: .bottom)))
                .overlay(Circle().strokeBorder(Color(hex: ink, opacity: 0.7), lineWidth: max(1, size * 0.028)))
        } else {
            Circle().strokeBorder(ModernStyle.ink.opacity(0.42), lineWidth: 1)
        }
    }
}

/// The deck's name as its cover has it: across the page, in one or two lines.
struct ModernDeckName: View {
    let text: String

    var body: some View {
        Page(text: text) {
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    ForEach(Array(Page.name(text, width: proxy.size.width).lines.enumerated()), id: \.offset) { _, line in line.view(from: -2, fill: ModernStyle.accentFill(0xF2DCAE)) }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .shadow(color: .black.opacity(0.7), radius: 8, y: 2)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(text)
    }

    /// As wide as the page and as high as the lines come out at that width.
    private struct Page: Layout {
        let text: String

        static func name(_ text: String, width: CGFloat) -> ModernMasthead { ModernMasthead(text, room: max(width, 1), tallest: 122, most: 104) }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 340, height: 0)).width
            guard width.isFinite, width > 0 else { return CGSize(width: 0, height: 0) }
            let name = Self.name(text, width: width)
            return CGSize(width: width, height: name.height + (name.lines.last.map { $0.tails ? $0.size * 0.24 : 4 } ?? 0))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}
