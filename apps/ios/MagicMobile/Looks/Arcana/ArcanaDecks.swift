import SwiftUI
import UIKit

/// Your decks as a reading: every deck is a tarot card. The open one stands large in the sun's rays on the midnight cloth with the next
/// ones fanned out behind it; the rest lie in rows of three, a degree or two off straight. The page's own controls stay on the paper
/// above the cloth's gold hem.
struct ArcanaDecksPage: View {
    let model: LookDecksModel
    let size: CGSize

    private var chooser: Bool { model.place == .chooser }
    private static let head: CGFloat = 52
    private static let side: CGFloat = 14, gap: CGFloat = 9

    var body: some View {
        let decks = model.groups.flatMap(\.decks), width = ((size.width - 2 * Self.side - 2 * Self.gap) / 3).rounded(.down)
        VStack(spacing: 0) {
            head.frame(height: Self.head)
            ScrollView {
                LazyVStack(spacing: 0) {
                    Color.clear.frame(height: 16)
                    model.notice.padding(.horizontal, 14).background { RoundedRectangle(cornerRadius: 12).fill(Color(hex: ArcanaStyle.paper)) }.padding(.horizontal, 14)
                    if let open = model.open { ArcanaReading(model: model, open: open, decks: decks, size: size) }
                    if !model.filters.isEmpty { filters.frame(height: 44) }
                    // "New deck" ends the first heading's thread; without a heading it stands alone.
                    if !chooser, model.groups.isEmpty { model.newDeck.fixedSize().padding(.top, 10) }
                    ForEach(model.groups) { group in
                        let rest = Array(group.decks.enumerated()).filter { !$0.element.open }
                        let first = group.id == model.groups.first?.id
                        if !rest.isEmpty || first && !chooser {
                            ArcanaHead(title: group.title ?? "", count: group.decks.count, cloth: true, end: first && !chooser ? model.newDeck : nil)
                                .padding(.horizontal, Self.side + 4).padding(.top, first ? 2 : 20).padding(.bottom, 9)
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: Self.gap), count: 3), spacing: 13) {
                                ForEach(rest, id: \.element.id) { index, deck in
                                    LookDeckButton(deck: deck, model: model) {
                                        ArcanaDeckCard(tile: deck.tile, number: index + 1, width: width).rotationEffect(.degrees(Self.turn(index)))
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 34)
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
        }
        .background(alignment: .top) { ArcanaCloth(width: size.width).padding(.top, Self.head - 4).ignoresSafeArea(edges: .bottom) }
    }

    /// Laid by hand: never quite straight, and always the same for the same place.
    private static func turn(_ index: Int) -> Double { [-1.4, 0.7, 1.6, 1.0, -0.8, -1.7, 0.4, 1.5, -1.1][index % 9] }

    // MARK: On the paper

    private var head: some View {
        HStack(spacing: 8) {
            if chooser {
                ArcanaTitle(text: model.title, size: 28).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
            }
            if let search = model.search {
                search.overlay { Capsule().strokeBorder(ArcanaStyle.inkColor.opacity(0.5), lineWidth: 1.25).allowsHitTesting(false) }
            }
            model.narrow
            model.importDeck
            if chooser { model.newDeck.fixedSize() }
            model.close
        }
        .padding(.leading, chooser ? 20 : 14).padding(.trailing, chooser ? 6 : 14).padding(.bottom, 6)
    }

    // MARK: On the cloth

    private var filters: some View {
        ViewThatFits(in: .horizontal) {
            filterRow(16)
            filterRow(15)
            ScrollView(.horizontal) { HStack(spacing: 18) { ForEach(model.filters) { filter($0, 16) } }.padding(.horizontal, 18) }.scrollIndicators(.hidden)
        }
    }

    private func filterRow(_ size: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(model.filters.enumerated()), id: \.element.id) { index, option in
                if index > 0 { Spacer(minLength: 9) }
                filter(option, size)
            }
        }
        .padding(.horizontal, 18)
    }

    private func filter(_ option: LookOption, _ size: CGFloat) -> some View {
        LookOptionButton(option: option) {
            ArcanaStyle.words(option.title, .word, size).foregroundStyle(Color(hex: option.on ? ArcanaStyle.foilLight : ArcanaStyle.softMoon)).lineLimit(1).fixedSize()
                .overlay(alignment: .bottom) { ArcanaStar().fill(Color(hex: ArcanaStyle.foilLight)).frame(width: 11, height: 11).offset(y: 11).opacity(option.on ? 1 : 0) }
        }
    }
}

// MARK: The open deck

/// The open card in the sun, two more on either side behind it, and what you can do with it.
private struct ArcanaReading: View {
    let model: LookDecksModel
    let open: LookDeck
    let decks: [LookDeck]
    let size: CGSize
    @Environment(\.magicReduceMotion) private var reduceMotion
    /// How far a finger has pulled the spread sideways. It goes back by itself, also when the page takes the finger to scroll.
    @GestureState private var pull: CGFloat = 0
    /// A swipe that ends on a card must not press it.
    @State private var swiped = false

