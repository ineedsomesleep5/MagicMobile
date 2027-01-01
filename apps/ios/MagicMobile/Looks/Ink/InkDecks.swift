import SwiftUI
import UIKit

// Your decks as a comic page: the open deck is the splash, from edge to edge, its commander stepping out of it; the others are
// panels of every size under it, cut apart by slanted lines of paper.

struct InkDecksPage: View {
    let model: LookDecksModel
    let size: CGSize
    @Environment(\.inkTint) private var tint
    @Environment(\.magicReduceMotion) private var reduceMotion

    private var chooser: Bool { model.place == .chooser }
    /// The splash without its buttons. A deck that is alone gets more of the page.
    private var picture: CGFloat {
        let alone = model.groups.reduce(0) { $0 + $1.decks.count } < 2
        return min(size.height * (alone ? 0.62 : chooser ? 0.42 : 0.462), size.width * (alone ? 1.1 : 0.88))
    }

    var body: some View {
        VStack(spacing: 0) {
            if chooser { bar }
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        splash.id("splash")
                        Color.clear.frame(height: 0).id("decks")
                        Section { rest } header: { if !chooser { InkDecksControls(model: model, width: size.width) } }
                    }
                }
                .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
                .onChange(of: model.open?.id) { old, _ in
                    // A tap on a panel turns the splash, so go and see it. Searching turns it too: then the panels stay in view.
                    guard let old, model.groups.contains(where: { $0.decks.contains { $0.id == old } }) else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { reader.scrollTo("splash", anchor: .top) }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                    if !chooser { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { reader.scrollTo("decks", anchor: .top) } }
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    /// The chooser has no header over it: it brings its own bright field, up under the clock.
    private var bar: some View {
        HStack(spacing: 10) {
            InkTitleFace(text: model.title, size: 28).foregroundStyle(Color(hex: InkStyle.ink)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            model.newDeck
            model.close
        }
        .padding(.leading, 16).padding(.trailing, 8).frame(width: size.width, height: 54)
        .background {
            GeometryReader { proxy in
                let above = proxy.safeAreaInsets.top
                ZStack(alignment: .top) {
                    Color(hex: InkStyle.accent(tint))
                    InkCap(above: above, width: size.width)
                }
                .frame(width: size.width, height: 54 + above, alignment: .top).clipped().offset(y: -above)
            }
        }
    }

    // MARK: The open deck

    @ViewBuilder private var splash: some View {
        if let open = model.open {
            VStack(spacing: 0) {
                LookDeckButton(deck: open, model: model) {
                    InkSplash(deck: open.tile, size: CGSize(width: size.width, height: picture))
                }
                if !chooser {
                    HStack(alignment: .bottom, spacing: 6) {
                        model.tools.frame(height: 46)
                        model.edit.frame(maxWidth: 92).frame(height: 46)
                        model.play.frame(height: 56)
                    }
                    .padding(.leading, 8).padding(.trailing, 12).padding(.top, 1).padding(.bottom, 4)
                    .background(Color(hex: InkStyle.ink))
                }
            }
            // Pulled down, the page shows more of its field.
            .background(alignment: .top) { Color(hex: InkStyle.accent(tint)).frame(height: 500).offset(y: -499) }
        }
    }

    // MARK: The others

    private var rest: some View {
        let open = model.open?.id
        let groups = model.groups.map { group in (title: group.title, count: group.decks.count, decks: group.decks.filter { $0.id != open }) }.filter { !$0.decks.isEmpty }
        return ForEach(Array(groups.enumerated()), id: \.offset) { number, group in
            if let title = group.title {
                InkStrip(title: title, count: group.count, paper: InkStyle.ink, word: InkStyle.bone)
                    .frame(width: size.width, height: 42, alignment: .leading).offset(y: number == 0 ? 0 : 3)
                    .background(Color(hex: InkStyle.bone))
            }
            let rows = InkPanelRow.plan(group.decks)
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                // A row's lower edge hangs into the next row, so it lies over it.
                InkPanels(row: row, model: model, width: size.width).zIndex(-Double(index + 1))
            }
        }
    }
}

/// Search, sort, bring in, start new, and which decks show: black, and always at the top while the panels run under it.
struct InkDecksControls: View {
    let model: LookDecksModel
    let width: CGFloat

