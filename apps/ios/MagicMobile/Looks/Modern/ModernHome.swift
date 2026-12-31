import SwiftUI
import UIKit

/// Home in Modern: your commander's art from edge to edge, its name as large as the screen allows, and Play. What is on slides past
/// over the art; the ways in are four words at the foot.
struct ModernHome: View {
    let content: ArenaHomeContent
    let size: CGSize
    let chooseDeck: () -> Void

    private var tint: LookTint { LookTint(colors: Set(content.deck?.colors ?? [])) }
    private var accent: UInt32 { ModernStyle.accent(content.deck == nil ? .none : tint) }

    var body: some View {
        let plan = ModernHomePlan(size: size, commander: content.deck?.commander)
        ZStack(alignment: .topLeading) {
            GeometryReader { proxy in
                ModernHero(plan: plan, commander: content.deck?.commander, colors: content.deck?.colors ?? [], tint: tint, accent: accent, stand: content.features.first?.art, above: proxy.safeAreaInsets.top)
            }
            MenuHeader(name: content.name, rank: content.rank, rankTitle: content.rankTitle, friendsOnline: content.friendsOnline, unread: content.unread,
                       profile: content.openProfile, friends: content.friends, settings: content.settings)
            features(plan).frame(width: size.width, height: plan.featuresHeight).offset(y: plan.featuresTop)
            if plan.hand { hand.frame(width: size.width).offset(y: plan.playTop - 86) }
            deck.frame(width: size.width).frame(height: 58).offset(y: plan.deckTop)
            foot(plan).frame(width: size.width, height: 92, alignment: .bottom).offset(y: plan.playTop + plan.playHeight - 92)
            ways.frame(width: size.width, height: 44).offset(y: plan.waysTop)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // MARK: What is on

    private func features(_ plan: ModernHomePlan) -> some View {
        let count = content.features.count
        // Two stand beside each other; the edge of a third says that there is more.
        let width = count == 1 ? size.width - 40 : (size.width - 58) / (count == 2 ? 2 : 2.14)
        return ScrollView(.horizontal) {
            HStack(alignment: .bottom, spacing: 18) {
                ForEach(content.features) { feature in
                    featureView(feature, width: width).frame(width: width, height: plan.featuresHeight, alignment: .bottomLeading)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .accessibilityElement(children: .contain).accessibilityIdentifier("home.news")
    }

    private func featureView(_ feature: ArenaFeature, width: CGFloat) -> some View {
        LookHomeButton(role: .feature(feature), content: content) {
            VStack(alignment: .leading, spacing: 2) {
                Text(feature.kicker).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: accent)).lineLimit(1).minimumScaleFactor(13 / 14)
                    .padding(.trailing, feature.dismiss == nil ? 0 : 34)
                Text(feature.title).font(ModernStyle.font(.serif(.bold), size: 22)).foregroundStyle(ModernStyle.ink)
                    .lineLimit(3).minimumScaleFactor(0.68).multilineTextAlignment(.leading)
                if let countdown = feature.countdown {
                    LookCountdown(end: countdown.at) { Text("\(countdown.label) \($0)").font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(Color(hex: accent)) }
                        .lineLimit(1).minimumScaleFactor(13 / 14).padding(.top, 1).accessibilityIdentifier("home.feature.\(feature.id).countdown")
                }
            }
            .shadow(color: .black.opacity(0.9), radius: 4, y: 1)
            .frame(width: width, alignment: .leading)
        }
        .overlay(alignment: .topTrailing) {
            if feature.dismiss != nil {
                LookHomeButton(role: .dismiss(feature), content: content) {
                    Image("modern-close").renderingMode(.template).resizable().frame(width: 18, height: 18).foregroundStyle(ModernStyle.ink).shadow(color: .black, radius: 3)
                }
                .offset(x: 8, y: -13)
            }
        }
    }

    // MARK: Your deck

    private var deck: some View {
        LookHomeButton(role: .deck(chooseDeck), content: content) {
            VStack(spacing: 5) {
                HStack(spacing: 7) {
                    Text(content.deck?.name ?? String(localized: "Choose a deck")).font(ModernStyle.font(.serif(.semibold), size: 25)).lineLimit(1).minimumScaleFactor(0.6)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: 0xC9C3B8))
                }
                HStack(spacing: 9) {
                    if let deck = content.deck { ArenaPips(colors: deck.colors, size: 19) }
                    if let bracket = content.bracket { Text(bracket.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(hex: 0xE9E3D7)).lineLimit(1).minimumScaleFactor(13 / 15) }
                }
                .frame(height: 20)
            }
            .foregroundStyle(ModernStyle.ink)
            .shadow(color: ModernStyle.ground, radius: 4)
            .frame(maxWidth: size.width - 48)
        }
    }

    /// Your commander with six of the deck's cards fanned round it, behind Play. A card not known yet shows its back.
    private var hand: some View {
        LookDeckCards(deck: content.deckList) { names in
            let commander = content.deck?.commander, others = names.filter { $0 != commander }
            ZStack(alignment: .top) {
                ForEach([-3, 3, -2, 2, -1, 1, 0], id: \.self) { place in
                    let depth = abs(place)
                    // Filled from the middle outwards, so any backs stand at the ends.
                    let seat = depth * 2 - (place < 0 ? 2 : 1)
                    Group {
                        if let name = place == 0 ? commander : others.indices.contains(seat) ? others[seat] : nil {
                            NativeCardArtworkView(name: name, variant: .board, contentMode: .fit) { _, _ in ArenaCardBack() }.id(name)
                        } else {
                            ArenaCardBack()
                        }
                    }
                    .transition(.identity)
                    .frame(width: 76, height: 106).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .background { ModernHalo(corner: 4, blur: 9, color: .black.opacity(0.75)).offset(y: 3) }
                    .rotationEffect(.degrees(Double(place) * 6.2))
                    .offset(x: CGFloat(place) * 23, y: [0, 10.5, 18, 30.5][depth])
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    // MARK: Play, between the season pass and your rank

    private func foot(_ plan: ModernHomePlan) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            LookHomeButton(role: .pass, content: content) { flank(content.pass?.title ?? String(localized: "Season pass")) { passRing } }
            LookHomeButton(role: .play, content: content) {
                ModernMenuButton(model: LookMenuButtonModel(font: ModernStyle.font(.serif(.heavy), size: 32), play: true), label: AnyView(Text(String(localized: "Play"))))
                    .frame(height: plan.playHeight)
            }
            LookHomeButton(role: .rank, content: content) {
                flank(content.rankTitle ?? content.rank.title) { RankEmblem(tier: content.rank.tier, size: 64).saturation(content.rankTitle == nil ? 1 : 0) }
            }
        }
        .padding(.horizontal, 8)
    }

    private func flank<Picture: View>(_ word: String, @ViewBuilder picture: () -> Picture) -> some View {
        VStack(spacing: 5) {
            picture().frame(width: 64, height: 64)
            Text(word).font(.system(size: 14, weight: .semibold)).foregroundStyle(ModernStyle.ink).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(13 / 14).shadow(color: .black, radius: 3).frame(minHeight: 18)
        }
        .frame(width: 92)
    }

    private var passRing: some View {
        ZStack {
            Circle().fill(ModernStyle.ground.opacity(0.8))
            Circle().strokeBorder(ModernStyle.ink.opacity(0.2), lineWidth: 4)
            Circle().inset(by: 2).trim(from: 0, to: min(1, max(0, content.pass == nil ? 1 : content.passShare)))
                .stroke(ModernStyle.gold, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
            if let pass = content.pass {
                VStack(spacing: -2) {
                    Text("\(pass.left)").font(ModernStyle.font(.serif(.heavy), size: 21)).monospacedDigit().minimumScaleFactor(0.65)
                    Text("XP").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: 0xC9C3B8))
                }
                .foregroundStyle(ModernStyle.ink).lineLimit(1).padding(8)
                .accessibilityElement(children: .ignore).accessibilityLabel(String(localized: "\(pass.left) XP to go"))
            } else {
                Image(systemName: "checkmark").font(.system(size: 22, weight: .semibold)).foregroundStyle(ModernStyle.gold).accessibilityLabel(String(localized: "Every reward is yours"))
            }
        }
        .padding(2)
    }

    // MARK: The ways in

    private var ways: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                ForEach(Array(content.tiles.enumerated()), id: \.element.id) { index, tile in
                    if index > 0 { Spacer(minLength: 12) }
                    way(tile)
                }
            }
            .padding(.horizontal, 20)
            ScrollView(.horizontal) { HStack(spacing: 24) { ForEach(content.tiles) { way($0) } }.padding(.horizontal, 20) }.scrollIndicators(.hidden)
        }
    }

    private func way(_ tile: ArenaHomeTile) -> some View {
        LookHomeButton(role: .tile(tile), content: content) {
            Text(tile.title).font(ModernStyle.font(.serif(.semibold), size: 19)).foregroundStyle(ModernStyle.ink).lineLimit(1).fixedSize()
        }
    }
}

