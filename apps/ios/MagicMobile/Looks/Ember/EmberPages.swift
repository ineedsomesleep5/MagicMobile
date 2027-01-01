import SwiftUI

// This look's own pages (LookPages.swift): a deck, a level, a way to play, a trophy, all are the plate of the board.

// MARK: Your decks

/// Two plates a row on the night table. The open deck has the gold rim and light behind it, and its buttons stand along the foot.
struct EmberDecksPage: View {
    let model: LookDecksModel
    let size: CGSize

    private var library: Bool { model.place == .library }
    private var columns: Int { size.width > 560 ? 4 : 2 }
    private var slot: CGFloat { (size.width - 20) / CGFloat(columns) }

    var body: some View {
        let open = library ? model.open : nil
        VStack(spacing: 0) {
            if !library {
                HStack(spacing: 10) {
                    EmberTitle(text: model.title, size: 29).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    model.newDeck
                    model.close
                }
                .padding(.leading, 20).padding(.trailing, 12).frame(height: 58)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    if library { controls }
                    model.notice.padding(.horizontal, 20)
                    ForEach(Array(model.groups.enumerated()), id: \.element.id) { index, group in
                        if let title = group.title { LookHead(title: title, count: group.decks.count).padding(.horizontal, 20).padding(.top, index == 0 ? 10 : 26) }
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(slot), spacing: 0), count: columns), spacing: 20) {
                            ForEach(group.decks) { deck in
                                LookDeckButton(deck: deck, model: model) {
                                    EmberDeckPlate(model: deck.tile, width: slot * 0.86).padding(.top, slot * 0.17).frame(width: slot)
                                }
                            }
                        }
                        .padding(.horizontal, 10)
                    }
                }
                .padding(.bottom, open == nil ? 50 : 20)
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately).scrollClipDisabled()
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.018), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom).padding(.horizontal, -30).padding(.bottom, -90))
            if let open { foot(open.tile) }
        }
    }

    private func foot(_ deck: LookDeckTileModel) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                EmberLine(text: deck.name, size: 20, edge: 0.12).frame(maxWidth: .infinity, alignment: .leading)
                model.tools
            }
            HStack(spacing: 12) {
                model.edit.frame(maxWidth: .infinity)
                model.play.frame(maxWidth: .infinity)
            }
            .frame(height: 54)
        }
        .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 24)
        .background {
            LinearGradient(stops: [.init(color: Color(hex: 0x0A0610, opacity: 0), location: 0), .init(color: Color(hex: 0x0A0610, opacity: 0.94), location: 0.24), .init(color: Color(hex: 0x0A0610), location: 1)], startPoint: .top, endPoint: .bottom)
                .padding(.top, -26).padding(.bottom, -40).allowsHitTesting(false)
        }
    }

    private var controls: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                model.search
                model.narrow
                model.importDeck
            }
            .padding(.horizontal, 18)
            HStack(spacing: 0) {
                ScrollView(.horizontal) { HStack(spacing: 20) { ForEach(model.filters) { filter($0) } }.padding(.horizontal, 20) }.scrollIndicators(.hidden)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
                model.newDeck.padding(.trailing, 16)
            }
            .frame(height: 50)
        }
        .padding(.top, 12)
    }

    private func filter(_ option: LookOption) -> some View {
        LookOptionButton(option: option) { LookWord(title: option.title, on: option.on, size: 17).fixedSize() }
    }
}

// MARK: The head of a page that starts a game

/// The duelling circle: somebody in the blue dark above the seam, you below it in firelight.
struct EmberStage: View {
    let model: LookStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View {
        if let deck = model.deck { duel(deck) } else { alone }
    }