    var body: some View {
        // A short phone gives up some of the card, so that the next row still shows.
        let width = (min(200, max(140, (size.height - 384) / ArcanaTarot.ratio))).rounded(.down), height = ArcanaTarot.height(width)
        VStack(spacing: 0) {
            ZStack {
                Image("arcana-sun").resizable().interpolation(.high).frame(width: height * 1.62, height: height * 1.62)
                    .mask { LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 0.83)], startPoint: .top, endPoint: .bottom) }
                    .offset(y: -14).frame(width: size.width, height: height).zIndex(-9).allowsHitTesting(false).accessibilityHidden(true)
                ForEach(neighbours, id: \.deck.id) { neighbour in
                    let far = CGFloat(abs(neighbour.place)), side = CGFloat(neighbour.place.signum())
                    LookDeckButton(deck: neighbour.deck, model: model) { ArcanaDeckCard(tile: neighbour.deck.tile, number: neighbour.number, width: (width * 0.68).rounded(.down), bare: true) }
                        .rotationEffect(.degrees(Double(side) * (far == 1 ? 8 : 15)))
                        .offset(x: side * (far == 1 ? width * 0.56 : width * 0.86), y: far == 1 ? height * 0.05 : height * 0.13)
                        .zIndex(-Double(far))
                        // Each of them lies in its row below as well.
                        .accessibilityHidden(true)
                }
                LookDeckButton(deck: open, model: model) {
                    let covered = ArcanaTarot.covered(open.tile.name, width: width, swap: false)
                    ArcanaTarot(name: open.tile.commander, title: open.tile.name, width: width, choice: open.tile.art, foot: 34 + covered)
                        .overlay(alignment: .top) { ArcanaPips(colors: open.tile.colors, size: 18).frame(height: ArcanaTarot.window(width).maxY - covered - 7, alignment: .bottom) }
                }
                .id(open.id)
                .offset(x: reduceMotion ? 0 : pull * 0.35).rotationEffect(.degrees(reduceMotion ? 0 : pull * 0.02))
                .transition(.opacity)
            }
            .disabled(swiped || pull != 0)
            .frame(width: size.width, height: height)
            .contentShape(Rectangle())
            .simultaneousGesture(swipe, including: model.turn == nil ? .subviews : .all)
            .accessibilityAdjustableAction { turn($0 == .increment ? 1 : -1) }
            .padding(.top, 2)
            facts.padding(.horizontal, 16).padding(.top, 9)
            if model.play != nil || model.edit != nil || model.tools != nil {
                HStack(spacing: 8) {
                    model.tools?.fixedSize()
                    model.edit.frame(maxWidth: 96)
                    model.play
                }
                .frame(height: 48).padding(.horizontal, 14).padding(.top, 7)
            }
        }
        .padding(.bottom, 8)
    }

    /// Left draws the next card, right the one before.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 14)
            .updating($pull) { value, pull, _ in
                if pull != 0 || abs(value.translation.width) > abs(value.translation.height) * 1.4 { pull = value.translation.width }
            }
            .onEnded { value in
                let way = value.translation.width, reach = value.predictedEndTranslation.width
                guard abs(way) > abs(value.translation.height) * 1.4 else { return }
                swiped = true
                Task { try? await Task.sleep(for: .milliseconds(250)); swiped = false }
                if abs(way) > 44 || abs(reach) > 130 { turn(way < 0 ? 1 : -1) }
            }
    }

    private func turn(_ step: Int) {
        guard let turn = model.turn, decks.count > 1, let at = decks.firstIndex(where: { $0.id == open.id }) else { return }
        GameAudio.shared.play(.uiTap)
        GameHaptics.selection()
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) { turn(decks[(at + step + decks.count) % decks.count]) }
    }

    /// "Playing", its record and its bracket: one line, or two when they are long.
    private var facts: some View {
        let words = [open.tile.tag, open.tile.detail, open.tile.bracket?.title].compactMap(\.self)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { fact(words) }
            VStack(spacing: 3) { HStack(spacing: 8) { fact(Array(words.dropLast())) }; HStack { fact(words.suffix(1)) } }
            VStack(spacing: 3) { ForEach(words, id: \.self) { fact([$0]).lineLimit(1).truncationMode(.tail) } }
        }
        .font(ArcanaStyle.font(.text, 15)).foregroundStyle(Color(hex: ArcanaStyle.cloth)).lineLimit(1)
        .shadow(color: Color(hex: ArcanaStyle.night), radius: 2)
        .accessibilityHidden(true)
    }

    private func fact(_ words: [String]) -> some View {
        ForEach(Array(words.enumerated()), id: \.offset) { index, word in
            if index > 0 { ArcanaStar().fill(Color(hex: ArcanaStyle.foilLight)).frame(width: 9, height: 9) }
            Text(word).foregroundStyle(Color(hex: word == open.tile.tag ? ArcanaStyle.foilLight : ArcanaStyle.cloth))
        }
    }

    private struct Neighbour { let place: Int, deck: LookDeck, number: Int }
    /// The next two decks and the two before, as far as there are others.
    private var neighbours: [Neighbour] {
        guard let at = decks.firstIndex(where: { $0.id == open.id }) else { return [] }
        let others = decks.count - 1
        return [-2, 2, -1, 1].prefix(4).filter { place in others >= (place == 1 ? 1 : place == -1 ? 2 : place == 2 ? 3 : 4) }.map { place in
            let index = (at + place + 2 * decks.count) % decks.count
            return Neighbour(place: place, deck: decks[index], number: index + 1)
        }
    }
}