/// Where Home's parts stand, from the foot up. Drawn on 390 x 844; a short phone gives up the hand and some of the title.
struct ModernHomePlan: Equatable {
    let size: CGSize
    let title: String
    let titleSize: CGFloat
    let hand: Bool
    let playHeight: CGFloat, playTop: CGFloat, waysTop: CGFloat, deckTop: CGFloat
    /// The foot and the top of the title's capitals.
    let baseline: CGFloat, capTop: CGFloat
    let featuresTop: CGFloat, featuresHeight: CGFloat

    init(size: CGSize, commander: String?) {
        self.size = size
        hand = size.height >= 670
        playHeight = size.height >= 620 ? 66 : 58
        waysTop = size.height - 58
        playTop = waysTop - 6 - playHeight
        // The pass's ring and the medal stand 26 to 34 above Play.
        deckTop = playTop - (hand ? 86 : 36) - 58
        let room = size.width - 24, face = ModernStyle.Face.serif(.heavy)
        func width(_ name: String) -> CGFloat { ModernInk.width(name, face: face, size: 100) / 100 * 0.985 }
        title = commander.map { name in ModernName.short(name, legendary: true) { width($0) * 74 <= room } } ?? ""
        titleSize = title.isEmpty ? 0 : min(133, size.height * 0.185, room / max(width(title), 0.1)).rounded(.down)
        let tails = title.contains { "gjpqyQ,".contains($0) }
        baseline = deckTop - 8 - titleSize * (tails ? 0.24 : 0.04)
        capTop = baseline - titleSize * 0.69
        featuresHeight = min(118, max(92, capTop - 12 - 46 - 60))
        featuresTop = capTop - 14 - featuresHeight
    }
}

