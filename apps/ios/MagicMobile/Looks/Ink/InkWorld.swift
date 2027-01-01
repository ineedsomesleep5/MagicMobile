import SwiftUI

// The head of Settings, a table to join, the top of a deck's page and a card in a list, in this world (LookWorlds.swift).

// MARK: The head of a page over another

/// The bright banner with the page's name in brush, black on it, as every page of Ink has.
struct InkPanelHead: View {
    let model: LookPanelHeadModel
    @Environment(\.inkTint) private var tint

    private static let height: CGFloat = 68

    var body: some View {
        HStack(spacing: 0) {
            LookPanelHeadButton(role: .back, model: model) { InkGlyph(symbol: "chevron.left", size: 23).padding(.trailing, 4) }
            InkTitleFace(text: model.title, size: 30).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 10)
            LookPanelHeadButton(role: .close, model: model) { InkGlyph(symbol: "xmark", size: 23) }
        }
        .foregroundStyle(Color(hex: InkStyle.ink))
        .padding(.leading, model.back == nil ? 18 : 8).padding(.trailing, 10).padding(.bottom, 12)
        .frame(height: Self.height)
        .background { InkBanner() }
    }
}

/// The field of a banner from the top of the screen down to a slanted cut. Beside a column on a wide screen it runs on to both sides.
private struct InkBanner: View {
    @Environment(\.inkTint) private var tint

    var body: some View {
        GeometryReader { proxy in
            let above = proxy.safeAreaInsets.top, w = proxy.size.width, h = proxy.size.height + above
            let past: CGFloat = w > 500 ? 900 : 0, fall = 14 / max(w, 1)
            // The column stands in the middle of the screen; its dots run on to both edges with the field.
            let screen = past > 0 ? max(w, proxy.frame(in: .global).midX * 2) : w
            ZStack(alignment: .top) {
                Path { path in
                    path.addLines([CGPoint(x: -past, y: 0), CGPoint(x: w + past, y: 0), CGPoint(x: w + past, y: h - 13 - past * fall), CGPoint(x: -past, y: h + 1 + past * fall)])
                    path.closeSubpath()
                }
                .fill(Color(hex: InkStyle.accent(tint)))
                InkCap(above: above, width: screen).frame(height: max(0, h - 14), alignment: .top).clipped()
            }
            .frame(width: w, height: h, alignment: .top).offset(y: -above)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: A table you can join

/// A panel torn out of the page: the host's commander over what the table is, then who sits there and the chairs still free.
struct InkTableTile: View {
    let model: LookTableTileModel
    @Environment(\.inkTint) private var tint

    private static let height: CGFloat = 200, picture: CGFloat = 116

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, sheet = InkRip(foot: 7, rise: 5, seed: 41), accent = Color(hex: InkStyle.accent(tint))
            let name = InkShout.fit(model.title, width: w - 38, height: 44, tall: 31, edge: 4, most: 1)
            ZStack(alignment: .topLeading) {
                InkRip(foot: 8, rise: 5, seed: 47).fill(Color(hex: InkStyle.bone)).padding(.bottom, -4).padding(.horizontal, -1)
                ZStack(alignment: .topLeading) {
                    Color(hex: 0x1D1C23)
                    art(w).clipShape(InkQuad(corners: [.zero, CGPoint(x: w, y: 0), CGPoint(x: w, y: Self.picture - 13), CGPoint(x: 0, y: Self.picture + 11)]))
                    InkQuad(corners: [CGPoint(x: 0, y: Self.picture + 9), CGPoint(x: w, y: Self.picture - 15), CGPoint(x: w, y: Self.picture - 11), CGPoint(x: 0, y: Self.picture + 13)]).fill(accent)
                    InkShout(fit: name, edge: 4, drop: 3).fixedSize().modifier(InkClimb(slope: 24 / w))
                        .frame(width: w, alignment: .leading).offset(x: 8, y: Self.picture - name.height + 3)
                }
                .clipShape(sheet)
                VStack(alignment: .leading, spacing: 0) {
                    Text(people).font(InkStyle.font(.label, 18)).foregroundStyle(Color(hex: InkStyle.bone))
                    Text(rules).font(InkStyle.font(.text, 15)).foregroundStyle(Color(hex: 0xCFC8BA)).frame(height: 18, alignment: .top)
                    HStack(spacing: 5) {
                        ForEach(Array(model.seats.enumerated()), id: \.offset) { number, name in InkSeat(initial: name.map { String($0.prefix(1)).uppercased() }, seat: number, size: 35).frame(width: 35, height: 35) }
                        Spacer(minLength: 8)
                        model.join
                    }
                    .accessibilityElement(children: .contain)
                }
                .lineLimit(1).minimumScaleFactor(0.84)
                .padding(.leading, 13).padding(.trailing, 14).padding(.top, Self.picture + 11)
            }
            .overlay(alignment: .topTrailing) { if let waited = model.waited { InkTag(text: waited, size: 15).padding(.trailing, 9).padding(.top, 9) } }
        }
        .frame(height: Self.height)
    }

    private var people: String {
        let names = model.seats.compactMap { $0 }.filter { !$0.isEmpty }
        return ListFormatter.localizedString(byJoining: names.isEmpty ? [model.host] : names)
    }
    private var rules: String { (model.mood + model.leftOut).joined(separator: " · ") }

    @ViewBuilder private func art(_ w: CGFloat) -> some View {
        if model.draft {
            // A draft has no commander yet: its boosters lie on the bright field.
            ZStack {
                Color(hex: InkStyle.accent(tint))
                Image("ink-halftone").resizable().foregroundStyle(Color(hex: InkStyle.ink, opacity: 0.3)).frame(width: w, height: w / 3)
                Image("ink-burst").resizable().foregroundStyle(Color(hex: InkStyle.ink)).frame(width: w * 0.9, height: w * 1.1).offset(x: w * 0.2, y: 0)
                ForEach(Array(PackFan.sample.enumerated()), id: \.element.id) { index, item in
                    PackFace(look: item.look, title: item.title, count: nil).frame(width: 74, height: 74 * CGFloat(PackPouch.height / PackPouch.width))
                        .rotationEffect(.degrees(Double(index - 1) * 13 + 4)).offset(x: w * 0.2 + CGFloat(index - 1) * 62, y: index == 1 ? 30 : 38).zIndex(index == 1 ? 1 : 0)
                }
            }
            .frame(width: w, height: Self.picture + 12)
        } else {
            ArenaArt(name: model.commander ?? "Command Tower", variant: .inspection, focus: 0.16).frame(width: w, height: Self.picture + 12)
                .overlay { LinearGradient(colors: [.clear, Color(hex: InkStyle.ink, opacity: 0.55)], startPoint: .center, endPoint: .bottom) }
        }
    }
}

// MARK: The deck's own page

/// The page's splash without its words: the field, the commander stepping out of the panel, and torn black where the name stands.
struct InkDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize

