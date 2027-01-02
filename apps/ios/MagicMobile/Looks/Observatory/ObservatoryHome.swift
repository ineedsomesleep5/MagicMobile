import SwiftUI
import UIKit

/// Home in Observatory: your commander in the great lens, and round it the five planets, lit in your deck's colours. What is on slides
/// past above it, the ways in stand under it, and Play between your deck and your rank.
struct ObservatoryHome: View {
    let content: ArenaHomeContent
    let size: CGSize
    let chooseDeck: () -> Void

    var body: some View {
        let plan = ObservatoryHomePlan(size: size)
        ZStack(alignment: .topLeading) {
            GeometryReader { proxy in
                ObservatoryScene(plan: plan, commander: content.deck?.commander, colors: Set(content.deck?.colors ?? []), above: proxy.safeAreaInsets.top, below: proxy.safeAreaInsets.bottom)
            }
            // The lens holds your deck, so it changes it too. VoiceOver has the deck's own button.
            Circle().fill(.clear).contentShape(Circle()).frame(width: plan.glass, height: plan.glass)
                .onTapGesture { GameAudio.shared.play(.uiOpen); chooseDeck() }
                .position(x: plan.lens.x, y: plan.lens.y).accessibilityHidden(true)
            MenuHeader(name: content.name, rank: content.rank, rankTitle: content.rankTitle, friendsOnline: content.friendsOnline, unread: content.unread,
                       profile: content.openProfile, friends: content.friends, settings: content.settings)
            features.frame(width: size.width, height: plan.featuresHeight).lookArrive(1).offset(y: plan.featuresTop)
            ways.frame(width: size.width, height: 44).lookArrive(2).offset(y: plan.waysTop)
            foot(plan).frame(width: size.width, height: plan.footHeight, alignment: .top).lookArrive(3).offset(y: plan.footTop)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // MARK: What is on

    private var features: some View {
        // The next one's picture looks in at the edge.
        let width = size.width - (content.features.count > 1 ? 96 : 40)
        return ScrollView(.horizontal) {
            HStack(spacing: 14) { ForEach(content.features) { feature($0).frame(width: width) } }.scrollTargetLayout()
        }
        .scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .contentMargins(.horizontal, 18, for: .scrollContent)
        .accessibilityElement(children: .contain).accessibilityIdentifier("home.news")
    }

    private func feature(_ feature: ArenaFeature) -> some View {
        HStack(spacing: 0) {
            LookHomeButton(role: .feature(feature), content: content) {
                HStack(spacing: 11) {
                    ArenaFocusedArt(art: feature.art).frame(width: 46, height: 46).clipShape(Circle())
                        .overlay { Circle().strokeBorder(ObservatoryStyle.brass, lineWidth: 1.5) }
                        .background { Circle().fill(ObservatoryStyle.shade.opacity(0.6)).padding(-1.5) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(feature.title).font(ObservatoryStyle.titleFont(20)).foregroundStyle(ObservatoryStyle.title).lineLimit(1).minimumScaleFactor(0.66)
                        if let countdown = feature.countdown {
                            LookCountdown(end: countdown.at) { second("\(countdown.label) \($0)") }.accessibilityIdentifier("home.feature.\(feature.id).countdown")
                        } else {
                            second(feature.kicker)
                        }
                    }
                    .shadow(color: ObservatoryStyle.shade, radius: 3, y: 1)
                    Spacer(minLength: 0)
                }
            }
            if feature.dismiss != nil {
                LookHomeButton(role: .dismiss(feature), content: content) {
                    Image("observatory-close").resizable().frame(width: 19, height: 19).foregroundStyle(ObservatoryStyle.rest).shadow(color: ObservatoryStyle.shade, radius: 2)
                }
            }
        }
    }

    private func second(_ text: String) -> some View {
        Text(text).font(ObservatoryStyle.label(14, .bold)).monospacedDigit().foregroundStyle(ObservatoryStyle.brassBright).lineLimit(1).minimumScaleFactor(13 / 14)
    }

    // MARK: The ways in

    private var ways: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                ForEach(Array(content.tiles.enumerated()), id: \.element.id) { index, tile in
                    if index > 0 { Spacer(minLength: 10) }
                    way(tile)
                }
            }
            .padding(.horizontal, 20)
            ScrollView(.horizontal) { HStack(spacing: 22) { ForEach(content.tiles) { way($0) } }.padding(.horizontal, 20) }.scrollIndicators(.hidden)
        }
    }

    private func way(_ tile: ArenaHomeTile) -> some View {
        LookHomeButton(role: .tile(tile), content: content) {
            Text(tile.title).font(ObservatoryStyle.label(16.5, .bold)).foregroundStyle(ObservatoryStyle.title).lineLimit(1).fixedSize()
                .shadow(color: ObservatoryStyle.shade, radius: 2, y: 1).shadow(color: ObservatoryStyle.shade.opacity(0.8), radius: 7)
        }
    }

    // MARK: Play, between your deck and your rank

    private func foot(_ plan: ObservatoryHomePlan) -> some View {
        HStack(alignment: .top, spacing: 6) {
            LookHomeButton(role: .deck(chooseDeck), content: content) { deck(plan) }
            VStack(spacing: 4) {
                LookHomeButton(role: .play, content: content) {
                    ObservatoryMenuButton(model: LookMenuButtonModel(font: ObservatoryStyle.titleFont(plan.small ? 31 : 35, .bold), play: true), label: AnyView(Text(String(localized: "Play"))))
                        .frame(height: plan.playHeight)
                }
                LookHomeButton(role: .pass, content: content) { pass }
            }
            LookHomeButton(role: .rank, content: content) {
                side(plan) {
                    RankEmblem(tier: content.rank.tier, size: plan.pictureHeight).saturation(content.rankTitle == nil ? 1 : 0)
                } words: {
                    name(content.rankTitle ?? content.rank.title, plan)
                }
            }
        }
        .padding(.horizontal, 8)
    }

    private func side<Picture: View, Words: View>(_ plan: ObservatoryHomePlan, @ViewBuilder picture: () -> Picture, @ViewBuilder words: () -> Words) -> some View {
        VStack(spacing: 5) {
            picture().frame(height: plan.pictureHeight)
            VStack(spacing: 0) { words() }
        }
        .frame(width: plan.side, height: plan.footHeight, alignment: .top)
    }

    private func name(_ text: String, _ plan: ObservatoryHomePlan) -> some View {
        let name = ObservatoryStyle.fitted(text, size: 14, width: plan.side)
        return Text(name.text).font(name.font).foregroundStyle(ObservatoryStyle.title).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(min(1, 13 / name.size)).accessibilityLabel(text)
            .fixedSize(horizontal: false, vertical: true)
            .shadow(color: ObservatoryStyle.shade, radius: 2, y: 1)
    }

    /// The deck lies there as cards, its commander on top.
    private func deck(_ plan: ObservatoryHomePlan) -> some View {
        side(plan) {
            let height = plan.pictureHeight - 3, width = height * 63 / 88, shape = RoundedRectangle(cornerRadius: height * 0.045, style: .continuous)
            ZStack {
                ForEach([2, 1], id: \.self) { shape.fill(Color(hex: 0xCDBF9F)).overlay(shape.strokeBorder(Color(hex: 0x3A2C14), lineWidth: 0.5)).offset(x: CGFloat($0) * 2.2, y: CGFloat($0) * 1.4) }
                Group {
                    if let commander = content.deck?.commander {
                        NativeCardArtworkView(name: commander, variant: .board, contentMode: .fit) { _, _ in ArenaCardBack() }
                    } else {
                        ArenaCardBack()
                    }
                }
                .frame(width: width, height: height).clipShape(shape)
            }
            .frame(width: width, height: height)
            .background { ModernHalo(corner: 3, blur: 7, color: ObservatoryStyle.shade.opacity(0.8)).offset(y: 3) }
        } words: {
            name(content.deck?.name ?? String(localized: "Choose a deck"), plan)
            if let bracket = content.bracket {
                Text(bracket.name).font(ObservatoryStyle.label(14, .bold)).foregroundStyle(ObservatoryStyle.brassBright).lineLimit(1).minimumScaleFactor(0.8)
                    .shadow(color: ObservatoryStyle.shade, radius: 2, y: 1).accessibilityLabel(bracket.title)
            }
        }
    }

    /// The season pass: what comes next, and the traveller on its way there.
    private var pass: some View {
        VStack(spacing: 1) {
            Text(content.pass?.title ?? String(localized: "Season pass")).font(ObservatoryStyle.label(13.5, .semibold)).foregroundStyle(ObservatoryStyle.mist)
            Text(content.pass.map { String(localized: "\($0.left) XP to go") } ?? String(localized: "Every reward is yours")).font(ObservatoryStyle.label(13.5, .bold)).monospacedDigit()
                .foregroundStyle(ObservatoryStyle.brassBright)
            ObservatoryWire(share: content.pass == nil ? 1 : content.passShare, traveller: 13, rise: 2).frame(height: 12)
        }
        .lineLimit(1).minimumScaleFactor(13 / 13.5)
        .shadow(color: ObservatoryStyle.shade, radius: 2, y: 1)
        .padding(.horizontal, 4)
    }
}

