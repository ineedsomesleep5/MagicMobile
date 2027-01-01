import SwiftUI

// This look's own pages (LookPages.swift), all from the same parts: the slanted picture, the dark plate, metal letters and one slab.

// MARK: Your decks

/// The open deck large at the top with its commander stepping out of the picture, every deck as a small picture under it, three a row,
/// and along the foot the slab that plays it.
struct EmberDecksPage: View {
    let model: LookDecksModel
    let size: CGSize

    private var library: Bool { model.place == .library }
    private var columns: Int { size.width > 560 ? 5 : 3 }
    private var slot: CGFloat { (size.width - 24) / CGFloat(columns) }

    var body: some View {
        let open = library ? model.open : nil
        VStack(spacing: 0) {
            if !library {
                HStack(spacing: 10) {
                    EmberTitle(text: model.title, size: 31).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    model.newDeck
                    model.close
                }
                .padding(.leading, 18).padding(.trailing, 12).frame(height: 58)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    if let open { EmberOpenDeck(deck: open.tile, tools: model.tools, size: CGSize(width: size.width, height: min(270, max(196, size.height * 0.4)))).emberFly(x: -size.width) }
                    if library { controls }
                    model.notice.padding(.horizontal, 18)
                    ForEach(Array(model.groups.enumerated()), id: \.element.id) { index, group in
                        if let title = group.title { LookHead(title: title, count: group.decks.count).padding(.horizontal, 18).padding(.top, index == 0 ? 6 : 20) }
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(slot), spacing: 0), count: columns), spacing: 14) {
                            ForEach(group.decks) { deck in
                                LookDeckButton(deck: deck, model: model) {
                                    EmberDeckPanel(model: deck.tile, size: CGSize(width: slot - 11, height: (slot - 11) * 1.07)).frame(width: slot, height: (slot - 11) * 1.07 + 6)
                                }
                            }
                        }
                        .padding(.horizontal, 12).padding(.top, 10)
                    }
                }
                .padding(.bottom, open == nil ? 50 : 20)
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately).scrollClipDisabled()
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.018), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom).padding(.horizontal, -30).padding(.bottom, -90))
            if open != nil { foot }
        }
    }

    private var foot: some View {
        HStack(spacing: 12) {
            model.play.frame(maxWidth: .infinity).layoutPriority(1).emberFly(x: size.width, at: 0.66)
            model.edit.frame(width: 110).emberFly(x: size.width, at: 0.5)
        }
        .frame(height: 68)
        .padding(.leading, 18).padding(.trailing, 14).padding(.top, 6).padding(.bottom, 18)
        .background {
            LinearGradient(stops: [.init(color: Color(hex: EmberStyle.ink, opacity: 0), location: 0), .init(color: Color(hex: EmberStyle.ink, opacity: 0.95), location: 0.3), .init(color: Color(hex: EmberStyle.ink), location: 1)], startPoint: .top, endPoint: .bottom)
                .padding(.top, -26).padding(.bottom, -40).allowsHitTesting(false)
        }
    }

    private var controls: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                model.search
                model.narrow
                model.importDeck
            }
            .padding(.horizontal, 18)
            HStack(spacing: 0) {
                ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(model.filters) { filter($0) } }.padding(.horizontal, 18) }.scrollIndicators(.hidden)
                    // A soft edge of its own width, gone a little before New deck's plate: a chip never ends at a line.
                    .mask(HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 14); Color.clear.frame(width: 4) })
                model.newDeck.padding(.trailing, 16)
            }
            .frame(height: 48)
        }
        .padding(.top, 12)
    }

    private func filter(_ option: LookOption) -> some View {
        LookOptionButton(option: option) { LookWord(title: option.title, on: option.on, size: 17).fixedSize() }
    }
}

/// The open deck: the moonlit town in a slanted frame, its commander stepping over the frame's head. The picture says nothing the small one
/// under it doesn't, so only its three tools are read out.
struct EmberOpenDeck: View {
    let deck: LookDeckTileModel
    let tools: AnyView?
    let size: CGSize