    var body: some View {
        // The black over the clock is as deep as the deepest status bar: the page doesn't say how deep this one is.
        InkPoster(title: "", commander: model.commander, colors: model.colors, printing: model.art,
                  size: CGSize(width: size.width, height: size.height * 0.84), top: 108, above: 56) { EmptyView() }
            .frame(width: size.width, height: size.height, alignment: .top)
    }
}

// MARK: A card as a line of a list

/// A strip of paper, the card's picture cut across its left end.
struct InkCardRow: View {
    let model: LookCardRowModel
    @Environment(\.inkTint) private var tint

    private static let picture: CGFloat = 78

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(model.name).font(InkStyle.font(.display, 17)).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                if let note = model.note { Text(note).font(InkStyle.font(.label, 15)).foregroundStyle(Color(hex: InkStyle.destroy)).lineLimit(1).minimumScaleFactor(0.87) }
            }
            Spacer(minLength: 4)
            ShowcaseCost(cost: model.cost, size: 17).layoutPriority(1)
            model.trailing
        }
        .foregroundStyle(Color(hex: InkStyle.bone))
        .padding(.leading, Self.picture + 8).padding(.trailing, 12).padding(.vertical, 4).frame(minHeight: 60)
        .background {
            GeometryReader { proxy in
                let h = proxy.size.height, wide = Self.picture
                ZStack(alignment: .topLeading) {
                    Color(hex: 0x1D1C23)
                    ArenaArt(name: model.name, colors: model.colors, focus: 0.3, art: model.art).frame(width: wide, height: h)
                        .clipShape(InkQuad(corners: [.zero, CGPoint(x: wide, y: 0), CGPoint(x: wide - 13, y: h), CGPoint(x: 0, y: h)]))
                    InkQuad(corners: [CGPoint(x: wide - 1, y: 0), CGPoint(x: wide + 3, y: 0), CGPoint(x: wide - 10, y: h), CGPoint(x: wide - 14, y: h)]).fill(Color(hex: InkStyle.ink))
                }
                .clipShape(InkSlab(cut: 7, rise: 1.5))
            }
        }
        .overlay(alignment: .bottomLeading) {
            if model.quantity > 1 { InkOutlined(text: "×\(model.quantity)", size: 22, color: InkStyle.accent(tint), line: 26).padding(.leading, 9).padding(.bottom, 2) }
        }
        .contentShape(Rectangle())
    }
}