/// Where Home's parts stand: the head from the top, the foot from the bottom, and the lens between them. Drawn on 390 x 844.
struct ObservatoryHomePlan: Equatable {
    let size: CGSize
    /// Points of the drawing to points of the screen.
    let unit: CGFloat
    let small: Bool
    let featuresTop: CGFloat = 47, featuresHeight: CGFloat = 52
    let playHeight: CGFloat, footHeight: CGFloat, footTop: CGFloat, waysTop: CGFloat
    let pictureHeight: CGFloat, side: CGFloat
    /// The lens's middle, and the width of its glass.
    let lens: CGPoint, glass: CGFloat

    /// The lens in the drawing: its middle, its glass, and how far the planets reach over and under its middle.
    static let middle = CGPoint(x: 194, y: 360.3), width: CGFloat = 212
    private static let over: CGFloat = 197, under: CGFloat = 170

    /// A page with nothing but the lens and the words under it, which begin at `words` (LookReveal).
    init(size: CGSize, words: CGFloat, above: CGFloat) {
        self.size = size
        unit = size.width / 390
        small = false; playHeight = 0; footHeight = 0; pictureHeight = 0; side = 0
        footTop = min(size.height, words + 40); waysTop = words
        let room = words - above - (Self.over + Self.under) * unit
        lens = CGPoint(x: Self.middle.x * unit, y: above + Self.over * unit + room / 2)
        glass = Self.width * unit
    }