    /// On a small phone the search field keeps its words: New deck stands beside the filters instead.
    private var tight: Bool { width < 420 && !model.filters.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) { model.search; model.narrow; model.importDeck; if !tight { model.newDeck } }.padding(.horizontal, 12)
            if !model.filters.isEmpty {
                HStack(spacing: 4) {
                    ScrollView(.horizontal) {
                        HStack(spacing: 20) {
                            ForEach(model.filters) { option in LookOptionButton(option: option) { InkWord(title: option.title, on: option.on, size: 17) } }
                        }
                        .padding(.leading, 20).padding(.trailing, 14)
                    }
                    .scrollIndicators(.hidden).frame(height: 44)
                    if tight { model.newDeck.padding(.trailing, 12) }
                }
            }
            model.notice.padding(.horizontal, 16)
        }
        .padding(.top, 13).padding(.bottom, tight ? 3 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: InkStyle.ink))
    }
}

// MARK: The splash

private struct InkSplash: View {
    let deck: LookDeckTileModel
    let size: CGSize
    @Environment(\.inkTint) private var tint

    var body: some View {
        InkPoster(title: deck.name, commander: deck.commander, colors: deck.colors, printing: deck.art, size: size, top: size.height * 0.12) {
            ArenaPips(colors: deck.colors, size: 19).fixedSize()
            if let detail = deck.detail { Text(detail).foregroundStyle(Color(hex: InkStyle.bone)) }
            Spacer(minLength: 0)
            if let bracket = deck.bracket { Text(bracket.title).foregroundStyle(Color(hex: InkStyle.accent(tint))).layoutPriority(1) }
        }
        .overlay(alignment: .topLeading) { if let tag = deck.tag { InkTag(text: tag, size: 17).padding(.leading, 12).padding(.top, 8) } }
    }
}

/// A splash from edge to edge: the bright field, the commander stepping out of the panel, the name huge across its foot and one
/// line of facts under it.
struct InkPoster<Facts: View>: View {
    let title: String
    let commander: String?
    var colors: [String] = []
    var printing: CardArtSelection = .active
    /// A picture shipped with the app, on a page without a deck.
    var shipped: ArenaHomeArt?
    let size: CGSize
    /// Where the panel's upper edge crosses the middle of the screen.
    let top: CGFloat
    /// How much of the head is under the clock's black.
    var above: CGFloat = 0
    @ViewBuilder let facts: () -> Facts
    @Environment(\.inkTint) private var tint

    private static var slope: CGFloat { 0.1 }

    var body: some View {
        let accent = InkStyle.accent(tint), w = size.width, rise = w * 0.035
        let name = InkShout.fit(title, width: w - 24, height: (size.height - above) * 0.44, tall: min(66, w * 0.165), edge: 5)
        let panel = InkQuad(corners: [CGPoint(x: -4, y: top + rise), CGPoint(x: w + 4, y: top - rise), CGPoint(x: w + 4, y: size.height), CGPoint(x: -4, y: size.height)])
        ZStack(alignment: .topLeading) {
            Color(hex: accent)
            Image("ink-burst").resizable().foregroundStyle(Color(hex: InkStyle.ink)).frame(width: w * 1.1, height: w * 1.3).offset(x: -w * 0.05, y: above - w * 0.2)
            if let shipped {
                Color(hex: InkStyle.ink).overlay(alignment: .topLeading) { ArenaFocusedArt(art: shipped).frame(width: w, height: size.height - top + rise).padding(.top, top - rise) }.clipShape(panel)
                panel.stroke(Color(hex: InkStyle.ink), lineWidth: 5)
            } else {
                // The picture starts at the field's own upper edge, or behind the black over the clock.
                InkHero(name: commander ?? "", colors: colors, printing: printing, accent: accent, panel: panel, width: w, reach: top - rise - max(0, above - 8), bleeds: true, line: 5)
            }
            if above > 0 { InkCap(above: above, width: w) }
            ZStack(alignment: .bottom) {
                VStack(spacing: -1) {
                    Image("ink-sheet-edge").resizable().frame(width: w + 8, height: 56)
                    Rectangle().frame(width: w + 8, height: 54)
                }
                .foregroundStyle(Color(hex: InkStyle.ink)).offset(y: title.isEmpty ? 30 : 14)
                VStack(alignment: .leading, spacing: 0) {
                    InkShout(fit: name, edge: 5, drop: 4).fixedSize().padding(.leading, 9)
                    HStack(spacing: 9) { facts() }
                        .font(InkStyle.font(.label, 19)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 15).frame(height: shipped == nil ? 30 : 4)
                }
                .frame(width: w, alignment: .leading)
                // The left end of a climbing line hangs lower than its middle.
                .padding(.bottom, w * Self.slope / 2 - 5)
            }
            .frame(width: w, height: size.height, alignment: .bottom)
            .modifier(InkClimb(slope: Self.slope))
        }
        .frame(width: w, height: size.height, alignment: .topLeading)
        .clipped()
    }
}

