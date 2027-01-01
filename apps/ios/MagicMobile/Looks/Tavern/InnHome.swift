import SwiftUI
import UIKit

/// Home in Tavern: the inn's own room. The sign over the hearth shows what is on, your deck stands on the table in its box, and Play
/// glows between it and your rank.
struct InnHome: View {
    let content: ArenaHomeContent
    let size: CGSize
    let chooseDeck: () -> Void
    @State private var shown: String?
    @State private var figures: [String: AnyView] = [:]
    @State private var slide: CGFloat = 0
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let plan = InnHomePlan(size: size, above: proxy.safeAreaInsets.top)
            ZStack(alignment: .topLeading) {
                InnRoom(width: size.width, lift: plan.lift).offset(y: -plan.above).allowsHitTesting(false)
                foot(plan)
                sign(plan)
                MenuHeader(name: content.name, rank: content.rank, rankTitle: content.rankTitle, friendsOnline: content.friendsOnline, unread: content.unread,
                           profile: content.openProfile, friends: content.friends, settings: content.settings)
                    .frame(width: size.width)
                // A breath of dark, so the words read over the fire and the moonlight.
                LinearGradient(colors: [InnStyle.night.opacity(0), InnStyle.night.opacity(0.62), InnStyle.night.opacity(0.5), InnStyle.night.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(width: size.width, height: 104).offset(y: plan.passTop - 26).allowsHitTesting(false)
                if plan.mug {
                    ZStack(alignment: .topLeading) {
                        // Where it stands: dark under the foot, softer away from the fire.
                        Ellipse().fill(.black.opacity(0.66)).frame(width: 62, height: 13).blur(radius: 3).offset(x: 20, y: 72)
                        Ellipse().fill(.black.opacity(0.36)).frame(width: 78, height: 18).blur(radius: 8).offset(x: 24, y: 71)
                        Inn3D(.mug, zoom: plan.zoom).scaleEffect(1 / plan.zoom, anchor: .topLeading)
                    }
                    .frame(width: 88, height: 88, alignment: .topLeading).scaleEffect(plan.zoom, anchor: .topLeading)
                    .offset(x: 307 * plan.zoom, y: plan.y(481.5)).allowsHitTesting(false)
                }
                pass.frame(width: plan.passWidth, height: 52).lookArrive(1).offset(x: 22, y: plan.passTop)
                table(plan).lookArrive(2)
                ways.frame(width: size.width, height: 44).lookArrive(3).offset(y: size.height - 46)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .frame(width: size.width, height: size.height)
    }

    /// The table falls dark towards the pages' bar.
    private func foot(_ plan: InnHomePlan) -> some View {
        LinearGradient(colors: [InnStyle.night.opacity(0), InnStyle.night.opacity(0.9)], startPoint: .top, endPoint: .bottom)
            .frame(width: size.width, height: 130).offset(y: size.height - 100).allowsHitTesting(false)
    }

    // MARK: What is on

    private func sign(_ plan: InnHomePlan) -> some View {
        let ids = content.features.map(\.id), at = shown.flatMap { ids.firstIndex(of: $0) } ?? 0
        let box = CGSize(width: 330 * plan.zoom, height: 335 * plan.zoom), current = ids.indices.contains(at) ? ids[at] : ""
        return ZStack(alignment: .topLeading) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(content.features) { feature in
                        page(feature, box: box, zoom: plan.zoom).frame(width: box.width, height: box.height)
                            .background {
                                GeometryReader { inner in
                                    Color.clear.preference(key: InnSlide.self, value: feature.id == current ? inner.frame(in: .named("inn.sign")).minX : nil)
                                }
                            }
                            .id(feature.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden).scrollTargetBehavior(.paging).scrollPosition(id: $shown).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .frame(width: box.width, height: box.height)
            .coordinateSpace(name: "inn.sign")
            .onPreferenceChange(InnSlide.self) { slide = $0 ?? 0 }
            .clipShape(InnSignShape(), style: FillStyle(eoFill: true))
            .overlay { InnSignShape().stroke(.black.opacity(0.45), lineWidth: 2).allowsHitTesting(false) }
            .accessibilityElement(children: .contain).accessibilityIdentifier("home.news")
            if let head = figures[current] {
                head.offset(x: slide).opacity(max(0, 1 - abs(slide) / 40)).id(current).transition(.opacity)
            }
            if ids.count > 1 {
                HStack(spacing: 6) {
                    ForEach(ids.indices, id: \.self) { index in
                        Circle().fill(index == at ? InnStyle.notice : Color(hex: 0xE0B064, opacity: 0.5)).frame(width: index == at ? 8 : 5, height: index == at ? 8 : 5)
                    }
                }
                .frame(width: box.width, height: 10).offset(y: 295 * plan.zoom)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: at)
                .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        .offset(x: InnRoom.sign.minX * plan.zoom, y: plan.y(InnRoom.sign.minY))
    }

    private func page(_ feature: ArenaFeature, box: CGSize, zoom: CGFloat) -> some View {
        LookHomeButton(role: .feature(feature), content: content) {
            ZStack(alignment: .bottom) {
                InnSignArt(source: feature.art.card.map { .card($0) } ?? .asset(feature.art.asset, focus: feature.art.focus.x), zoom: zoom,
                           over: { head in withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { figures[feature.id] = head } })
                LinearGradient(stops: [.init(color: Color(hex: 0x03120D, opacity: 0), location: 0.5), .init(color: Color(hex: 0x03120D, opacity: 0.62), location: 0.68),
                                       .init(color: Color(hex: 0x03120D, opacity: 0.72), location: 1)], startPoint: .top, endPoint: .bottom)
                VStack(spacing: 2) {
                    Text(feature.kicker).font(InnStyle.label(15, .heavy)).foregroundStyle(InnStyle.second).lineLimit(1).minimumScaleFactor(13 / 15)
                    Text(feature.title).font(InnStyle.font(.title, 23)).foregroundStyle(Color(hex: 0xFFDC92)).lineLimit(2).minimumScaleFactor(0.66).multilineTextAlignment(.center)
                    if let countdown = feature.countdown {
                        LookCountdown(end: countdown.at) { Text("\(countdown.label) \($0)").font(InnStyle.label(16, .heavy)).monospacedDigit().foregroundStyle(InnStyle.ink) }
                            .lineLimit(1).minimumScaleFactor(13 / 16).accessibilityIdentifier("home.feature.\(feature.id).countdown")
                    }
                }
                .innOnWood()
                .frame(width: 244 * zoom).padding(.bottom, 45 * zoom)
            }
            .frame(width: box.width, height: box.height)
        }
        .overlay(alignment: .topTrailing) {
            if feature.dismiss != nil {
                LookHomeButton(role: .dismiss(feature), content: content) {
                    Image("inn-close").resizable().frame(width: 17, height: 17).foregroundStyle(InnStyle.ink)
                        .frame(width: 32, height: 32).background(Circle().fill(InnStyle.night.opacity(0.72)))
                }
                .padding(.trailing, 28 * zoom).padding(.top, 72 * zoom)
            }
        }
    }

    // MARK: The season pass, on the table's far side

    private var pass: some View {
        LookHomeButton(role: .pass, content: content) {
            VStack(alignment: .leading, spacing: 6) {
                Text(content.pass?.title ?? String(localized: "Season pass")).font(InnStyle.font(.title, 17)).foregroundStyle(Color(hex: 0xFFEFD2)).lineLimit(1).minimumScaleFactor(0.76)
                HStack(spacing: 10) {
                    InnBar(share: content.pass == nil ? 1 : content.passShare, tint: InnStyle.notice).frame(height: 7)
                    Text(content.pass.map { String(localized: "\($0.left) XP to go") } ?? String(localized: "Every reward is yours"))
                        .font(InnStyle.label(15, .heavy)).monospacedDigit().foregroundStyle(InnStyle.picked).lineLimit(1).fixedSize()
                }
            }
            .innOnWood()
        }
    }

    // MARK: Your deck, Play and your rank

    private func table(_ plan: InnHomePlan) -> some View {
        ZStack(alignment: .topLeading) {
            LookHomeButton(role: .deck(chooseDeck), content: content) {
                HStack(alignment: .top, spacing: 0) {
                    InnCaseView(kind: .hero, commander: content.deck?.commander, colors: content.deck?.colors ?? [], width: plan.boxWidth)
                        // The lock in the clasp's place opens your decks.
                        .overlay(alignment: .top) { InnSwap().offset(y: plan.boxWidth * 0.13 - 6) }
                        .padding(.leading, 11 * plan.zoom)
                        .frame(width: plan.middle.lowerBound, height: plan.boxHeight, alignment: .bottomLeading)
                    VStack(spacing: 1) {
                        Text(content.deck?.name ?? String(localized: "Choose a deck")).font(InnStyle.font(.title, 20)).foregroundStyle(Color(hex: 0xFFEFD2))
                            .lineLimit(2).minimumScaleFactor(0.6).lineSpacing(-3).multilineTextAlignment(.center)
                        if let bracket = content.bracket { Text(bracket.name).font(InnStyle.label(16, .heavy)).foregroundStyle(InnStyle.picked).lineLimit(1).minimumScaleFactor(13 / 16) }
                    }
                    .innOnWood()
                    .frame(width: plan.middle.upperBound - plan.middle.lowerBound, height: plan.nameHeight, alignment: .bottom)
                }
                .frame(width: plan.middle.upperBound, height: plan.boxHeight, alignment: .topLeading)
            }
            .offset(y: plan.boxTop)
            LookHomeButton(role: .rank, content: content) {
                VStack(spacing: 2) {
                    Text(content.rankTitle ?? content.rank.title).font(InnStyle.font(.title, 17)).foregroundStyle(Color(hex: 0xFFEFD2)).lineLimit(2).minimumScaleFactor(0.77).multilineTextAlignment(.center).innOnWood()
                        .frame(height: 40, alignment: .bottom)
                    RankEmblem(tier: content.rank.tier, size: plan.medal).saturation(content.rankTitle == nil ? 1 : 0.1)
                        .shadow(color: .black.opacity(0.6), radius: 5, y: 5)
                }
                .frame(width: size.width - plan.middle.upperBound - 6)
            }
            .offset(x: plan.middle.upperBound, y: plan.base - plan.medal - 44)
            LookHomeButton(role: .play, content: content) {
                InnMenuButton(model: LookMenuButtonModel(font: InnStyle.font(.title, 32), play: true), label: AnyView(Text(String(localized: "Play"))))
                    .frame(width: plan.play.width, height: plan.play.height)
            }
            .offset(x: plan.play.minX, y: plan.play.minY)
        }
    }

    // MARK: The ways in

    private var ways: some View {
        ViewThatFits(in: .horizontal) {
            row(18)
            row(15)
            ScrollView(.horizontal) { HStack(spacing: 24) { ForEach(content.tiles) { way($0, 17) } }.padding(.horizontal, 22) }.scrollIndicators(.hidden)
        }
    }

    private func row(_ type: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(content.tiles.enumerated()), id: \.element.id) { index, tile in
                if index > 0 { Spacer(minLength: 10) }
                way(tile, type)
            }
        }
        .padding(.horizontal, type > 16 ? 22 : 14)
    }

    private func way(_ tile: ArenaHomeTile, _ type: CGFloat) -> some View {
        LookHomeButton(role: .tile(tile), content: content) {
            Text(tile.title).font(InnStyle.label(type, .heavy)).foregroundStyle(InnStyle.ink).innOnWood().lineLimit(1).fixedSize()
        }
    }
}

private struct InnSlide: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = nextValue() ?? value }
}