    var body: some View {
        let frame = CGRect(x: 16, y: 30, width: size.width - 38, height: size.height - 40), shape = EmberPlateShape(slant: 18)
        let text = EmberHeadline.lines(EmberStyle.loud(deck.name), size: 30, room: frame.width * 0.62), high = CGFloat(text.0.count) * text.1 * 0.94 + 18
        let name = CGRect(x: 4, y: frame.maxY - 56 - high, width: EmberLetters.width(text.0.max { EmberLetters.width($0) < EmberLetters.width($1) } ?? "") * text.1 + 34, height: high)
        let scene = EmberScene(size: size, free: CGRect(x: frame.width * 0.36, y: 4, width: frame.width * 0.64, height: name.minY - 8), words: [name], foot: frame.maxY)
        ZStack(alignment: .topLeading) {
            EmberGlow(outline: .plate(slant: 18), size: frame.size, kind: .glow(blur: 18, spread: 3), color: Color(hex: EmberStyle.cyan, opacity: 0.6)).offset(x: frame.minX, y: frame.minY)
            shape.fill(Color(hex: EmberStyle.magenta)).frame(width: frame.width, height: frame.height).offset(x: frame.minX + 6, y: frame.minY + 7)
            EmberNight(size: frame.size, band: 0.12).overlay(Color(hex: 0x0E5E78, opacity: 0.4)).clipShape(shape)
                .overlay(shape.stroke(Color(hex: EmberStyle.ink), lineWidth: 6)).overlay(shape.stroke(EmberStyle.edge(true), lineWidth: 3)).offset(x: frame.minX, y: frame.minY)
            EmberHero(commander: deck.commander, colors: deck.colors, scene: scene, art: deck.art, reach: 5, frame: frame)
            LinearGradient(colors: [Color(hex: EmberStyle.ink, opacity: 0), Color(hex: EmberStyle.ink, opacity: 0.85)], startPoint: .top, endPoint: .bottom)
                .frame(width: frame.width, height: frame.height).clipShape(Foot(slant: 18)).offset(x: frame.minX, y: frame.minY)
            VStack(alignment: .leading, spacing: text.1 * 0.24) { ForEach(text.0.indices, id: \.self) { EmberLine(text: text.0[$0], size: text.1, edge: 0) } }
                .padding(.leading, 16).frame(width: name.width, height: name.height, alignment: .leading).background { EmberPlate(slant: 10) }.offset(x: name.minX, y: name.minY)
            if let bracket = deck.bracket { EmberTag(text: bracket.name, color: EmberStyle.cyan, size: 17).offset(x: name.minX + 12, y: name.minY - 20) }
            VStack(alignment: .leading, spacing: 8) {
                ArenaPips(colors: deck.colors, size: 21)
                if let detail = deck.detail { EmberLine(text: detail, size: 17, face: .label, fill: .plain(EmberStyle.frost)) }
            }
            .frame(maxWidth: frame.width * 0.55, alignment: .leading).frame(height: 48, alignment: .center).offset(x: 24, y: frame.maxY - 51)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .ignore).accessibilityHidden(true)
        .overlay(alignment: .bottomTrailing) { tools.padding(.trailing, 30).padding(.bottom, 12) }
    }

    /// The lower half of the frame.
    private struct Foot: Shape {
        let slant: CGFloat
        func path(in rect: CGRect) -> Path { EmberPlateShape(slant: slant, inset: 1.5).path(in: rect) }
    }
}

// MARK: The head of a page that starts a game

/// Two sides and one slanted cut: whoever you will meet as a dark shape above it, you below and over it.
struct EmberStage: View {
    let model: LookStageModel
    let size: CGSize
    let top: CGFloat

    private var letters: CGFloat { size.height < 330 ? 38 : 46 }