    init(size: CGSize) {
        self.size = size
        unit = size.width / 390
        small = size.height < 640
        playHeight = small ? 56 : 64
        pictureHeight = small ? 48 : 60
        footHeight = small ? 110 : 124
        side = min(100, size.width * 0.25)
        footTop = size.height - footHeight
        waysTop = footTop - 46
        let top = featuresTop + featuresHeight, room = waysTop - top - (Self.over + Self.under) * unit
        lens = CGPoint(x: Self.middle.x * unit, y: top + Self.over * unit + room / 2)
        glass = Self.width * unit
    }
}

/// The orrery: one still picture, your commander in its lens, and its planets lit or dark.
struct ObservatoryScene: View {
    let plan: ObservatoryHomePlan
    let commander: String?
    /// None until there is a deck: every planet sleeps.
    let colors: Set<String>
    /// The status bar's height, and what lies under the page: the scene runs behind both.
    let above: CGFloat, below: CGFloat
    /// Words stand over its head.
    var headed = true

    /// Where each colour's planet stands in the picture, which shows every one lit but the red.
    private static let planets: [(color: String, x: CGFloat, y: CGFloat)] = [("W", 194.6, 192.7), ("U", 356.2, 311), ("B", 296.8, 500.8), ("R", 92.7, 500.8), ("G", 29.9, 308.4)]