/// Where Home's parts stand. The room is as wide as the phone; what a short phone lacks comes from the beam above the sign, then from
/// the deck box.
struct InnHomePlan: Equatable {
    let size: CGSize, above: CGFloat, zoom: CGFloat
    let lift: CGFloat
    /// The foot of the box and the medal, over the ways in.
    let base: CGFloat, boxHeight: CGFloat, medal: CGFloat
    /// The name and Play stand between the box and the medal.
    let middle: Range<CGFloat>, play: CGRect
    let passTop: CGFloat, passWidth: CGFloat, mug: Bool

    var boxTop: CGFloat { base - boxHeight }
    /// Clear of Play, which starts just left of the middle.
    var boxWidth: CGFloat { min(boxHeight / InnCase.Kind.hero.tall, play.minX - 11 * zoom - 7) }
    var nameHeight: CGFloat { play.minY - 4 - boxTop }
    /// A height in the painting, on this page.
    func y(_ painted: CGFloat) -> CGFloat { painted * zoom - above - lift }

    init(size: CGSize, above: CGFloat) {
        self.size = size
        self.above = above
        zoom = InnRoom.zoom(size.width)
        base = size.height - 52
        let sign = 412 * zoom - above
        // The sign's shoulders stay clear of the header.
        lift = min(max(0, sign + 72 + 128 * zoom - base), max(0, 118 * zoom - above - 46))
        let foot = sign - lift
        boxHeight = min(163 * zoom, max(100, base - foot - 72))
        medal = min(88 * zoom, boxHeight * 0.62)
        middle = (136 * zoom * min(1, boxHeight / (163 * zoom)))..<(size.width - 104 * zoom)
        let tall: CGFloat = boxHeight > 140 ? 64 : 56
        play = CGRect(x: middle.lowerBound - 8, y: base - tall - 6, width: middle.upperBound - middle.lowerBound + 14, height: tall)
        let gap = base - boxHeight - foot
        passTop = foot + max(6, (gap - 52) * 0.62)
        mug = base - medal - 44 >= 566 * zoom - above - lift
        passWidth = mug ? 268 * zoom : size.width - 44
    }
}