    var body: some View {
        let text = EmberHeadline.lines(EmberStyle.loud(model.name), size: letters, room: size.width - 40)
        let plan = EmberDuelPlan(size: size, top: top, lines: text.0.count, letters: text.1)
        ZStack(alignment: .topLeading) {
            if model.deck != nil { duel(plan) } else {
                EmberNight(size: size).overlay(Color(hex: EmberStyle.ink, opacity: 0.2))
                EmberRays(middle: CGPoint(x: size.width * 0.5, y: size.height * 0.45), color: Color(hex: EmberStyle.magenta), strength: 0.22)
            }
            EmberHero(commander: model.art.commander, colors: model.art.colors, scene: model.deck == nil ? alone(plan) : plan.scene, art: model.deck?.art ?? .active, shipped: model.art.shipped, from: CGSize(width: -310, height: 0))
            LinearGradient(stops: [.init(color: Color(hex: EmberStyle.ink, opacity: 0), location: 0), .init(color: Color(hex: EmberStyle.ink, opacity: 0.93), location: 0.6), .init(color: Color(hex: EmberStyle.ink), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(width: size.width, height: size.height - plan.name.minY + 34).offset(y: plan.name.minY - 34).allowsHitTesting(false)
            EmberHeadline(text: model.name, size: letters, room: plan.name.width, fall: 0.1 * EmberTime.quick)
                .frame(width: plan.name.width, height: plan.name.height, alignment: .leading).offset(x: plan.name.minX, y: plan.name.minY)
            Text(model.name).font(EmberStyle.font(.label, 14)).opacity(0.01).accessibilityAddTraits(.isHeader).accessibilityIdentifier("play.deck.name").frame(width: 200, alignment: .leading).offset(x: 20, y: plan.name.minY).allowsHitTesting(false)
            if let deck = model.deck {
                HStack(spacing: 12) {
                    ArenaPips(colors: deck.colors, size: 22)
                    LookStageButton(role: .bracket, model: model) {
                        if let bracket = deck.bracket { EmberLine(text: bracket.name, size: 17, edge: 0, align: .center).padding(.horizontal, 12).frame(height: 27).background { EmberPlate(slant: 6, edge: EmberStyle.edge(true)) } }
                    }
                    .frame(height: 28)
                }
                .frame(width: plan.badge.width, height: plan.badge.height, alignment: .leading).offset(x: plan.badge.minX, y: plan.badge.minY)
            }
            LookStageButton(role: .change, model: model) { EmberIconFace(symbol: "arrow.left.arrow.right", size: 44) }.offset(x: plan.change.minX, y: plan.change.minY)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// Without somebody to meet, the page's own figure has the whole width.
    private func alone(_ plan: EmberDuelPlan) -> EmberScene {
        EmberScene(size: size, free: CGRect(x: 62, y: plan.scene.free.minY, width: size.width - 62, height: plan.scene.free.height), words: plan.scene.words, foot: size.height)
    }

    private func duel(_ plan: EmberDuelPlan) -> some View {
        ZStack(alignment: .topLeading) {
            EmberNight(size: size, band: 0.3).overlay(Color(hex: EmberStyle.ink, opacity: 0.3))
            EmberNight(size: size, picture: "ember-clash").overlay(Color(hex: EmberStyle.ink, opacity: 0.25))
                .overlay(alignment: .topLeading) { EmberUnknown(size: plan.unknown.size).offset(x: plan.unknown.minX, y: plan.unknown.minY) }
                .clipShape(Above(left: plan.left, right: plan.right))
                .emberFly(x: size.width, springs: false)
            ForEach([(14, 0, EmberStyle.ink), (4, -2, EmberStyle.cyan), (4, 3, EmberStyle.magenta)] as [(CGFloat, CGFloat, UInt32)], id: \.2) { line, drop, color in
                Path { $0.move(to: CGPoint(x: -8, y: plan.left + drop + 1)); $0.addLine(to: CGPoint(x: size.width + 8, y: plan.right + drop - 1)) }.stroke(Color(hex: color), lineWidth: line)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private struct Above: Shape {
        let left: CGFloat, right: CGFloat
        func path(in rect: CGRect) -> Path {
            Path { $0.addLines([.zero, CGPoint(x: rect.width, y: 0), CGPoint(x: rect.width, y: right), CGPoint(x: 0, y: left)]); $0.closeSubpath() }
        }
    }
}

/// Whoever you will meet: a dark shape between two colours, and a question.
struct EmberUnknown: View {
    let size: CGSize
    var letter = "?"

    var body: some View {
        let w = size.width, shape = Person()
        ZStack(alignment: .top) {
            shape.fill(Color(hex: EmberStyle.magenta)).offset(x: 6, y: -3)
            shape.fill(Color(hex: EmberStyle.cyan)).offset(x: -6, y: 3)
            shape.fill(Color(hex: EmberStyle.ink))
            EmberInk(text: letter, size: w * 0.46, fill: .rose).offset(y: w * 0.12).rotationEffect(.degrees(-4))
        }
        .frame(width: w, height: size.height).accessibilityHidden(true)
    }

    private struct Person: Shape {
        func path(in rect: CGRect) -> Path {
            var place = CGAffineTransform(scaleX: rect.width / 252, y: rect.width / 252)
            return Path(EmberPath.make("M126 6Q176 6 178 66Q178 100 158 122Q240 146 252 330V900H0V330Q12 146 94 122Q74 100 74 66Q76 6 126 6Z").copy(using: &place) ?? CGPath(rect: rect, transform: nil))
        }
    }
}

// MARK: One of several

/// A way to play is a picture, cyan and lit once chosen; a level is a plate, all cyan once chosen.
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
            let count = CGFloat(max(options.count, 1)), wide = min(112, max(92, (proxy.size.width - 28) / count - 9)), slides = (wide + 9) * count + 28 > proxy.size.width + 1
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 9) {
                        ForEach(options) { option in
                            LookOptionButton(option: option) {
                                EmberArtPanel(commander: option.art?.card, shipped: option.art.flatMap { $0.card == nil ? $0 : nil }, size: CGSize(width: wide, height: 94), on: option.on) { EmberPanelWords(title: option.title, size: 22, room: wide - 17) }
                            }
                            .id(option.id)
                        }
                    }
                    .padding(.leading, 14).padding(.trailing, 18).frame(minWidth: proxy.size.width).frame(height: 112)
                }
                .scrollIndicators(.hidden).scrollClipDisabled().scrollDisabled(!slides)
                .onAppear { if slides, let on = options.first(where: \.on) { reader.scrollTo(on.id, anchor: .center) } }
            }
        }
        .frame(height: 114).emberFly(x: 400, at: 0.2)
    }

    private var levels: some View {
        HStack(spacing: 8) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                LookOptionButton(option: option) {
                    EmberPlate(slant: 11, on: option.on)
                        .overlay { EmberLine(text: option.title, size: 25, fill: .plain(option.on ? EmberStyle.ink : EmberStyle.paper), edge: 0, align: .center).padding(.horizontal, 10) }
                        .frame(height: 46).frame(maxWidth: .infinity)
                }
                .emberFly(x: -400, at: 0.3 + Double(index) * 0.11)
            }
        }
    }
}

