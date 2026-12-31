import SwiftUI

// Your decks as an arcade above the clouds: a deck is a gateway into its commander's world. The open one is the great gate with its
// steps; the others stand below it, three arches to a storey, like an aqueduct.

struct GateDecksPage: View {
    let model: LookDecksModel
    let size: CGSize
    @Environment(\.magicReduceMotion) private var reduceMotion

    private static let top = "gate.great"

    var body: some View {
        let open = model.open, storeys = storeys
        VStack(spacing: 0) {
            if model.place == .chooser { head }
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        GateGreatGate(model: model, deck: open, size: size).id(Self.top)
                        controls
                        model.notice.padding(.horizontal, 16)
                        LazyVStack(spacing: 0) {
                            ForEach(storeys) { storey in
                                if let title = storey.title { GateHead(title: title, count: storey.count).padding(.horizontal, 20).frame(height: 37) }
                                GateStorey(decks: storey.decks, model: model, width: size.width)
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
                // The deck you touch goes up to the great gate: follow it there.
                .onChange(of: open?.id) { _, _ in withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { reader.scrollTo(Self.top, anchor: .top) } }
            }
        }
    }

    /// The chooser has no page head over it, so it brings its own sky and lintel.
    private var head: some View {
        HStack { GateTitle(text: model.title, size: 30).accessibilityAddTraits(.isHeader); Spacer(minLength: 8); model.close }
            .padding(.leading, 20).padding(.trailing, 10).frame(height: ArenaMenuStyle.barHeight)
            .background { if !LookSkin.night { GateSky() } }
            .zIndex(1)
    }

    @ViewBuilder private var controls: some View {
        if model.search != nil || !model.filters.isEmpty {
            VStack(spacing: 0) {
                if model.search != nil { HStack(spacing: 8) {
                        model.search.background { if !LookSkin.night { Capsule().fill(Color(hex: 0xFBF5EA)).overlay(Capsule().strokeBorder(GateStyle.stoneSide.opacity(0.7), lineWidth: 1)) } }
                        model.narrow
                    }
                    .padding(.horizontal, 16) }
                if !model.filters.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: size.width < 385 ? 20 : max(12, (size.width - 330) / 4.4)) { ForEach(model.filters) { option in LookOptionButton(option: option) { GateWord(title: option.title, on: option.on, size: 15) } } }.padding(.horizontal, 20)
                    }
                    .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize, axes: .horizontal).padding(.top, 4)
                }
            }
            .padding(.top, 8).padding(.bottom, 2)
        }
    }

    // MARK: Three to a storey

    private struct Storey: Identifiable { let id: String; let title: String?; let count: Int; let decks: [LookDeck] }

    /// The open deck stands in the great gate, not here as well. With no other deck one storey still stands, open to the sky.
    private var storeys: [Storey] {
        let rows = model.groups.flatMap { group in
            let decks = group.decks.filter { !$0.tile.chosen }
            return stride(from: 0, to: decks.count, by: 3).map { at in
                Storey(id: "\(group.id).\(at)", title: at == 0 ? group.title : nil, count: group.decks.count, decks: Array(decks[at..<min(at + 3, decks.count)]))
            }
        }
        return rows.isEmpty && model.open != nil ? [Storey(id: "sky", title: nil, count: 0, decks: [])] : rows
    }
}

// MARK: The open deck

/// The great gate at the head of its steps, light falling down them over the deck's name; its controls on the lowest step.
struct GateGreatGate: View {
    let model: LookDecksModel
    let deck: LookDeck?
    let size: CGSize

    /// The page head's lintel hangs a little over the top of the scene; the keystone stays clear of it.
    private static let under: CGFloat = 6

    private var wide: CGFloat { max(size.width, min(size.width * 1.24, size.height * 0.3 / GatePainting.floor)) }
    private var floor: CGFloat { wide * GatePainting.floor }
    private var controls: Bool { model.play != nil || model.edit != nil || model.tools != nil }
    private var height: CGFloat { min(wide * 0.8, floor + 62 + (controls ? 56 : 8)) + Self.under }