// MARK: A deck

/// A deck as a small tarot card of ivory: its number, its commander under a gold arch, its colours and its name. Everything but the art,
/// the colours and the words is one picture for all cards of a size.
struct ArcanaDeckCard: View {
    let tile: LookDeckTileModel
    let number: Int
    let width: CGFloat
    /// Half hidden behind another card: no words that could only be read in part, the art down to its foot.
    var bare = false
    @Environment(\.displayScale) private var scale

    static func height(_ width: CGFloat) -> CGFloat { (width * 1.6).rounded() }

    var body: some View {
        let plan = ArcanaArt.CardPlan(width: width, bare: bare), room = width - 20
        ZStack(alignment: .top) {
            ArenaArt(name: tile.commander ?? "", colors: tile.colors, variant: .board, focus: 0.12, art: tile.art)
                .frame(width: plan.window.width, height: plan.window.height).offset(y: plan.window.minY)
            Image(uiImage: ArcanaArt.tarotCard(plan, scale: scale)).padding(-ArcanaArt.buttonEdge)
            if !bare { words(plan, room) }
        }
        .frame(width: width, height: plan.height)
    }

    @ViewBuilder private func words(_ plan: ArcanaArt.CardPlan, _ room: CGFloat) -> some View {
        let name = nameFont(room)
        ZStack(alignment: .top) {
            Group {
                if let tag = tile.tag {
                    Text(tag).font(ArcanaStyle.font(.text, 13)).foregroundStyle(Color(hex: ArcanaStyle.deepCoral)).minimumScaleFactor(0.9)
                } else {
                    Text(Self.roman(number)).font(ArcanaStyle.font(.number, 14)).foregroundStyle(ArcanaStyle.inkColor)
                }
            }
            .lineLimit(1).frame(width: room, height: 17).offset(y: 8)
            ArcanaPips(colors: tile.colors, size: max(15, width * 0.14)).offset(y: plan.window.maxY - max(15, width * 0.14) / 2)
            Text(ArcanaStyle.curly(tile.name)).font(name.font).foregroundStyle(ArcanaStyle.inkColor).lineLimit(name.lines).multilineTextAlignment(.center)
                .frame(width: room, height: 51).offset(y: plan.window.maxY + 7.5)
        }
        .frame(width: width, height: plan.height, alignment: .top)
    }