// MARK: Ranked and your profile

/// Your emblem between its two colours before gold rays, its name in gold metal, your steps as bars, and the slab.
struct EmberRankStage: View {
    let model: LookRankModel

    var body: some View {
        VStack(spacing: 0) {
            emblem.frame(height: 222)
            GeometryReader { proxy in
                EmberHeadline(text: model.title, size: 78, fill: .medal, room: proxy.size.width, align: .center, fall: 0.3 * EmberTime.quick).frame(width: proxy.size.width, height: proxy.size.height)
            }
            .frame(height: 66).padding(.top, 8).accessibilityAddTraits(.isHeader)
            steps.padding(.top, 20)
            Text(model.next).font(EmberStyle.font(.label, 20)).foregroundStyle(EmberStyle.text).emberEdge(0.8).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.center).padding(.top, 12)
            model.play.frame(height: 72).frame(maxWidth: 350).padding(.top, 16)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(model.record).foregroundStyle(Color(hex: EmberStyle.frost))
                Spacer(minLength: 0)
                Text(model.season).foregroundStyle(Color(hex: EmberStyle.gold))
            }
            .font(EmberStyle.font(.label, 18)).lineLimit(1).minimumScaleFactor(14 / 18).padding(.top, 20)
        }
        .frame(maxWidth: .infinity)
    }

    private var emblem: some View {
        let badge = RankBadge(position: model.position, size: 214, showsPips: false, unplaced: model.placing)
        return badge
            .background { Color(hex: EmberStyle.magenta).mask { badge }.offset(x: 7, y: 5) }
            .background { Color(hex: EmberStyle.cyan).mask { badge }.offset(x: -7) }
            .background {
                EmberRays(middle: CGPoint(x: 250, y: 250), color: Color(hex: EmberStyle.gold), strength: 0.34, count: 20, fill: 0.38)
                    .mask(RadialGradient(stops: [.init(color: .black, location: 0.36), .init(color: .clear, location: 1)], center: .center, startRadius: 0, endRadius: 250)).frame(width: 500, height: 500)
            }
    }

    @ViewBuilder private var steps: some View {
        if model.placing || model.position.tier == .mythic {
            EmberBar(share: model.share, tint: Color(hex: EmberStyle.yellow)).frame(width: 220)
        } else {
            HStack(spacing: 5) {
                ForEach(0..<RankPosition.pipsPerDivision, id: \.self) { step in
                    let lit = step < model.position.pips
                    EmberPlate(slant: 7, edge: Color(hex: lit ? EmberStyle.yellow : EmberStyle.gold), fill: Color(hex: lit ? EmberStyle.yellow : EmberStyle.night), line: 1.6).frame(width: 36, height: 18)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

/// Your commander at the left before the town, your name in metal beside it and the title you wear; a slanted cut ends the picture.
struct EmberProfileStage: View {
    let model: LookProfileModel

    var body: some View {
        GeometryReader { proxy in
            let plan = EmberProfilePlan(size: proxy.size, top: min(104, proxy.size.height * 0.26))
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    EmberNight(size: CGSize(width: proxy.size.width, height: proxy.size.height + 70), tall: 1.04).overlay(Color(hex: EmberStyle.ink, opacity: 0.25)).offset(y: -70)
                    EmberHero(commander: model.commander, colors: [], scene: plan.scene, from: CGSize(width: -300, height: 0))
                }
                .clipShape(Over(left: plan.left, right: plan.right))
                ForEach([(3.5, 0, EmberStyle.cyan), (3.5, 5, EmberStyle.magenta)] as [(CGFloat, CGFloat, UInt32)], id: \.2) { line, drop, color in
                    Path { $0.move(to: CGPoint(x: -4, y: plan.left + drop)); $0.addLine(to: CGPoint(x: proxy.size.width + 4, y: plan.right + drop)) }.stroke(Color(hex: color), lineWidth: line)
                }
                LookProfileButton(role: .portrait, model: model) { Color.clear.frame(width: plan.scene.free.width, height: plan.right - plan.scene.free.minY) }.offset(y: plan.scene.free.minY)
                EmberHeadline(text: model.name, size: 72, room: plan.name.width, stacked: true, fall: 0.2 * EmberTime.quick)
                    .frame(width: plan.name.width, height: plan.name.height, alignment: .leading).offset(x: plan.name.minX, y: plan.name.minY)
                Text(model.name).font(EmberStyle.font(.label, 14)).opacity(0.01).accessibilityAddTraits(.isHeader).accessibilityIdentifier("profile.name").offset(x: plan.name.minX, y: plan.name.minY).allowsHitTesting(false)
                LookProfileButton(role: .title, model: model) {
                    HStack(spacing: 10) {
                        if let title = model.title { Text(title).font(EmberStyle.font(.label, 21)).foregroundStyle(Color(hex: EmberStyle.gold)).emberEdge().lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.leading) }
                        EmberIconFace(symbol: "pencil", size: 40)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: plan.title.width, height: plan.title.height, alignment: .topLeading).offset(x: plan.title.minX, y: plan.title.minY)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }

    private struct Over: Shape {
        let left: CGFloat, right: CGFloat
        func path(in rect: CGRect) -> Path {
            Path { $0.addLines([CGPoint(x: 0, y: -70), CGPoint(x: rect.width, y: -70), CGPoint(x: rect.width, y: right), CGPoint(x: 0, y: left)]); $0.closeSubpath() }
        }
    }
}

// MARK: Lists

struct EmberHead: View {
    let title: String
    let count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            EmberLine(text: title, size: 27).accessibilityAddTraits(.isHeader)
            if let count { EmberLine(text: "\(count)", size: 20, fill: .plain(EmberStyle.cyan)) }
            Spacer(minLength: 0)
        }
        .rotationEffect(.degrees(-1.5), anchor: .leading).padding(.vertical, 9)
    }
}

/// A thin line that fades to both ends.
struct EmberRule: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: EmberStyle.magenta, opacity: 0.75), Color(hex: EmberStyle.magenta, opacity: 0.35), Color(hex: EmberStyle.cyan, opacity: 0)], startPoint: .leading, endPoint: .trailing).frame(height: 1.2)
    }
}