    var body: some View {
        ZStack(alignment: .top) {
            if let deck {
                LookDeckButton(deck: deck, model: model) { face(deck) }
            } else {
                GateLight(radius: wide * GatePainting.radius, floor: floor - wide * GatePainting.middle.y).padding(.top, wide * (GatePainting.middle.y - GatePainting.radius))
            }
        }
        .frame(width: size.width, height: height - Self.under, alignment: .top)
        .padding(.top, Self.under)
        .background(alignment: .top) { GatePainting(width: size.width, wide: wide, floor: floor + Self.under) }
        .clipped()
        .overlay(alignment: .top) {
            HStack { model.importDeck; Spacer(minLength: 0); model.newDeck }.padding(.horizontal, 12).padding(.top, 9)
        }
        .overlay(alignment: .bottom) {
            if controls { HStack(spacing: 8) { model.tools; model.edit; model.play }.frame(height: 46).padding(.horizontal, 14).padding(.bottom, 8) }
        }
        .overlay(alignment: .bottom) { GateLintel().offset(y: 7) }
        .zIndex(1)
    }

    private func face(_ deck: LookDeck) -> some View {
        let tile = deck.tile, radius = wide * GatePainting.radius
        return VStack(spacing: 0) {
            GateArt(name: tile.commander, art: tile.art) { picture in
                GateOpening(picture: picture, radius: radius, floor: floor - wide * GatePainting.middle.y)
            }
            .padding(.top, wide * (GatePainting.middle.y - GatePainting.radius))
            VStack(spacing: 2) {
                Text(tile.name).font(GateStyle.font(.title, size: 29)).lineLimit(1).minimumScaleFactor(0.55)
                HStack(spacing: 8) {
                    ArenaPips(colors: tile.colors, size: 17)
                    Text(line(tile)).font(GateStyle.font(.label, size: 14)).lineLimit(1).minimumScaleFactor(13 / 14)
                }
            }
            .foregroundStyle(GateStyle.ink)
            .padding(.horizontal, 16).padding(.top, 5).frame(height: 62, alignment: .top)
        }
        .frame(width: size.width)
    }

    private func line(_ tile: LookDeckTileModel) -> String {
        [tile.tag, tile.bracket.map { "\($0.rawValue) \($0.name)" }, tile.detail].compactMap(\.self).joined(separator: " · ")
    }
}

// MARK: The others

/// One storey of the aqueduct. The stone is one picture with three openings; the art stands behind it, so no picture is cut or
/// blurred while the page moves. An arch without a deck looks out on the sky.
struct GateStorey: View {
    /// The picture is this much higher than half its width.
    private static let tall: CGFloat = 0.535

    let decks: [LookDeck]
    let model: LookDecksModel
    let width: CGFloat

    /// Measures of the picture, as shares of its width.
    private static let middles: [CGFloat] = [0.2038, 0.4992, 0.7962]
    private static let opening = CGRect(x: 0, y: 0.058, width: 0.232, height: 0.312), ledge: CGFloat = 0.391, pitch: CGFloat = 0.29