/// A word on a cut of ink, over art.
struct InkTag: View {
    let text: String
    let size: CGFloat
    @Environment(\.inkTint) private var tint

    var body: some View {
        Text(text).font(InkStyle.font(.label, size)).foregroundStyle(Color(hex: InkStyle.accent(tint))).lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 2).background(InkSlab(cut: 4, rise: 0).fill(Color(hex: InkStyle.ink)))
    }
}

// MARK: Panels

/// One row of panels: how many, where the blade cuts between them, how high.
private struct InkPanelRow: Identifiable {
    struct Shape {
        /// Where the cuts stand, as shares of the width; none is one panel over the whole page.
        let cuts: [CGFloat]
        let height: CGFloat
        /// How far each cut leans, and how far the row's lower edge climbs, in points on a screen 390 wide.
        var lean: CGFloat = 26, climb: CGFloat = 18
    }

    let id: String
    let decks: [LookDeck]
    let shape: Shape
    /// The climb of the edge it shares with the row above.
    let above: CGFloat

    /// The page's rhythm. No two neighbours are alike.
    private static let shapes = [
        Shape(cuts: [0.6], height: 156, lean: 34, climb: 24), Shape(cuts: [0.4], height: 142, lean: 24, climb: 12), Shape(cuts: [], height: 132, climb: 26),
        Shape(cuts: [0.56], height: 150, lean: 40, climb: 14), Shape(cuts: [0.35, 0.67], height: 136, lean: 22, climb: 22), Shape(cuts: [0.38], height: 176, lean: 30, climb: 12)
    ]

    static func plan(_ decks: [LookDeck]) -> [InkPanelRow] {
        var rows: [InkPanelRow] = [], at = 0, above: CGFloat = 0
        while at < decks.count {
            var shape = shapes[rows.count % shapes.count]
            let left = decks.count - at
            if left <= shape.cuts.count { shape = left == 1 ? shapes[2] : shapes[3] }
            let end = at + shape.cuts.count + 1
            // The last edge is level: the page ends there or a heading follows.
            if end >= decks.count { shape.climb = 0 }
            rows.append(InkPanelRow(id: decks[at].id, decks: Array(decks[at..<end]), shape: shape, above: above))
            above = shape.climb
            at = end
        }
        return rows
    }
}

private struct InkPanels: View {
    let row: InkPanelRow
    let model: LookDecksModel
    let width: CGFloat

    /// The paper between two panels.
    private static let gutter: CGFloat = 7