/// The commander's art under the head of the page, its name over it and, where it covers only a little of the name, the figure in
/// front of both.
struct ModernHero: View {
    typealias Drawn = (name: String, art: UIImage, figure: HeroFigure?)
    let plan: ModernHomePlan
    let commander: String?
    let colors: [String]
    let tint: LookTint
    let accent: UInt32
    /// Shown until there is a deck: what is on now.
    let stand: ArenaHomeArt?
    /// The status bar's height: the art runs under it.
    let above: CGFloat
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var arrived: UIImage?
    @State private var shown: Drawn?
    /// The one drawn last, so Home stands complete the moment you come back to it.
    @MainActor static var last: Drawn?

    private var height: CGFloat { above + plan.deckTop + 64 }
    /// The art begins under the clock, so no head stands behind it.
    private var drop: CGFloat { above * 0.75 }
    private var current: Drawn? { [shown, Self.last].compactMap { $0 }.first { $0.name == commander } }

    var body: some View {
        let current = current, place = current.map(place) ?? (rect: .zero, front: [])
        return ZStack(alignment: .topLeading) {
            Group { if commander == nil, let stand { ArenaFocusedArt(art: stand) } else { ArenaColorGlass(colors: colors) } }.frame(width: plan.size.width, height: height)
            if let current { picture(current.figure?.art ?? current.art, at: place.rect).transition(.opacity).id(ObjectIdentifier(current.art)) }
            light
            shades
            name
            if !place.front.isEmpty, let figure = current?.figure?.figure { front(figure, at: place.rect, over: place.front) }
            if let commander {
                // Loads the art by the app's one route, the player's own choice of picture included; this page draws it itself.
                NativeCardArtworkView(name: commander, variant: .inspection, contentMode: .fill, artOnly: true, settled: { arrived = $0 }) { _, _ in Color.clear }
                    .frame(width: 1, height: 1).clipped().opacity(0).id(commander)
            }
        }
        .frame(width: plan.size.width, height: height, alignment: .topLeading)
        .clipped()
        .offset(y: -above)
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: arrived.map(ObjectIdentifier.init)) {
            guard let art = arrived, let commander else { return }
            let figure = await HeroFigure.of(art, name: commander)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { shown = (commander, art, figure) }
            Self.last = (commander, art, figure)
        }
    }

    /// The art fills the head of the page, its figure in the middle as far as the picture allows; and the letters it may stand in front of.
    private func place(_ current: Drawn) -> (rect: CGRect, front: [CGRect]) {
        let screen = plan.size.width, art = current.art.size, ratio = art.height > 0 ? art.width / art.height : 1.4
        let tall = max(height - drop, screen / ratio), wide = tall * ratio
        let rect = CGRect(x: min(0, max(screen - wide, screen / 2 - wide * (current.figure?.focus ?? 0.5))), y: drop, width: wide, height: tall)
        guard let mask = current.figure?.mask, plan.titleSize > 0 else { return (rect, []) }
        return (rect, HeroFigure.crossed(mask, letters: letters, art: rect))
    }

    /// Where each letter of the title stands.
    private var letters: [CGRect] {
        let size = plan.titleSize, face = ModernStyle.Face.serif(.heavy), track = -0.045 * size, foot = above + plan.baseline
        let left = (plan.size.width - ModernInk.width(plan.title, face: face, size: size) - track * CGFloat(plan.title.count)) / 2
        return plan.title.indices.compactMap { index in
            let before = plan.title[..<index], letter = plan.title[index], count = CGFloat(before.count)
            guard letter.isLetter else { return nil }
            let from = before.isEmpty ? 0 : ModernInk.width(String(before), face: face, size: size)
            let tall = letter.isUppercase || "bdfhklt".contains(letter) ? 0.69 : 0.48
            return CGRect(x: left + from + track * count, y: foot - tall * size, width: ModernInk.width(String(letter), face: face, size: size) + track, height: tall * size)
        }
    }

    private func picture(_ image: UIImage, at rect: CGRect) -> some View {
        Image(uiImage: image).resizable().interpolation(.high).frame(width: rect.width, height: rect.height).offset(x: rect.minX, y: rect.minY)
            .frame(width: plan.size.width, height: height, alignment: .topLeading)
    }

    private var light: some View {
        RadialGradient(colors: [ModernStyle.glow(tint).opacity(0.2), ModernStyle.glow(tint).opacity(0)], center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0, endRadius: plan.size.width * 0.75)
    }

    /// Words stand on the lower half and the header on the top: both must read over a white card.
    private var shades: some View {
        let ground = ModernStyle.ground, shade = min(0.66, max(0.3, 0.16 + 0.7 * (current?.figure?.brightness ?? 0.6)))
        func at(_ y: CGFloat) -> CGFloat { min(1, max(0, (above + y) / height)) }
        return ZStack {
            LinearGradient(stops: [.init(color: ground, location: drop / height), .init(color: ground.opacity(max(0.5, shade)), location: at(30)), .init(color: ground.opacity(0), location: at(92))],
                           startPoint: .top, endPoint: .bottom)
            LinearGradient(stops: [.init(color: ground.opacity(0), location: at(plan.featuresTop - 70)), .init(color: ground.opacity(shade), location: at(plan.featuresTop + 8)),
                                   .init(color: ground.opacity(shade), location: at(plan.capTop)), .init(color: ground.opacity(0.88), location: at(max(plan.baseline, plan.capTop + 24))), .init(color: ground, location: at(plan.deckTop + 40))],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    // MARK: The name

    private var name: some View {
        let font = ModernStyle.uiFont(.serif(.heavy), size: max(plan.titleSize, 1))
        return Text(plan.title).font(Font(font as CTFont)).tracking(-0.045 * plan.titleSize).lineLimit(1).fixedSize()
            .foregroundStyle(ModernStyle.accentFill(accent))
            // Its baseline stands on the plan's, whatever the font's own line.
            .position(x: plan.size.width / 2, y: above + plan.baseline - (font.ascender + font.descender) / 2)
    }

    private func front(_ figure: UIImage, at rect: CGRect, over letters: [CGRect]) -> some View {
        func at(_ y: CGFloat) -> CGFloat { min(1, max(0, (above + y) / height)) }
        return picture(figure, at: rect)
            .shadow(color: .black.opacity(0.7), radius: 6, y: 5)
            .mask(LinearGradient(stops: [.init(color: .clear, location: at(plan.capTop - 22)), .init(color: .black, location: at(plan.capTop + 4)),
                                         .init(color: .black, location: at(plan.baseline - plan.titleSize * 0.16)), .init(color: .clear, location: at(plan.baseline + 10))],
                                 startPoint: .top, endPoint: .bottom))
            .mask {
                ZStack(alignment: .topLeading) { ForEach(letters, id: \.minX) { Rectangle().frame(width: $0.width + 2).offset(x: $0.minX - 1) } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).blur(radius: 1.5)
            }
            .transition(.opacity)
    }
}
