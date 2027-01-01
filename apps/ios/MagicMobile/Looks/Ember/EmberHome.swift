import SwiftUI

/// Home in Ember: no frame at all. Your commander stands on the stone stage before the fire, its name on the ribbon along the stage's
/// edge; under it what is on and the ways in, as plates that slide; and one orange button.
struct EmberHome: View {
    let content: ArenaHomeContent
    let size: CGSize
    let chooseDeck: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let plan = EmberHomePlan(size: size, above: proxy.safeAreaInsets.top)
            ZStack(alignment: .topLeading) {
                hall(plan)
                LookHomeButton(role: .deck(chooseDeck), content: content) { stage(plan) }
                    .frame(width: size.width, height: plan.stage - plan.head).offset(y: plan.head)
                MenuHeader(name: content.name, rank: content.rank, rankTitle: content.rankTitle, friendsOnline: content.friendsOnline, unread: content.unread,
                           profile: content.openProfile, friends: content.friends, settings: content.settings)
                    .frame(width: size.width)
                plates(plan).offset(y: plan.stage)
                LookHomeButton(role: .play, content: content) {
                    EmberMenuButton(model: LookMenuButtonModel(font: EmberStyle.font(.title, plan.play.height * 0.43), play: true), label: AnyView(Text(String(localized: "Play"))))
                        .frame(width: plan.play.width, height: plan.play.height)
                }
                .offset(x: plan.play.minX, y: plan.play.minY)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .frame(width: size.width, height: size.height)
    }