// MARK: The draft's packs

/// The packs before the town with gold light behind them.
struct EmberPackStage: View {
    let model: LookPackStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View {
        let middle = CGPoint(x: size.width / 2, y: top + (size.height - top) * 0.44)
        ZStack(alignment: .topLeading) {
            EmberRays(middle: middle, color: Color(hex: EmberStyle.gold), strength: 0.34)
                .mask(RadialGradient(colors: [.black, .black, .clear], center: UnitPoint(x: 0.5, y: middle.y / max(size.height, 1)), startRadius: 0, endRadius: size.width * 0.66))
            RadialGradient(stops: [.init(color: Color(hex: 0xFFF7CF, opacity: 0.95), location: 0), .init(color: Color(hex: EmberStyle.gold, opacity: 0.7), location: 0.34), .init(color: Color(hex: 0xFF5A14, opacity: 0), location: 1)], center: .center, startRadius: 0, endRadius: size.width * 0.46)
                .frame(width: size.width, height: size.width).position(middle)
            VStack(spacing: 0) {
                model.fan.frame(height: size.height - top - 72)
                EmberHeadline(text: model.title, size: 56, fill: .gold, room: size.width - 36, align: .center, fall: 0.2 * EmberTime.quick).frame(width: size.width, height: 68).accessibilityAddTraits(.isHeader)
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
    var fill = 0.42
    /// The rays between, where they have a colour of their own.
    var other: Color? = nil

    var body: some View {
        Canvas { context, size in
            let far = hypot(size.width, size.height), step = 2 * Double.pi / Double(count)
            for ray in 0..<count {
                let from = Double(ray) * step + 0.05, to = from + step * fill
                var path = Path(); path.move(to: middle)
                path.addLine(to: CGPoint(x: middle.x + far * cos(from), y: middle.y + far * sin(from))); path.addLine(to: CGPoint(x: middle.x + far * cos(to), y: middle.y + far * sin(to))); path.closeSubpath()
                context.fill(path, with: .color(ray % 2 == 1 ? color.opacity(strength) : (other ?? color).opacity(strength * (other == nil ? 0.45 : 0.64))))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