    var body: some View {
        let scale = width / 390, height = (row.shape.height * scale).rounded()
        ZStack(alignment: .topLeading) {
            ForEach(Array(row.decks.enumerated()), id: \.element.id) { index, deck in
                let quad = panel(index, scale: scale, height: height), frame = quad.bounds
                LookDeckButton(deck: deck, model: model) {
                    InkPanel(deck: deck.tile, corners: quad.corners.map { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) }, size: frame.size,
                             slope: row.shape.climb * scale / width, edge: index == 0)
                }
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        // The paper between this row's own two edges: past them the neighbours' panels show.
        .background(alignment: .topLeading) {
            let above = row.above * scale / 2, below = row.shape.climb * scale / 2
            InkQuad(corners: [CGPoint(x: 0, y: above - 1), CGPoint(x: width, y: -above - 1), CGPoint(x: width, y: height - below + 1), CGPoint(x: 0, y: height + below + 1)]).fill(Color(hex: InkStyle.bone))
        }
    }

    /// The four corners of a panel. The page's outer edges are cut off by the screen.
    private func panel(_ index: Int, scale: CGFloat, height: CGFloat) -> InkQuad {
        let half = Self.gutter / 2, cuts = row.shape.cuts, lean = row.shape.lean * scale / 2
        func y(_ x: CGFloat, _ base: CGFloat, _ climb: CGFloat) -> CGFloat { base - climb * scale * (x / width - 0.5) }
        let left: (top: CGFloat, foot: CGFloat) = index == 0 ? (-3, -3) : (cuts[index - 1] * width + lean + half, cuts[index - 1] * width - lean + half)
        let right: (top: CGFloat, foot: CGFloat) = index == cuts.count ? (width + 3, width + 3) : (cuts[index] * width + lean - half, cuts[index] * width - lean - half)
        return InkQuad(corners: [CGPoint(x: left.top, y: y(left.top, half, row.above)), CGPoint(x: right.top, y: y(right.top, half, row.above)),
                                CGPoint(x: right.foot, y: y(right.foot, height - half, row.shape.climb)), CGPoint(x: left.foot, y: y(left.foot, height - half, row.shape.climb))])
    }
}

private struct InkPanel: View {
    let deck: LookDeckTileModel
    /// In the panel's own frame.
    let corners: [CGPoint]
    let size: CGSize
    let slope: CGFloat
    /// It runs off the screen's left side, so its words stand further in.
    let edge: Bool

    var body: some View {
        let wide = size.width > 300, inset: CGFloat = edge ? 14 : 10
        let room = min(corners[2].x, corners[1].x) - inset - (wide ? 20 : 12)
        let name = InkShout.fit(deck.name, width: room - (edge ? 0 : (corners[0].x - corners[3].x) * 0.6), height: size.height * (wide ? 0.44 : 0.5), tall: wide ? 40 : min(31, size.width * 0.16), edge: 3.5)
        // The words begin where the leaning cut leaves room for the highest of them.
        let lean = edge ? 0 : (corners[0].x - corners[3].x) * min(1, (name.height + 26) / size.height) - 4
        InkPanelPicture(deck: deck, corners: corners, size: size)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 1) {
                    InkShout(fit: name, edge: 3.5, drop: 2.5).fixedSize()
                    HStack(spacing: 9) {
                        ArenaPips(colors: deck.colors, size: 17).fixedSize()
                        if wide, let detail = deck.detail {
                            Text(detail).font(InkStyle.font(.label, 17)).foregroundStyle(Color(hex: InkStyle.bone)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    .padding(.leading, 4)
                }
                .modifier(InkClimb(slope: slope))
                .padding(.leading, inset - 4 + lean).padding(.bottom, 9 + slope * min(size.width, 200) / 2)
            }
            .overlay(alignment: .topLeading) {
                if let tag = deck.tag { InkTag(text: tag, size: 14.5).padding(.leading, corners[0].x + (edge ? 11 : 4)).padding(.top, corners[0].y + 7) }
            }
    }
}

/// The commander in the panel's cut with its shade and its line of ink, all one picture: made once at the size it stands, off the
/// main thread, so a page of two hundred decks scrolls as plain pictures.
private struct InkPanelPicture: View {
    let deck: LookDeckTileModel
    let corners: [CGPoint]
    let size: CGSize
    @State private var art: UIImage?
    @State private var made: UIImage?
    @Environment(\.magicReduceMotion) private var reduceMotion

    private var name: String { deck.commander ?? "" }

    var body: some View {
        ZStack {
            InkQuad(corners: corners).fill(Color(hex: 0x1B1A20))
            if let made {
                Image(uiImage: made).resizable().transition(.opacity)
            } else {
                NativeCardArtworkView(name: name, variant: size.width > 200 ? .inspection : .board, contentMode: .fill, artOnly: true, art: deck.art, settled: { art = $0 }) { _, _ in Color.clear }
                    .frame(width: 1, height: 1).opacity(0.01).accessibilityHidden(true)
            }
        }
        .frame(width: size.width, height: size.height)
        .task(id: art.map { ObjectIdentifier($0) }) {
            guard let art else { return }
            let ready = await InkPanelArt.shared.make(art, corners: corners, size: size)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { made = ready }
        }
        .onChange(of: name) { art = nil; made = nil }
        .onChange(of: size) { art = nil; made = nil }
    }
}

private actor InkPanelArt {
    static let shared = InkPanelArt()
    private let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 36 * 1024 * 1024
        return cache
    }()