    /// Two lines of at least 13 points; what can't be written so in Elsie is set in the narrow face, the longest over three.
    private func nameFont(_ room: CGFloat) -> (font: Font, lines: Int) {
        let size = min(17, max(14, width * 0.135))
        if ArcanaArt.width(tile.name, .word, 13) <= room * 1.75 { return (ArcanaStyle.wordFont(tile.name, .word, size, room: room), 2) }
        return ArcanaArt.width(tile.name, .name, 15) <= room * 1.6 ? (ArcanaStyle.font(.name, 15), 2) : (ArcanaStyle.font(.name, 13), 3)
    }

    static func roman(_ number: Int) -> String {
        var rest = number, text = ""
        for (value, letters) in [(100, "C"), (90, "XC"), (50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")] {
            while rest >= value { text += letters; rest -= value }
        }
        return text
    }
}

/// A deck's colours, painted once for each set of them: on a page of decks the live ones would cost a filter and a shadow each.
struct ArcanaPips: View {
    let colors: [String]
    let size: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        if let picture = ArcanaArt.pips(colors, size: size.rounded(), scale: scale) { Image(uiImage: picture).padding(-4).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

extension ArcanaArt {
    /// The measures of a deck's card.
    struct CardPlan: Hashable {
        let width: CGFloat
        var bare = false
        var height: CGFloat { ArcanaDeckCard.height(width) }
        var window: CGRect { CGRect(x: 8, y: 26, width: width - 16, height: (height - 26 - (bare ? 9 : 64)).rounded()) }
    }

    @MainActor static func pips(_ colors: [String], size: CGFloat, scale: CGFloat) -> UIImage? {
        let shown = colors == DeckStudioDeckColors.unknown ? colors : ["W", "U", "B", "R", "G"].filter(colors.contains), key = "\(shown)|\(size)|\(scale)"
        if let kept = pipCache[key] { return kept }
        let renderer = ImageRenderer(content: ArenaPips(colors: shown, size: size).padding(4))
        renderer.scale = scale
        // Five colours make 32 sets, at three sizes at the most.
        pipCache[key] = renderer.uiImage
        return pipCache[key]
    }
    @MainActor private static var pipCache: [String: UIImage] = [:]

    /// The ivory card: an ink and a foil line, a star on either side of its number, an arched window cut out and edged in foil.
    static func tarotCard(_ plan: CardPlan, scale: CGFloat) -> UIImage {
        made(plan.bare ? "tarot|bare" : "tarot", CGSize(width: plan.width, height: plan.height), edge: buttonEdge, scale: scale) { cg in
            let box = CGRect(x: 0, y: 0, width: plan.width, height: plan.height), outer = rounded(box, 7)
            cg.saveGState()
            shadow(cg, y: 4, blur: 8, .arcana(ArcanaStyle.shade, 0.6), scale: scale)
            UIColor.arcana(0xFFFDF7).setFill()
            outer.fill()
            cg.restoreGState()
            fill(outer, [.arcana(0xFFFDF7), .arcana(0xF3E8D3)], [0, 1], from: .zero, to: CGPoint(x: plan.width * 0.4, y: plan.height), in: cg)
            let line = rounded(box.insetBy(dx: 4, dy: 4), 4.5)
            UIColor.arcana(ArcanaStyle.ink).setStroke()
            line.lineWidth = 1.25
            line.stroke()

            let window = arch(plan.window, foot: 2)
            foil(arch(plan.window.insetBy(dx: -1.75, dy: -1.75), foot: 3), in: cg)
            cg.setBlendMode(.clear)
            window.fill()
            cg.setBlendMode(.normal)
            UIColor.arcana(ArcanaStyle.ink, 0.8).setStroke()
            window.lineWidth = 0.75
            window.stroke()

            // The corners over the arch, as on every card of the pack.
            UIColor.arcana(0xC79A3A).setFill()
            for x in [plan.window.minX + 5, plan.window.maxX - 5] {
                let star = UIBezierPath(cgPath: ArcanaStar().path(in: CGRect(x: x - 5, y: plan.window.minY + 1, width: 10, height: 10)).cgPath)
                star.fill()
            }
        }
    }
}

// MARK: The cloth

/// The midnight cloth, lying on the paper with a gold hem. Still.
struct ArcanaCloth: View {
    let width: CGFloat
    /// A runner has a hem at its foot as well.
    var runner = false

    var body: some View {
        GeometryReader { proxy in
            let piece = width * 140 / 390
            ZStack(alignment: .top) {
                Color(hex: 0x1B2A63)
                VStack(spacing: 0) {
                    ForEach(0..<max(1, Int((proxy.size.height / piece).rounded(.up))), id: \.self) { _ in Image("arcana-table-cloth").resizable().frame(width: width, height: piece) }
                }
                .frame(height: proxy.size.height, alignment: .top)
                RadialGradient(colors: [Color(hex: 0x9FB6FF, opacity: 0.2), Color(hex: 0x0A1240, opacity: 0.5)], center: UnitPoint(x: 0.5, y: 0.28), startRadius: 0, endRadius: max(320, proxy.size.height * 0.75))
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .clipShape(ArcanaHem(closed: true, runner: runner))
            .overlay { ArcanaHem(closed: false, runner: runner).stroke(Color(hex: ArcanaStyle.foil), lineWidth: 2.25) }
            .overlay { ArcanaHem(closed: false).stroke(Color(hex: ArcanaStyle.foil, opacity: 0.8), style: StrokeStyle(lineWidth: 1, dash: [5, 3])).offset(y: 5) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The upper edge of a cloth that hangs a little in the middle.
struct ArcanaHem: Shape {
    let closed: Bool
    var runner = false

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX - 2, y: rect.minY + 1.5))
            path.addQuadCurve(to: CGPoint(x: rect.maxX + 2, y: rect.minY + 1.5), control: CGPoint(x: rect.midX, y: rect.minY + 11))
            if closed {
                path.addLine(to: CGPoint(x: rect.maxX + 2, y: rect.maxY - (runner ? 11 : 0)))
                if runner { path.addQuadCurve(to: CGPoint(x: rect.minX - 2, y: rect.maxY - 11), control: CGPoint(x: rect.midX, y: rect.maxY + 7)) } else { path.addLine(to: CGPoint(x: rect.minX - 2, y: rect.maxY)) }
                path.closeSubpath()
            } else if runner {
                path.move(to: CGPoint(x: rect.minX - 2, y: rect.maxY - 11))
                path.addQuadCurve(to: CGPoint(x: rect.maxX + 2, y: rect.maxY - 11), control: CGPoint(x: rect.midX, y: rect.maxY + 7))
            }
        }
    }
}
