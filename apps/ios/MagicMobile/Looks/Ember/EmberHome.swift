import SwiftUI

/// Home in Ember: your commander as large as the page before the moonlit town, the deck's name in metal letters, one yellow slab, and what
/// is on and the ways in as slanted pictures that slide.
struct EmberHome: View {
    let content: ArenaHomeContent
    let size: CGSize
    let chooseDeck: () -> Void
    @State private var pace = EmberTime.opens ? 1 : EmberTime.quick

    private var name: String { content.deck?.name ?? String(localized: "Choose a deck") }

    var body: some View {
        GeometryReader { proxy in
            let plan = plan(above: proxy.safeAreaInsets.top)
            ZStack(alignment: .topLeading) {
                EmberHero(commander: content.deck?.commander, colors: content.deck?.colors ?? [], scene: plan.scene, from: CGSize(width: -310, height: 0), pace: pace)
                LinearGradient(stops: [.init(color: Color(hex: EmberStyle.ink, opacity: 0), location: 0), .init(color: Color(hex: EmberStyle.ink, opacity: 0.94), location: 0.62), .init(color: Color(hex: EmberStyle.ink), location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(width: size.width, height: size.height - plan.name.minY + 40).offset(y: plan.name.minY - 40).allowsHitTesting(false)
                LookHomeButton(role: .deck(chooseDeck), content: content) { deck(plan) }
                MenuHeader(name: content.name, rank: content.rank, rankTitle: content.rankTitle, friendsOnline: content.friendsOnline, unread: content.unread,
                           profile: content.openProfile, friends: content.friends, settings: content.settings)
                    .frame(width: size.width).emberFly(y: -120, at: 0.22, springs: false, pace: pace)
                tiles(plan).offset(y: plan.tiles.minY)
                LookHomeButton(role: .play, content: content) {
                    EmberMenuButton(model: LookMenuButtonModel(font: EmberStyle.font(.title, plan.play.height * 0.68)), label: AnyView(Text(String(localized: "Play"))))
                        .frame(width: plan.play.width + 6, height: plan.play.height + 7)
                        .overlay { Color.clear.overlay { EmberSweep(size: plan.play.size, after: (0.66 + 0.42) * pace) }.clipShape(EmberPlateShape(slant: 16)).padding(.trailing, 6).padding(.bottom, 7) }
                }
                .offset(x: plan.play.minX, y: plan.play.minY).emberFly(x: 450, at: 0.66, pace: pace)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .frame(width: size.width, height: size.height)
        .onAppear { EmberTime.opens = false }
    }

    /// The name beside the deck's colours and bracket where it is short, under them where it needs the page's width.
    private func plan(above: CGFloat) -> EmberHomePlan {
        func set(_ room: CGFloat) -> ([String], CGFloat) { EmberHeadline.lines(EmberStyle.loud(name), size: EmberHomePlan.letters, room: room, stacked: true) }
        let narrow = set(size.width - 170), beside = narrow.1 >= 44, lines = beside ? narrow : set(size.width - 36)
        return EmberHomePlan(size: size, above: above, lines: lines.0.count, letters: lines.1, beside: beside)
    }

    private func deck(_ plan: EmberHomePlan) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            EmberHeadline(text: name, size: EmberHomePlan.letters, room: plan.name.width, stacked: true, fall: EmberFall(start: 0.34, step: 0.03, pace: pace))
                .frame(width: plan.name.width, height: plan.name.height, alignment: .leading).offset(x: plan.name.minX, y: plan.name.minY)
            badge(plan).emberFly(x: 210, at: 0.56, for: 0.26, springs: false, pace: pace).offset(x: plan.badge.minX, y: plan.badge.minY)
        }
        .frame(width: size.width, height: plan.play.minY - 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, content.bracket?.name].compactMap { $0 }.joined(separator: ", "))
    }

    @ViewBuilder private func badge(_ plan: EmberHomePlan) -> some View {
        let pips = content.deck.map { ArenaPips(colors: $0.colors, size: $0.colors.count > 4 ? 19 : 24) }
        let bracket = content.bracket.map { bracket in
            EmberLine(text: bracket.name, size: 18, edge: 0, align: .center).padding(.horizontal, 12).frame(height: 27).background { EmberPlate(slant: 6, edge: EmberStyle.edge(true)) }
        }
        if plan.badge.height > 40 {
            VStack(alignment: .trailing, spacing: 9) { pips; bracket }.frame(width: plan.badge.width, height: plan.badge.height, alignment: .bottomTrailing)
        } else {
            HStack(spacing: 12) { pips; bracket; Spacer(minLength: 0) }.frame(width: plan.badge.width, height: plan.badge.height)
        }
    }

    // MARK: What is on, and the ways in

    private func tiles(_ plan: EmberHomePlan) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 6) {
                ForEach(Array(content.features.prefix(2).enumerated()), id: \.element.id) { index, one in feature(one, plan.tile).emberFly(y: 210, at: 0.6 + Double(index) * 0.06, pace: pace) }
                ForEach(content.tiles) { tile in
                    LookHomeButton(role: .tile(tile), content: content) { panel(tile.title, tile.art, plan.tile) { nil } }.emberFly(y: 210, at: 0.72, pace: pace)
                }
                ForEach(content.features.dropFirst(2)) { feature($0, plan.tile) }
            }
            .padding(.leading, 14).padding(.trailing, 20)
            .frame(height: plan.tile.height + 8, alignment: .top)
        }
        .scrollIndicators(.hidden).scrollClipDisabled()
        .frame(width: size.width, height: plan.tile.height + 8)
        .accessibilityElement(children: .contain).accessibilityIdentifier("home.news")
    }

    private func feature(_ feature: ArenaFeature, _ tile: CGSize) -> some View {
        LookHomeButton(role: .feature(feature), content: content) {
            Group {
                if let countdown = feature.countdown {
                    LookCountdown(end: countdown.at) { left in panel(feature.title, feature.art, tile) { left } }.accessibilityIdentifier("home.feature.\(feature.id).countdown")
                } else if feature.id == "pass" {
                    panel(feature.kicker, feature.art, tile, bar: content.pass == nil ? 1 : content.passShare) { nil }
                } else {
                    panel(feature.kicker, feature.art, tile) { nil }
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(feature.kicker), \(feature.title)")
        }
        .overlay(alignment: .topTrailing) {
            if feature.dismiss != nil {
                LookHomeButton(role: .dismiss(feature), content: content) { EmberIconFace(symbol: "xmark", size: 28) }.offset(x: 12, y: -14)
            }
        }
    }

    private func panel(_ name: String, _ art: ArenaHomeArt, _ tile: CGSize, bar: Double? = nil, sub: () -> String?) -> some View {
        let box = CGSize(width: tile.width - 6, height: tile.height - 6), sub = sub()
        return EmberArtPanel(commander: art.card, shipped: art.card == nil ? art : nil, size: box) {
            VStack(alignment: .leading, spacing: 4) {
                EmberPanelWords(title: name, sub: sub, size: 23, room: box.width - 20)
                if let bar { EmberBar(share: bar, tint: .white).padding(.horizontal, 9).padding(.bottom, 9) }
            }
        }
        .frame(width: tile.width, height: tile.height, alignment: .topLeading)
    }
}
