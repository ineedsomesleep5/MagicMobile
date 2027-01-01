import SwiftUI

/// Where everything on Home stands. Heights are measured in the middle of the screen; every line climbs to the right from there.
private struct InkHomePlan {
    let size: CGSize
    let play: CGFloat, strip: CGFloat, news: CGFloat
    /// The upper edges, in the middle of the screen.
    var stripTop: CGFloat { size.height - play - strip }
    var newsTop: CGFloat { stripTop - news }
    /// The line your deck's bracket stands on, under its name.
    static let foot: CGFloat = 38

    init(size: CGSize) {
        self.size = size
        play = min(132, max(90, size.height * 0.16))
        strip = min(118, max(82, size.height * 0.142))
        news = min(128, max(90, size.height * 0.15))
    }

    /// A height on a climbing line, at `x`.
    func climb(_ y: CGFloat, at x: CGFloat) -> CGFloat { y - InkClimb.slope * (x - size.width / 2) }

    /// The cut your commander stands in, and the narrow one beside it.
    var panel: InkQuad {
        let w = size.width, top = ArenaMenuStyle.barHeight + 10
        return InkQuad(corners: [CGPoint(x: w * 0.056, y: top + w * 0.1), CGPoint(x: w * 0.764, y: top),
                                CGPoint(x: w * 0.69, y: climb(newsTop, at: w * 0.69) + 4), CGPoint(x: -w * 0.03, y: climb(newsTop, at: -w * 0.03) + 4)])
    }
    var second: InkQuad {
        let w = size.width, top = ArenaMenuStyle.barHeight + 26
        return InkQuad(corners: [CGPoint(x: w * 0.785, y: top + w * 0.03), CGPoint(x: w + 6, y: top),
                                CGPoint(x: w + 6, y: climb(newsTop, at: w) + 4), CGPoint(x: w * 0.712, y: climb(newsTop, at: w * 0.712) + 4)])
    }
}

/// Home in Ink: your commander stepping out of a cut in a field of your deck's colour, its name across it, what's on and the ways in
/// climbing to the right below, and Play as the one great stroke.
struct InkHome: View {
    let content: ArenaHomeContent
    let size: CGSize
    let chooseDeck: () -> Void
    @Environment(\.lookTint) private var given
    @State private var shown: String?

    private var tint: LookTint {
        if given != .none { return given }
        guard let deck = content.deck else { return .many }
        return LookTint(colors: Set(deck.colors))
    }
    private var accent: UInt32 { InkStyle.accent(tint) }
    private var bone: Color { Color(hex: InkStyle.bone) }
    private var black: Color { Color(hex: InkStyle.ink) }