    var body: some View {
        let height = width * Self.tall
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(hex: 0x86B6EE), Color(hex: 0xBCD3F2), Color(hex: 0xFBE3CF)], startPoint: .top, endPoint: .bottom).padding(.bottom, height * 0.28)
            ForEach(Array(decks.enumerated()), id: \.element.id) { at, deck in
                LookDeckButton(deck: deck, model: model) { world(deck) }.position(x: width * Self.middles[at], y: height / 2)
            }
            Image("gate-tier").resizable().interpolation(.high).frame(width: width, height: height).allowsHitTesting(false)
            ForEach(Array(decks.enumerated()), id: \.element.id) { at, deck in
                words(deck.tile).position(x: width * Self.middles[at], y: height / 2)
            }
            .allowsHitTesting(false)
        }
        .frame(width: width, height: height)
        .accessibilityElement(children: .contain)
    }

    /// The view through the arch, a little larger than its opening. A deck that needs fixes has its doors drawn to.
    private func world(_ deck: LookDeck) -> some View {
        let wide = width * Self.opening.width + 12, tall = width * Self.opening.height + 12
        return VStack(spacing: 0) {
            ArenaArt(name: deck.tile.commander ?? "", colors: deck.tile.colors, variant: .board, focus: 0.15, art: deck.tile.art)
                .frame(width: wide, height: tall)
                .overlay { if shut(deck.tile) { doors(wide: wide, tall: tall) } }
                .clipped()
                .padding(.top, width * Self.opening.minY - 6)
            Spacer(minLength: 0)
        }
        .frame(width: width * Self.pitch, height: width * Self.tall)
    }

    private func doors(wide: CGFloat, tall: CGFloat) -> some View {
        HStack(spacing: wide * 0.16) {
            ForEach([false, true], id: \.self) { right in
                Image("gate-doors").resizable().frame(width: wide, height: tall).frame(width: wide / 2, alignment: right ? .trailing : .leading).clipped()
            }
        }
    }

    private func shut(_ tile: LookDeckTileModel) -> Bool { tile.tag == String(localized: "Needs fixes") }

    /// The name is cut into the ledge; the colours stand on it.
    private func words(_ tile: LookDeckTileModel) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if let tag = tile.tag {
                Text(tag).font(GateStyle.font(.label, size: 13)).foregroundStyle(Color(hex: 0xFFE08A)).lineLimit(1).padding(.horizontal, 9).frame(height: 21)
                    .background(GatePlate().fill(GateStyle.navy).overlay(GatePlate().stroke(Color(hex: 0xF0C25C), lineWidth: 1))).padding(.bottom, 3)
            }
            ArenaPips(colors: tile.colors, size: 15).padding(.bottom, width * (Self.ledge - Self.opening.maxY) + 3)
            Text(tile.name).font(GateStyle.font(.title, size: 15)).foregroundStyle(GateStyle.ink).shadow(color: .white.opacity(0.95), radius: 0, y: 1)
                .lineLimit(3).minimumScaleFactor(11 / 15).multilineTextAlignment(.center)
                .padding(.top, 5).frame(width: width * Self.pitch - 6, height: width * (Self.tall - Self.ledge), alignment: .top)
        }
        .frame(width: width * Self.pitch, height: width * Self.tall)
        .accessibilityHidden(true)
    }
}

// MARK: Stone

/// The course of stone a storey ends in: the foot of the picture behind every page head.
struct GateLintel: View {
    var body: some View {
        Color.clear.frame(height: 11).overlay(alignment: .bottom) { Image("gate-head").resizable().frame(height: 150) }.clipped()
            .shadow(color: GateStyle.shadow.opacity(0.35), radius: 3, y: 2)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The great gate before the open sky, light falling from it down the steps. The painting is 1 wide and 0.8 high; its opening is a disc
/// cut by the floor. Its floor stands `floor` below the top of the frame; the few points
/// of sky over the keystone can be turned over to fill as many more above.
struct GatePainting: View {
    static let middle = CGPoint(x: 0.4964, y: 0.2916), radius: CGFloat = 0.1745, floor: CGFloat = 0.4605

    let width: CGFloat, wide: CGFloat, floor: CGFloat

    var body: some View {
        let top = floor - wide * Self.floor
        ZStack(alignment: .top) {
            if top > 0 { painting.scaleEffect(y: -1).frame(height: top + 1, alignment: .bottom).clipped() }
            painting.padding(.top, max(0, top)).offset(y: min(0, top))
            EllipticalGradient(stops: [.init(color: Color(hex: 0xFFF9E6), location: 0), .init(color: Color(hex: 0xFFF6DC, opacity: 0.75), location: 0.5), .init(color: Color(hex: 0xFFF3D0, opacity: 0), location: 1)], center: .center)
                .frame(width: min(wide, width * 1.3) * 1.05, height: 130).frame(height: 102, alignment: .bottom).clipped()
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3)], startPoint: .top, endPoint: .bottom)).padding(.top, floor)
        }
        .frame(width: width, alignment: .top)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var painting: some View {
        Image("gate-great").resizable().interpolation(.high).frame(width: wide, height: wide * 0.8).offset(x: wide * (0.5 - Self.middle.x))
    }
}

/// An open gate nobody stands in yet.
struct GateLight: View {
    let radius: CGFloat, floor: CGFloat

    var body: some View {
        Circle().fill(RadialGradient(colors: [.white, Color(hex: 0xFFF0B8)], center: .center, startRadius: 0, endRadius: radius))
            .frame(width: 2 * radius, height: 2 * radius).frame(height: radius + floor, alignment: .top).clipped().accessibilityHidden(true)
    }
}