    var body: some View {
        let unit = plan.unit, tall = 844 * unit, top = plan.lens.y - ObservatoryHomePlan.middle.y * unit
        ZStack(alignment: .topLeading) {
            Color.clear
            ZStack(alignment: .topLeading) {
                Image("observatory-scene").resizable().interpolation(.high).frame(width: plan.size.width, height: tall)
                ForEach(Self.planets, id: \.color) { planet in
                    if let picture = picture(planet.color) {
                        Image(picture).resizable().interpolation(.high).frame(width: 57.3 * unit, height: 57.3 * unit)
                            .background {
                                if planet.color == "R" {
                                    RadialGradient(colors: [Color(hex: 0xFF5A3C, opacity: 0.6), Color(hex: 0xFF5A3C, opacity: 0)], center: .center, startRadius: 20 * unit, endRadius: 52 * unit)
                                        .frame(width: 104 * unit, height: 104 * unit)
                                }
                            }
                            .position(x: planet.x * unit, y: planet.y * unit)
                    }
                }
                lens.position(x: plan.lens.x, y: ObservatoryHomePlan.middle.y * unit)
            }
            .frame(width: plan.size.width, height: tall)
            // The picture's own top may stand under the status bar's: it comes out of the page's dark.
            .overlay(alignment: .top) { LinearGradient(colors: [ObservatoryStyle.page, ObservatoryStyle.page.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 90 * unit) }
            .offset(y: above + top)
            // Its own height: on a short phone the picture is taller than the screen, and the shade would stretch with it.
            shades.frame(height: above + plan.size.height + below)
        }
        .frame(width: plan.size.width, height: above + plan.size.height + below, alignment: .topLeading)
        .clipped()
        .offset(y: -above)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func picture(_ color: String) -> String? {
        if color == "R" { return colors.contains("R") ? "observatory-lit-r" : nil }
        return colors.contains(color) ? nil : "observatory-dark-" + color.lowercased()
    }

    private var lens: some View {
        ZStack {
            if let commander {
                ObservatoryFigureArt(name: commander) { art, figure in
                    if let art { ObservatoryRoundArt(art: art, head: figure?.head, diameter: plan.glass).transition(.opacity) }
                }
                .id(commander)
                Circle().fill(RadialGradient(stops: [.init(color: ObservatoryStyle.shade.opacity(0), location: 0.7), .init(color: ObservatoryStyle.shade.opacity(0.45), location: 0.9), .init(color: ObservatoryStyle.shade.opacity(0.9), location: 1)],
                                             center: .center, startRadius: 0, endRadius: plan.glass / 2))
                Image("observatory-reflections").resizable().opacity(0.6).clipShape(Circle())
            }
        }
        .frame(width: plan.glass, height: plan.glass)
    }

    /// Words stand over the scene's head and its foot.
    private var shades: some View {
        let height = above + plan.size.height + below, page = ObservatoryStyle.page, head = headed ? 1.0 : 0.15
        func at(_ y: CGFloat) -> CGFloat { min(1, max(0, (above + y) / max(height, 1))) }
        return LinearGradient(stops: [.init(color: page.opacity(0.6 * head), location: 0), .init(color: page.opacity(0.5 * head), location: at(plan.featuresTop + 40)), .init(color: page.opacity(0), location: at(plan.featuresTop + 84)),
                                      .init(color: page.opacity(0), location: at(plan.waysTop - (plan.small ? 14 : 46))), .init(color: page.opacity(plan.small ? 0.86 : 0.72), location: at(plan.waysTop + 8)), .init(color: page.opacity(0.9), location: at(plan.footTop + 30)),
                                      .init(color: page, location: 1)], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: A commander's art

/// Loads a card's art by the app's one route, the player's own choice of picture included, finds its figure, and hands both to the
/// drawing. It draws nothing itself.
struct ObservatoryFigureArt<Content: View>: View {
    let name: String
    var card: ZoneCard? = nil
    /// A deck's own choice of picture.
    var art: CardArtSelection = .active
    /// Off where many pass by: finding a figure takes the phone a moment.
    var finds = true
    @ViewBuilder let content: (UIImage?, HeroFigure?) -> Content
    @Environment(\.magicReduceMotion) private var reduceMotion
    private struct Wanted: Hashable { let art: ObjectIdentifier?; let finds: Bool }
    @State private var arrived: UIImage?
    @State private var shown: (art: UIImage, figure: HeroFigure?)?

    var body: some View {
        ZStack {
            content(shown?.art, shown?.figure)
            Group {
                if let card {
                    NativeCardArtworkView(card: card, variant: .inspection, contentMode: .fill, artOnly: true, settled: { arrived = $0 }) { _, _ in Color.clear }
                } else {
                    NativeCardArtworkView(name: name, variant: .inspection, contentMode: .fill, artOnly: true, art: art, settled: { arrived = $0 }) { _, _ in Color.clear }
                }
            }
            .frame(width: 1, height: 1).clipped().opacity(0)
        }
        .task(id: Wanted(art: arrived.map(ObjectIdentifier.init), finds: finds)) {
            guard let art = arrived, shown?.art !== art || shown?.figure == nil else { return }
            if !finds { shown = (art, nil); return }
            // The art never waits for its figure: finding one takes a phone a second or two the first time after a start.
            await Patience.show({ await HeroFigure.of(art, name: name) }) { figure in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.4)) { shown = (art, figure) }
            }
        }
    }
}

/// Art behind round glass, its character's head in the middle as far as the picture allows.
struct ObservatoryRoundArt: View {
    let art: UIImage
    /// What the finished figure knows; until then, what was seen as the picture was read.
    let head: CGPoint?
    let diameter: CGFloat

    var body: some View {
        let place = FigureFit.cover(art.size.width / max(art.size.height, 1), window: CGSize(width: diameter, height: diameter), head: head ?? ArtFocus.head(art))
        Image(uiImage: art).resizable().interpolation(.high).frame(width: place.width, height: place.height)
            .offset(x: place.minX, y: place.minY)
            .frame(width: diameter, height: diameter, alignment: .topLeading)
            .clipShape(Circle())
    }
}