    /// The painting, its stage under the commander's feet, falling dark where the plates stand.
    private func hall(_ plan: EmberHomePlan) -> some View {
        let tall = plan.picture
        return Image("ember-hall").resizable().frame(width: tall.width, height: tall.height)
            .overlay(LinearGradient(stops: [.init(color: Color(hex: 0x0A0610, opacity: 0.6), location: 0), .init(color: Color(hex: 0x0A0610, opacity: 0), location: 0.16), .init(color: Color(hex: 0x0A0610, opacity: 0), location: 0.54),
                                            .init(color: Color(hex: 0x0A0610, opacity: 0.8), location: 0.78)], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) {
                RadialGradient(colors: [Color(hex: 0xFF7A22, opacity: 0.26), Color(hex: 0xFF7A22, opacity: 0)], center: .center, startRadius: 0, endRadius: tall.width * 0.5)
                    .frame(width: tall.width, height: tall.width).offset(y: tall.height * 0.1)
            }
            .offset(x: (size.width - tall.width) / 2, y: -plan.above - plan.lift)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func stage(_ plan: EmberHomePlan) -> some View {
        let box = CGSize(width: size.width, height: plan.stage - plan.head), deck = content.deck
        return ZStack(alignment: .topLeading) {
            EmberHero(commander: deck?.commander, colors: deck?.colors ?? [], size: box, foot: plan.feet - plan.head, high: plan.feet - plan.head - 4)
            EmberRibbon(text: deck?.name ?? String(localized: "Choose a deck"), size: plan.ribbon, letters: 27).offset(x: (size.width - plan.ribbon.width) / 2, y: plan.feet - plan.head - 8)
            HStack(spacing: 10) {
                if let deck { ArenaPips(colors: deck.colors, size: 21) }
                if let bracket = content.bracket { EmberLine(text: bracket.name, size: 16, fill: .plain(0xFFD98F), edge: 0.13).fixedSize() }
            }
            .frame(width: size.width, height: 26).offset(y: plan.feet - plan.head - 8 + plan.ribbon.height + 4)
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([deck?.name ?? String(localized: "Choose a deck"), content.bracket?.name].compactMap { $0 }.joined(separator: ", "))
    }

    // MARK: What is on, and the ways in

    private func plates(_ plan: EmberHomePlan) -> some View {
        let wide = plan.plate
        return ScrollView(.horizontal) {
            LazyHStack(spacing: plan.gap) {
                ForEach(content.features.prefix(2)) { feature($0, wide) }
                ForEach(content.tiles) { tile in
                    LookHomeButton(role: .tile(tile), content: content) { plate(tile.title, tile.art, wide) { EmptyView() } }
                }
                ForEach(content.features.dropFirst(2)) { feature($0, wide) }
            }
            .padding(.horizontal, plan.gap * 0.75)
            .frame(height: wide * 1.25 + 24)
        }
        .scrollIndicators(.hidden).scrollClipDisabled()
        .frame(width: size.width, height: wide * 1.25 + 24)
        .accessibilityElement(children: .contain).accessibilityIdentifier("home.news")
    }

    private func feature(_ feature: ArenaFeature, _ wide: CGFloat) -> some View {
        LookHomeButton(role: .feature(feature), content: content) {
            Group {
                if let countdown = feature.countdown {
                    plate(feature.title, feature.art, wide) { LookCountdown(end: countdown.at) { line($0) }.accessibilityIdentifier("home.feature.\(feature.id).countdown") }
                } else if feature.id == "pass" {
                    plate(feature.kicker, feature.art, wide) { EmberBar(share: content.pass == nil ? 1 : content.passShare, tint: Color(hex: 0xFFC247)).padding(.horizontal, 5) }
                } else {
                    plate(feature.kicker, feature.art, wide) { EmptyView() }
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(feature.kicker), \(feature.title)")
        }
        .overlay(alignment: .topTrailing) {
            if feature.dismiss != nil {
                LookHomeButton(role: .dismiss(feature), content: content) { EmberIconFace(symbol: "xmark", size: 28) }.offset(x: 14, y: -12)
            }
        }
    }

    private func plate<Foot: View>(_ name: String, _ art: ArenaHomeArt, _ wide: CGFloat, @ViewBuilder foot: @escaping () -> Foot) -> some View {
        EmberPageTile(name: name, commander: art.card, shipped: art.card == nil ? art.asset : nil, colors: Self.colors(art), width: wide, bare: Foot.self == EmptyView.self, foot: foot)
    }

    /// The colours of the commanders in the app's own pictures, for the plates' rims.
    private static func colors(_ art: ArenaHomeArt) -> [String] {
        switch art.asset {
        case "home-art-yshtola": ["U"]
        case "home-art-giada": ["W"]
        case "home-art-edgar-markov", "home-art-ur-dragon": ["R"]
        case "home-art-miirym": ["G"]
        case "home-art-atraxa": ["W", "U", "B", "G"]
        default: []
        }
    }

    private func line(_ text: String) -> some View {
        Text(text).font(EmberStyle.font(.label, 15, .heavy)).monospacedDigit().foregroundStyle(Color(hex: 0xFFE9C4)).lineLimit(1).minimumScaleFactor(13 / 15)
    }
}

/// Where Home's parts stand, from the foot up: Play, the plates, the name; what is left is the commander's.
struct EmberHomePlan: Equatable {
    let size: CGSize, above: CGFloat
    let play: CGRect, plate: CGFloat, gap: CGFloat
    /// The top of the plates, and the line the commander's feet stand on.
    let stage: CGFloat, feet: CGFloat
    let ribbon: CGSize
    let head: CGFloat = 30
    let picture: CGSize, lift: CGFloat

    init(size: CGSize, above: CGFloat) {
        self.size = size; self.above = above
        let short = size.height < 640
        let tall: CGFloat = short ? 64 : 80
        play = CGRect(x: (size.width - min(size.width * 0.63, 290)) / 2, y: size.height - tall - (short ? 20 : 26), width: min(size.width * 0.63, 290), height: tall)
        // Three and the edge of a fourth, so one sees that they slide.
        gap = 18
        plate = min(122, max(84, min((size.width - 3.5 * 18) / 3.25, (size.height - 300) * 0.28)))
        stage = play.minY - plate * 1.25 - 30
        ribbon = CGSize(width: min(size.width * 0.82, 360), height: short ? 54 : 62)
        feet = stage - ribbon.height - 28
        // The painting's stage (its middle is at 0.435 of its height) lies under the feet; it always covers the page.
        let high = max(size.height + above + 100, (size.width * 1848 / 854)), wide = high * 854 / 1848
        picture = CGSize(width: max(wide, size.width), height: max(wide, size.width) * 1848 / 854)
        lift = min(max(0, picture.height * 0.44 - (feet + above)), max(0, picture.height - size.height - above))
    }
}