    var body: some View {
        let plan = InkHomePlan(size: size), name = nameFit(plan)
        ZStack(alignment: .topLeading) {
            field(plan)
            deck(plan, name: name).lookArrive(1)
            pass(plan, under: name).lookArrive(2)
            play(plan).lookArrive(3)
            across(plan).lookArrive(4)
            MenuHeader(name: content.name, rank: content.rank, rankTitle: content.rankTitle, friendsOnline: content.friendsOnline, unread: content.unread,
                       profile: content.openProfile, friends: content.friends, settings: content.settings)
                .frame(width: size.width)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .environment(\.lookTint, tint == .none ? given : tint)
    }

    // MARK: The field and the commander

    private func field(_ plan: InkHomePlan) -> some View {
        GeometryReader { proxy in
            let above = proxy.safeAreaInsets.top, w = size.width, cut = plan.panel
            ZStack(alignment: .topLeading) {
                Color(hex: accent).frame(width: w, height: above + plan.newsTop + w * InkClimb.slope).offset(y: -above)
                InkCap(above: above, width: w).offset(y: -above)
                Image("ink-burst").resizable().foregroundStyle(black)
                    .frame(width: w * 0.92, height: w * 1.38).offset(x: -w * 0.19, y: 30)
                InkHero(name: content.deck?.commander ?? "", colors: content.deck?.colors ?? [], accent: accent, panel: cut, second: plan.second, width: w + 6)
                slash(plan)
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// The blade's line between the two cuts.
    private func slash(_ plan: InkHomePlan) -> some View {
        let w = size.width, head = CGPoint(x: w * 0.777, y: ArenaMenuStyle.barHeight - 4), foot = CGPoint(x: w * 0.698, y: plan.climb(plan.newsTop, at: w * 0.698) + 8)
        let long = hypot(head.x - foot.x, head.y - foot.y)
        return Image("ink-slash").resizable().foregroundStyle(bone)
            .frame(width: long * 1.06, height: 17)
            .rotationEffect(.radians(atan2(foot.y - head.y, foot.x - head.x)))
            .position(x: (head.x + foot.x) / 2, y: (head.y + foot.y) / 2)
    }

    // MARK: Your deck

    private func nameFit(_ plan: InkHomePlan) -> InkShout.Fit {
        let room = plan.newsTop - ArenaMenuStyle.barHeight - InkHomePlan.foot
        return InkShout.fit(content.deck?.name ?? String(localized: "Choose a deck"), width: size.width * 0.86, height: room * 0.48, tall: min(60, size.width * 0.15))
    }

    private func deck(_ plan: InkHomePlan, name: InkShout.Fit) -> some View {
        LookHomeButton(role: .deck(chooseDeck), content: content) {
            ZStack(alignment: .bottom) {
                VStack(spacing: -1) {
                    Image("ink-sheet-edge").resizable().frame(width: size.width, height: 60)
                    Rectangle().frame(width: size.width, height: 30)
                }
                .foregroundStyle(black).offset(y: 30)
                VStack(alignment: .leading, spacing: 0) {
                    InkShout(fit: name, drop: 4).fixedSize().padding(.leading, 11)
                    HStack(spacing: 8) {
                        if let deck = content.deck { ArenaPips(colors: deck.colors, size: 20).padding(.leading, 6) }
                        Spacer(minLength: 0)
                        if let bracket = content.bracket {
                            Text(bracket.title).font(InkStyle.font(.label, 21)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        Image(sign: "arrow.left.arrow.right").font(.system(size: 16, weight: .heavy))
                    }
                    .foregroundStyle(Color(hex: accent)).padding(.horizontal, 14).frame(height: InkHomePlan.foot)
                }
                .frame(width: size.width, alignment: .leading)
            }
            .frame(width: size.width, height: plan.newsTop - ArenaMenuStyle.barHeight, alignment: .bottom)
            .modifier(InkClimb())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([content.deck?.name ?? String(localized: "Choose a deck"), content.bracket?.title].compactMap(\.self).joined(separator: ", "))
        }
        .offset(y: ArenaMenuStyle.barHeight)
    }

    // MARK: The season pass, on a slip of paper

    private func pass(_ plan: InkHomePlan, under name: InkShout.Fit) -> some View {
        let title = content.pass?.title ?? String(localized: "Season pass")
        let left = content.pass.map { String(localized: "\($0.left) XP to go") } ?? String(localized: "Every reward is yours")
        let width = min(max(InkStyle.unit(title, .label) * 18, InkStyle.unit(left, .text) * 15) * 1.2 + 2, size.width * 0.4)
        return LookHomeButton(role: .pass, content: content) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(InkStyle.font(.label, 18)).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                Text(left).font(InkStyle.font(.text, 15)).lineLimit(1).minimumScaleFactor(0.87)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Rectangle().opacity(0.25)
                        Rectangle().frame(width: proxy.size.width * (content.pass == nil ? 1 : min(max(content.passShare, 0), 1)))
                    }
                }
                .frame(height: 4).padding(.top, 3)
            }
            .frame(width: width, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(black)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background { bone.background(black.offset(x: 4, y: 5)) }
        }
        // Its foot is always over the deck's name, however many lines that takes.
        .frame(width: size.width - 6, height: max(60, plan.newsTop - InkHomePlan.foot - name.height - 8), alignment: .bottomTrailing)
        .modifier(InkClimb())
    }

    // MARK: What's on and the ways in

    /// One bone sheet across the page: a wide picture to swipe, and under it the ways in.
    private func across(_ plan: InkHomePlan) -> some View {
        VStack(spacing: 0) {
            news(plan).frame(width: size.width, height: plan.news - 8).padding(.vertical, 4)
            ways(plan).frame(width: size.width, height: plan.strip)
        }
        .background(bone)
        .modifier(InkClimb())
        .offset(y: plan.newsTop)
    }

    private func news(_ plan: InkHomePlan) -> some View {
        let ids = content.features.map(\.id), at = shown.flatMap { ids.firstIndex(of: $0) } ?? 0
        return ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(content.features) { feature in
                    page(feature).frame(width: size.width, height: plan.news - 8).id(feature.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden).scrollTargetBehavior(.paging).scrollPosition(id: $shown).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background(black)
        .overlay(alignment: .bottomTrailing) {
            if ids.count > 1 {
                HStack(spacing: 2) {
                    ForEach(ids.indices, id: \.self) { index in
                        InkSlab(cut: 3, rise: 0).fill(index == at ? Color(hex: accent) : bone.opacity(0.5)).frame(width: index == at ? 18 : 9, height: 6)
                    }
                }
                .padding(.horizontal, 7).padding(.vertical, 5).background(InkSlab(cut: 4, rise: 0).fill(black))
                .padding(.trailing, 10).padding(.bottom, 5).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("home.news")
    }

    private func page(_ feature: ArenaFeature) -> some View {
        LookHomeButton(role: .feature(feature), content: content) {
            ZStack(alignment: .leading) {
                black
                InkUpright { ArenaFocusedArt(art: feature.art) }.frame(width: size.width * 0.68).frame(maxWidth: .infinity, alignment: .trailing)
                LinearGradient(stops: [.init(color: black, location: 0.32), .init(color: black.opacity(0.8), location: 0.5), .init(color: black.opacity(0), location: 0.74)],
                               startPoint: .leading, endPoint: .trailing)
                VStack(alignment: .leading, spacing: 1) {
                    Text(feature.title.uppercased()).font(InkStyle.font(.display, 28)).foregroundStyle(bone)
                        .lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.leading)
                    Group {
                        if let countdown = feature.countdown {
                            LookCountdown(end: countdown.at) { Text("\(countdown.label) \($0)") }.accessibilityIdentifier("home.feature.\(feature.id).countdown")
                        } else {
                            Text(feature.kicker)
                        }
                    }
                    .font(InkStyle.font(.label, 19)).foregroundStyle(Color(hex: accent)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .padding(.leading, 18).padding(.vertical, 4)
                .frame(width: size.width * 0.6, alignment: .leading)
            }
            .clipped()
        }
        .overlay(alignment: .topTrailing) {
            if feature.dismiss != nil {
                LookHomeButton(role: .dismiss(feature), content: content) {
                    Image(sign: "xmark").font(.system(size: 14, weight: .black)).foregroundStyle(bone)
                        .frame(width: 30, height: 28).background(InkSlab(cut: 5, rise: 0).fill(black))
                }
            }
        }
    }

    private func ways(_ plan: InkHomePlan) -> some View {
        let gap: CGFloat = 5, count = CGFloat(max(content.tiles.count, 1)), bleed: CGFloat = 5
        let width = (size.width + 2 * bleed - gap * (count - 1)) / count, height = plan.strip - 9
        return HStack(spacing: gap) {
            ForEach(content.tiles) { tile in
                LookHomeButton(role: .tile(tile), content: content) { way(tile, width: width, height: height, inward: tile.id == content.tiles.first?.id ? 4 : tile.id == content.tiles.last?.id ? -4 : 0) }.frame(width: width, height: height)
            }
        }
        .frame(width: size.width, height: plan.strip - 5, alignment: .top)
        .frame(height: plan.strip, alignment: .top)
    }

    private func way(_ tile: ArenaHomeTile, width: CGFloat, height: CGFloat, inward: CGFloat) -> some View {
        let fit = InkShout.fit(tile.title, width: width - 8 - 2 * abs(inward), height: height * 0.62, tall: 20, edge: 3.5, most: 2)
        return ZStack(alignment: .bottom) {
            Group {
                if tile.id == "ranked" {
                    ZStack {
                        Color(hex: accent)
                        Image("ink-halftone").resizable().scaledToFill().foregroundStyle(black.opacity(0.8)).frame(width: width, height: height, alignment: .bottom)
                        InkUpright { RankEmblem(tier: content.rank.tier, size: min(width, height) * 0.92).saturation(content.rankTitle == nil ? 1 : 0).offset(y: -height * 0.1) }
                    }
                } else {
                    InkUpright { ArenaFocusedArt(art: tile.art) }
                }
            }
            .frame(width: width, height: height)
            .background(black)
            .clipShape(InkSlab(cut: 9, rise: 0))
            InkShout(fit: fit, edge: 3.5, alignment: .center).fixedSize().offset(x: inward, y: 2)
        }
        .frame(width: width, height: height)
    }

    // MARK: Play

    private func play(_ plan: InkHomePlan) -> some View {
        let height = plan.play, fit = InkShout.fit(String(localized: "Play"), width: size.width * 0.72, height: height * 0.8, tall: height * 0.62, edge: 0, most: 1)
        return LookHomeButton(role: .play, content: content) {
            ZStack {
                black.padding(.top, -size.width * InkClimb.slope)
                Image("ink-play").resizable().foregroundStyle(Color(hex: accent))
                    .frame(width: size.width * 1.24, height: (height + 14) / 0.62)
                    .rotationEffect(.degrees(-4))
                    .position(x: size.width * 0.55, y: height * 0.36)
                InkShout(fit: fit, color: InkStyle.ink, edge: 0).fixedSize().modifier(InkSkew()).modifier(InkClimb(slope: 0.105))
                    .position(x: size.width * 0.42, y: height * 0.52)
            }
            .frame(width: size.width, height: height)
        }
        .offset(y: size.height - height)
    }
}