    private func duel(_ deck: LookDeckTileModel) -> some View {
        let room = size.height - top, ribbon = CGSize(width: min(size.width * 0.74, 330), height: 54)
        let theirs = min(74, room * 0.2), seam = top + 8 + theirs * 1.107 + 12
        let wide = min(170, (size.height - seam - 34 - ribbon.height * 0.62) / 1.37), high = wide * 124 / 112, mine = size.height - ribbon.height * 0.66 - high - 2
        return ZStack(alignment: .topLeading) {
            EmberCircle(size: size, seam: seam)
            EmberUnknown(width: theirs).offset(x: (size.width - theirs) / 2, y: top + 8)
            EllipticalGradient(colors: [Color(hex: 0xFF7A22, opacity: 0.5), Color(hex: 0xFF7A22, opacity: 0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                .frame(width: wide * 2.3, height: high * 1.7).offset(x: size.width / 2 - wide * 1.15, y: mine - high * 0.35).allowsHitTesting(false)
            EmberSeatFace(commander: deck.commander, initial: String(deck.name.prefix(1)), mine: true, width: wide, art: deck.art).offset(x: (size.width - wide) / 2, y: mine)
            EmberRibbon(text: model.name, size: ribbon, letters: 23).offset(x: (size.width - ribbon.width) / 2, y: size.height - ribbon.height + 2)
            Text(model.name).font(EmberStyle.font(.label, 13)).opacity(0.01).accessibilityAddTraits(.isHeader).accessibilityIdentifier("play.deck.name").frame(width: 200, alignment: .leading).offset(x: 20, y: size.height - 40).allowsHitTesting(false)
            let side = (size.width - wide) / 2, middle = mine + high * 0.56
            LookStageButton(role: .bracket, model: model) {
                VStack(spacing: 9) {
                    ArenaPips(colors: deck.colors, size: deck.colors.count > 3 ? 15 : 18)
                    if let bracket = deck.bracket { EmberLine(text: bracket.name, size: 15, fill: .plain(0xFFD98F), edge: 0.13, align: .center) }
                }
                .frame(width: side - 14, height: 56)
            }
            .offset(x: 7, y: middle - 28)
            LookStageButton(role: .change, model: model) { EmberIconFace(symbol: "arrow.left.arrow.right", size: 46).frame(width: side - 14, height: 56) }
                .offset(x: size.width - side + 7, y: middle - 28)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// A page without a deck: its own figure in the circle, and its name.
    private var alone: some View {
        let ribbon = CGSize(width: min(size.width * 0.8, 350), height: 58)
        return ZStack(alignment: .topLeading) {
            EmberCircle(size: size, seam: size.height * 0.56)
            EmberHero(commander: model.art.commander, colors: model.art.colors, size: size, foot: size.height - ribbon.height * 0.55, high: size.height - top - ribbon.height * 0.55 - 8, shipped: model.art.shipped.flatMap { $0.card == nil ? $0.asset : nil })
            EmberRibbon(text: model.name, size: ribbon, letters: 25).offset(x: (size.width - ribbon.width) / 2, y: size.height - ribbon.height)
            Text(model.name).font(EmberStyle.font(.label, 13)).opacity(0.01).accessibilityAddTraits(.isHeader).accessibilityIdentifier("play.deck.name").offset(x: 20, y: size.height - 40).allowsHitTesting(false)
            LookStageButton(role: .change, model: model) { EmberIconFace(symbol: "arrow.left.arrow.right", size: 46) }.offset(x: size.width - 64, y: size.height - ribbon.height - 56)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// The painted circle with its seam on one line, running out into the page's own floor.
struct EmberCircle: View {
    let size: CGSize
    let seam: CGFloat

    var body: some View {
        let high = max(size.width * 1848 / 854, (size.height - seam) / 0.53, seam / 0.468), wide = high * 854 / 1848
        Image("ember-pit").resizable().frame(width: wide, height: high).offset(x: (size.width - wide) / 2, y: seam - high * 0.47)
            .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
            .overlay(LinearGradient(colors: [Color(hex: 0x0A0610, opacity: 0.45), Color(hex: 0x0A0610, opacity: 0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35)))
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Whoever you will meet: a dark shape in a cold arch.
struct EmberUnknown: View {
    let width: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        let unit = width / 112
        Image(uiImage: EmberPictures.kept("unknown|\(width)|\(scale)") {
            EmberPictures.draw(CGSize(width: 124 * unit, height: 136 * unit), scale: scale) { cg in
                cg.scaleBy(x: unit, y: unit); cg.translateBy(x: 6, y: 6)
                cg.saveGState(); cg.setShadow(offset: CGSize(width: 0, height: 3), blur: 8, color: EmberStyle.cg(0x03010A, 0.8)); cg.ember(stroke: EmberArch.frame, EmberStyle.ink, 4); cg.restoreGState()
                cg.ember(fill: EmberArch.frame, [0xE6F4F4, 0x8FB2B8, 0x2F4E58], [0, 0.45, 1], from: CGPoint(x: 20, y: 6), to: CGPoint(x: 60, y: 120))
                cg.ember(fill: EmberArch.glass, [0x1A5A72, 0x0B2A38], from: CGPoint(x: 0, y: 15), to: CGPoint(x: 0, y: 110)); cg.ember(stroke: EmberArch.glass, EmberStyle.ink, 2.6)
                cg.saveGState(); cg.addPath(EmberArch.glass); cg.clip()
                cg.ember(fill: EmberPath.make("M56 32Q76 32 76 54Q76 66 69 73Q91 81 94 112H18Q21 81 43 73Q36 66 36 54Q36 32 56 32Z"), 0x06151F)
                cg.restoreGState()
                let mark = EmberLetters.line("?", size: 46, middle: CGPoint(x: 56, y: 66))
                cg.ember(stroke: mark, EmberStyle.ink, 6); cg.ember(fill: mark, 0x9FE6FF)
            }
        })
        .frame(width: width, height: width * 124 / 112).accessibilityHidden(true)
    }
}

// MARK: One of several

/// A way to play is a plate with the light behind the chosen one; a level is a plate one presses.
struct EmberChoice: View {
    let kind: LookChoice.Kind
    let options: [LookOption]

    var body: some View {
        switch kind {
        case .mode: modes
        case .level: levels
        }
    }

    private var modes: some View {
        GeometryReader { proxy in
            let count = CGFloat(max(options.count, 1)), wide = min(92, max(80, (proxy.size.width - 24) / count - 12)), slides = (wide + 12) * count + 24 > proxy.size.width + 1
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(options) { option in
                            LookOptionButton(option: option) {
                                EmberPageTile(name: option.title, commander: option.art?.card, shipped: option.art?.card == nil ? option.art?.asset : nil, width: wide, gold: option.on, bare: true)
                                    .background {
                                        if option.on { EmberGlow(outline: .tile, size: CGSize(width: wide.rounded(), height: (wide * 1.25).rounded()), kind: .glow(blur: 17, spread: 3), color: Color(hex: 0xFFB23E, opacity: 0.85)) }
                                    }
                                    .brightness(option.on ? 0 : -0.1)
                            }
                            .id(option.id)
                        }
                    }
                    .padding(.horizontal, 18).frame(minWidth: proxy.size.width).frame(height: 118, alignment: .bottom)
                }
                .scrollIndicators(.hidden).scrollClipDisabled().scrollDisabled(!slides)
                .onAppear { if slides, let on = options.first(where: \.on) { reader.scrollTo(on.id, anchor: .center) } }
            }
        }
        .frame(height: 118)
    }

    private var levels: some View {
        HStack(spacing: 10) {
            ForEach(options) { option in
                LookOptionButton(option: option) {
                    EmberPlate(cut: 11, rim: 3.5, fill: option.on ? EmberStyle.orangeFill : EmberStyle.quietFill, gloss: option.on ? 0.17 : 0.08, foot: 3)
                        .overlay { EmberLine(text: option.title, size: 19, fill: .plain(option.on ? 0xFFF8E6 : 0xE6CDB0), edge: 0.12, align: .center).padding(.horizontal, 8) }
                        .frame(height: 48).frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: Ranked and your profile

/// Your emblem over the duelling circle, its name in gold, your steps as diamonds, and Play.
struct EmberRankStage: View {
    let model: LookRankModel

    var body: some View {
        VStack(spacing: 0) {
            RankBadge(position: model.position, size: 212, showsPips: false, unplaced: model.placing)
                .background { RadialGradient(colors: [Color(hex: 0xFFB23E, opacity: 0.5), Color(hex: 0xFFB23E, opacity: 0)], center: .center, startRadius: 30, endRadius: 190).frame(width: 380, height: 380) }
                .frame(height: 222)
            EmberLine(text: model.title, size: 46, fill: .gold, edge: 0.13, align: .center).frame(height: 54).accessibilityAddTraits(.isHeader)
            steps.padding(.top, 12)
            Text(model.next).font(EmberStyle.font(.label, 17, .bold)).foregroundStyle(EmberStyle.text).emberEdge(0.8).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center).padding(.top, 10)
            model.play.frame(width: 262, height: 72).padding(.top, 16)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(model.record).foregroundStyle(EmberStyle.text)
                Spacer(minLength: 0)
                Text(model.season).foregroundStyle(Color(hex: 0xCFE8F5))
            }
            .font(EmberStyle.font(.label, 16, .heavy)).lineLimit(1).minimumScaleFactor(13 / 16).padding(.top, 20)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var steps: some View {
        if model.placing || model.position.tier == .mythic {
            EmberBar(share: model.share, tint: Color(hex: 0xFFC247)).frame(width: 220)
        } else {
            HStack(spacing: 14) { ForEach(0..<RankPosition.pipsPerDivision, id: \.self) { EmberStep(lit: $0 < model.position.pips).frame(width: 27, height: 27) } }.accessibilityHidden(true)
        }
    }
}

/// A step of a division: a diamond, lit or empty.
struct EmberStep: View {
    let lit: Bool

    var body: some View {
        let shape = Diamond()
        shape.fill(lit ? EmberStyle.blend([0xFFD873, 0xF0610F]) : EmberStyle.blend([0x1A1020, 0x1A1020]))
            .overlay { shape.inset(by: 2.6).stroke(lit ? EmberStyle.blend([0xFFFFFF, 0xFFD873, 0xF0610F]) : EmberStyle.blend([0x8D6A3C, 0x8D6A3C]), lineWidth: 1.5).opacity(lit ? 0.75 : 1) }
            .background { shape.stroke(Color(hex: EmberStyle.ink), style: StrokeStyle(lineWidth: 4, lineJoin: .round)) }
    }

    private struct Diamond: InsettableShape {
        var amount: CGFloat = 0
        func path(in rect: CGRect) -> Path {
            let box = rect.insetBy(dx: amount, dy: amount)
            return Path { $0.addLines([CGPoint(x: box.midX, y: box.minY), CGPoint(x: box.maxX, y: box.midY), CGPoint(x: box.midX, y: box.maxY), CGPoint(x: box.minX, y: box.midY)]); $0.closeSubpath() }
        }
        func inset(by amount: CGFloat) -> Diamond { Diamond(amount: self.amount + amount) }
    }
}

/// Your commander steps out of its arch in the firelight, your name and the title you wear beside it.
struct EmberProfileStage: View {
    let model: LookProfileModel

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, wide = min(198, size.width * 0.47), high = wide * 124 / 112, top = min(size.height - high - 30, 112), left = 24 + wide + 18
            ZStack(alignment: .topLeading) {
                RadialGradient(colors: [Color(hex: 0xFF7A22, opacity: 0.5), Color(hex: 0xFF7A22, opacity: 0)], center: .center, startRadius: 0, endRadius: wide * 1.05)
                    .frame(width: wide * 2.1, height: wide * 2.1).offset(x: 24 - wide * 0.55, y: top - wide * 0.5).allowsHitTesting(false)
                LookProfileButton(role: .portrait, model: model) {
                    EmberSeatFace(commander: model.commander, initial: String(model.name.prefix(1)).uppercased(), mine: true, width: wide)
                }
                .offset(x: 24, y: top)
                VStack(alignment: .leading, spacing: 14) {
                    Text(model.name).font(EmberStyle.font(.title, 38)).foregroundStyle(EmberStyle.text).emberEdge(1.8).lineLimit(model.name.contains(" ") ? 2 : 1).minimumScaleFactor(0.42).accessibilityAddTraits(.isHeader).accessibilityIdentifier("profile.name")
                    LookProfileButton(role: .title, model: model) {
                        VStack(alignment: .leading, spacing: 6) {
                            if let title = model.title { Text(title).font(EmberStyle.font(.title, 19)).foregroundStyle(Color(hex: 0xFFD27A)).emberEdge().lineLimit(3).minimumScaleFactor(0.8).multilineTextAlignment(.leading) }
                            EmberIconFace(symbol: "pencil", size: 38)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(width: max(60, size.width - left - 16), height: high, alignment: .leading).offset(x: left, y: top)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }
}

// MARK: Lists

struct EmberHead: View {
    let title: String
    let count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            EmberLine(text: title, size: 22, edge: 0.12).accessibilityAddTraits(.isHeader)
            if let count { EmberLine(text: "\(count)", size: 17, fill: .plain(0xFFD27A), edge: 0.12) }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }
}

/// A last spark of the seam, thinning out to both ends.
struct EmberRule: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: 0xE0A244, opacity: 0), Color(hex: 0xE0A244, opacity: 0.42), Color(hex: 0xE0A244, opacity: 0)], startPoint: .leading, endPoint: .trailing).frame(height: 1)
    }
}

// MARK: The draft's packs

/// The packs stand in the circle with the light behind them.
struct EmberPackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View {
        let middle = CGPoint(x: size.width / 2, y: top + (size.height - top) * 0.46)
        ZStack(alignment: .topLeading) {
            EmberRays(middle: middle, color: Color(hex: 0xFFC257), strength: 0.2)
                .mask(RadialGradient(colors: [.black, .black, .clear], center: UnitPoint(x: 0.5, y: middle.y / max(size.height, 1)), startRadius: 0, endRadius: size.width * 0.62))
            RadialGradient(stops: [.init(color: Color(hex: 0xFFF3C8, opacity: 0.95), location: 0), .init(color: Color(hex: 0xFFB23E, opacity: 0.8), location: 0.35), .init(color: Color(hex: 0xFF5A14, opacity: 0), location: 1)], center: .center, startRadius: 0, endRadius: size.width * 0.44)
                .frame(width: size.width, height: size.width).position(middle)
            VStack(spacing: 0) {
                model.fan.frame(height: size.height - top - 62)
                EmberLine(text: model.title, size: 38, fill: .gold, edge: 0.14, align: .center).frame(height: 58).padding(.horizontal, 18).accessibilityAddTraits(.isHeader)
            }
            .padding(.top, top)
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Rays from one point to the edges, every second one fainter.
struct EmberRays: View {
    let middle: CGPoint
    let color: Color
    var strength = 1.0
    var count = 24
    /// How much of a ray's share of the circle it fills.
    var fill = 0.4
    var even = false

    var body: some View {
        Canvas { context, size in
            let far = hypot(size.width, size.height), step = 2 * Double.pi / Double(count)
            for ray in 0..<count {
                let from = Double(ray) * step + 0.1, to = from + step * fill
                var path = Path(); path.move(to: middle)
                path.addLine(to: CGPoint(x: middle.x + far * cos(from), y: middle.y + far * sin(from))); path.addLine(to: CGPoint(x: middle.x + far * cos(to), y: middle.y + far * sin(to))); path.closeSubpath()
                context.fill(path, with: .color(color.opacity(even || ray % 2 == 1 ? strength : strength * 0.5)))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