    func make(_ art: UIImage, corners: [CGPoint], size: CGSize) -> UIImage {
        let key = "\(ObjectIdentifier(art).hashValue)|\(corners)" as NSString
        if let kept = cache.object(forKey: key) { return kept }
        let picture = autoreleasepool { Self.draw(art, corners: corners, size: size) }
        cache.setObject(picture, forKey: key, cost: Int(size.width * size.height * 9 * 4))
        return picture
    }

    static func draw(_ art: UIImage, corners: [CGPoint], size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cut = InkQuad(corners: corners).path(in: .zero).cgPath, cg = context.cgContext
            cg.addPath(cut)
            cg.clip()
            let scale = max(size.width / art.size.width, size.height / art.size.height)
            let wide = art.size.width * scale, high = art.size.height * scale
            cg.interpolationQuality = .high
            art.draw(in: CGRect(x: (size.width - wide) / 2, y: (size.height - high) * 0.16, width: wide, height: high))
            // Shade that stays a print: dots, and under the words solid ink.
            let ink = UIColor(Color(hex: InkStyle.ink)), foot = size.height
            if let dots = UIImage(named: "ink-halftone")?.withTintColor(ink.withAlphaComponent(0.75), renderingMode: .alwaysOriginal) {
                dots.draw(in: CGRect(x: 0, y: foot - 130, width: 390, height: 130))
            }
            if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [ink.withAlphaComponent(0).cgColor, ink.withAlphaComponent(0.82).cgColor] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(shade, start: CGPoint(x: 0, y: foot * 0.42), end: CGPoint(x: 0, y: foot), options: .drawsAfterEndLocation)
            }
            cg.addPath(cut)
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(6)
            cg.strokePath()
        }
    }
}

// MARK: Headings

/// A strip torn off a sheet, stuck on at the page's left edge with a word on it.
struct InkStrip: View {
    let title: String
    let count: Int?
    let paper: UInt32
    let word: UInt32
    var size: CGFloat = 25
    /// How far its words stand from the strip's left end.
    var lead: CGFloat = 16

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(title.uppercased()).font(InkStyle.font(.display, size)).lineLimit(1).minimumScaleFactor(0.6)
            if let count { Text("\(count)").font(InkStyle.font(.label, max(15, size * 0.76))).monospacedDigit().opacity(0.75) }
        }
        .foregroundStyle(Color(hex: word))
        .padding(.leading, lead).padding(.trailing, 34).frame(height: size * 1.44)
        .background { InkTorn().fill(Color(hex: paper)) }
        .modifier(InkClimb(slope: 0.05))
        .accessibilityElement(children: .ignore).accessibilityLabel(count.map { "\(title), \($0)" } ?? title).accessibilityAddTraits(.isHeader)
    }
}

/// Straight on the left, where the page's edge is, and torn on the right.
private struct InkTorn: Shape {
    private static let teeth: [(x: CGFloat, y: CGFloat)] = [(0, 0), (3, 0.06), (2, 0.13), (8, 0.2), (7, 0.31), (12, 0.35), (10, 0.47), (16, 0.55), (13, 0.6), (15, 0.71), (9, 0.77), (10, 0.88), (5, 0.93), (6, 1)]

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX - 6, y: rect.minY + 2))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY - 1))
            for tooth in Self.teeth { path.addLine(to: CGPoint(x: rect.maxX - tooth.x, y: rect.minY + rect.height * tooth.y)) }
            path.addLine(to: CGPoint(x: rect.midX * 0.8, y: rect.maxY + 1.5))
            path.addLine(to: CGPoint(x: rect.minX - 6, y: rect.maxY - 1))
            path.closeSubpath()
        }
    }
}
