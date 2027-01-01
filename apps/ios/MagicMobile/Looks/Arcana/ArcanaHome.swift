import SwiftUI
import UIKit

/// Home in Arcana: your deck as one large tarot card in a painted garden, what is on as two cards leaning on it, the ways in as a hand
/// of four, and the sun rising behind the horizon is Play.
struct ArcanaHome: View {
    let content: ArenaHomeContent
    let size: CGSize
    let chooseDeck: () -> Void
    @Environment(\.displayScale) private var scale

    var body: some View {
        let plan = ArcanaHomePlan(size: size)
        ZStack(alignment: .topLeading) {
            deck(plan).lookArrive(0).position(x: size.width / 2, y: plan.deckTop + ArcanaTarot.height(plan.deckWidth) / 2)
            MenuHeader(name: content.name, rank: content.rank, rankTitle: content.rankTitle, friendsOnline: content.friendsOnline, unread: content.unread,
                       profile: content.openProfile, friends: content.friends, settings: content.settings)
            if content.features.count > 2 { news.frame(width: size.width, height: 44).offset(y: 38) }
            ForEach(Array(content.features.prefix(2).enumerated()), id: \.element.id) { index, feature in
                featureCard(feature, plan, left: index == 0).lookArrive(1 + index)
                    .position(x: index == 0 ? plan.sideWidth / 2 + 1 : size.width - plan.sideWidth / 2 - 1, y: plan.sideMiddle)
            }
            hand(plan).lookArrive(3)
            play(plan).lookArrive(4).position(x: size.width / 2, y: plan.sunMiddle)
            flank(pass, plan).lookArrive(5).position(x: plan.flankWidth / 2 + 4, y: plan.flankMiddle)
            flank(rank, plan).lookArrive(6).position(x: size.width - plan.flankWidth / 2 - 4, y: plan.flankMiddle)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // MARK: Your deck

    private func deck(_ plan: ArcanaHomePlan) -> some View {
        LookHomeButton(role: .deck(chooseDeck), content: content) {
            let window = ArcanaTarot.window(plan.deckWidth), title = content.deck?.name ?? String(localized: "Choose a deck"), covered = ArcanaTarot.covered(title, width: plan.deckWidth, swap: true)
            ArcanaTarot(name: content.deck?.commander, title: title, width: plan.deckWidth, foot: content.deck == nil ? 0 : 52 + covered, swap: true)
                .overlay(alignment: .top) {
                    VStack(spacing: 4) {
                        if let deck = content.deck { ArenaPips(colors: deck.colors, size: 18) }
                        if let bracket = content.bracket {
                            // Never cut: on a narrow card its name alone.
                            ViewThatFits(in: .horizontal) { Text(bracket.title); Text(bracket.name); Text(bracket.name).font(ArcanaStyle.font(.text, 13)) }
                                .font(ArcanaStyle.font(.text, 15)).foregroundStyle(Color(hex: ArcanaStyle.cloth)).lineLimit(1)
                                .shadow(color: Color(hex: ArcanaStyle.night), radius: 2)
                        }
                    }
                    .frame(width: window.width - 10, height: window.maxY - covered - 7, alignment: .bottom)
                }
        }
    }

    // MARK: What is on

    /// The first two stand beside your deck. Countdowns come first in the app's own order, so they are among them.
    private func featureCard(_ feature: ArenaFeature, _ plan: ArcanaHomePlan, left: Bool) -> some View {
        let card = CGSize(width: plan.sideWidth, height: plan.sideHeight), room = card.width - 18
        return LookHomeButton(role: .feature(feature), content: content) {
            VStack(spacing: 0) {
                ArenaFocusedArt(art: feature.art).frame(width: card.width - 15, height: plan.sideArt).clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)).padding(.top, 7.5)
                VStack(spacing: 2) {
                    Text(feature.title).font(ArcanaStyle.wordFont(feature.title, .word, 15, room: room)).foregroundStyle(ArcanaStyle.inkColor)
                        .lineLimit(3).minimumScaleFactor(13 / 15).multilineTextAlignment(.center)
                    Group {
                        if let countdown = feature.countdown {
                            LookCountdown(end: countdown.at) { Text($0).accessibilityLabel("\(countdown.label) \($0)") }.accessibilityIdentifier("home.feature.\(feature.id).countdown")
                        } else {
                            Text(feature.kicker)
                        }
                    }
                    .font(ArcanaStyle.font(.text, 14)).foregroundStyle(Color(hex: ArcanaStyle.deepCoral)).lineLimit(1).minimumScaleFactor(13 / 14)
                }
                .frame(width: room).frame(maxHeight: .infinity).padding(.bottom, 7)
            }
            .frame(width: card.width, height: card.height)
            .background { Image(uiImage: ArcanaArt.paperCard(card, scale: scale)).padding(-ArcanaArt.buttonEdge) }
        }
        .overlay(alignment: left ? .topLeading : .topTrailing) {
            if feature.dismiss != nil { dismiss(feature).offset(x: left ? 5 : -5, y: -12) }
        }
        .rotationEffect(.degrees(left ? -6 : 6))
    }

    private func dismiss(_ feature: ArenaFeature) -> some View {
        LookHomeButton(role: .dismiss(feature), content: content) {
            ArcanaIcon(symbol: "xmark", size: 15).foregroundStyle(ArcanaStyle.inkColor).frame(width: 25, height: 25)
                .background { Circle().fill(Color(hex: 0xFFFDF7)).overlay(Circle().strokeBorder(ArcanaStyle.inkColor, lineWidth: 1.25)) }
        }
    }

    /// Everything else that is on, as one line to slide along.
    private var news: some View {
        let rest = Array(content.features.dropFirst(2))
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { star; ForEach(rest) { item($0); star } }.padding(.horizontal, 12)
            ScrollView(.horizontal) {
                HStack(spacing: 12) { ForEach(rest) { star; item($0) } }.padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.05), .init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("home.news")
    }

    private var star: some View { ArcanaStar().fill(Color(hex: 0xC79A3A)).frame(width: 13, height: 13).accessibilityHidden(true) }

    private func item(_ feature: ArenaFeature) -> some View {
        HStack(spacing: 0) {
            LookHomeButton(role: .feature(feature), content: content) {
                HStack(spacing: 6) {
                    Text(feature.title).foregroundStyle(ArcanaStyle.inkColor)
                    if let countdown = feature.countdown {
                        LookCountdown(end: countdown.at) { Text($0).foregroundStyle(Color(hex: ArcanaStyle.deepCoral)) }.accessibilityIdentifier("home.feature.\(feature.id).countdown")
                    }
                }
                .font(ArcanaStyle.font(.text, 15)).lineLimit(1).fixedSize()
            }
            if feature.dismiss != nil { dismiss(feature) }
        }
    }

    // MARK: The ways in

    private func hand(_ plan: ArcanaHomePlan) -> some View {
        let count = content.tiles.count, step = min(plan.wayStep, (size.width - plan.way.width - 16) / CGFloat(max(1, count - 1)))
        return ForEach(Array(content.tiles.enumerated()), id: \.element.id) { index, tile in
            let place = CGFloat(index) - CGFloat(count - 1) / 2
            way(tile, plan.way).rotationEffect(.degrees(Double(place) * 9.5))
                .position(x: size.width / 2 + place * step, y: plan.wayTop + plan.way.height / 2 + place * place * 7.5)
        }
    }

    private static let signs = ["quick", "ranked", "tables", "draft"]

    private func way(_ tile: ArenaHomeTile, _ card: CGSize) -> some View {
        LookHomeButton(role: .tile(tile), content: content) {
            VStack(spacing: 2) {
                Text(tile.title).font(ArcanaStyle.wordFont(tile.title, .word, 16, room: card.width - 16)).foregroundStyle(ArcanaStyle.inkColor)
                    .lineLimit(2).minimumScaleFactor(13 / 16).multilineTextAlignment(.center).lineSpacing(-2)
                    .frame(width: card.width - 15, height: 38)
                Group {
                    if Self.signs.contains(tile.id) { Image("arcana-way-\(tile.id)").resizable().interpolation(.high).scaledToFit() } else {
                        ArcanaIcon(symbol: "person.2.fill", size: 44).foregroundStyle(ArcanaStyle.inkColor)
                    }
                }
                .frame(width: card.width - 20, height: card.width * 0.72)
            }
            .padding(.top, 9)
            .frame(width: card.width, height: card.height, alignment: .top)
            .background { Image(uiImage: ArcanaArt.paperCard(card, scale: scale)).padding(-ArcanaArt.buttonEdge) }
        }
    }

    // MARK: Play, between the season pass and your rank

    private func play(_ plan: ArcanaHomePlan) -> some View {
        LookHomeButton(role: .play, content: content) {
            ArcanaStyle.words(String(localized: "Play"), .title, plan.disc * 0.37).lineLimit(1).minimumScaleFactor(0.3)
                .foregroundStyle(Color(hex: ArcanaStyle.ivory)).shadow(color: Color(hex: 0x6E0F05, opacity: 0.75), radius: 1.5, y: 1.5)
                .padding(.horizontal, 9)
                .frame(width: plan.disc, height: plan.disc)
                .background { Circle().fill(RadialGradient(colors: [Color(hex: 0xD64C32), Color(hex: 0xC63823), Color(hex: 0xB22D17)], center: UnitPoint(x: 0.36, y: 0.2), startRadius: 0, endRadius: plan.disc * 0.8)) }
                .background { Image("arcana-sun").resizable().interpolation(.high).frame(width: plan.disc / 0.471, height: plan.disc / 0.471).allowsHitTesting(false) }
                .contentShape(Circle())
        }
    }

    private func flank<Face: View>(_ face: Face, _ plan: ArcanaHomePlan) -> some View { face.frame(width: plan.flankWidth, height: plan.flankHeight, alignment: .top) }

    /// The season pass is a moon that waxes to your next reward.
    private var pass: some View {
        LookHomeButton(role: .pass, content: content) {
            VStack(spacing: 2) {
                Image(uiImage: ArcanaArt.moon(54, share: content.pass == nil ? 1 : content.passShare, scale: scale)).padding(-ArcanaArt.edge)
                if let pass = content.pass {
                    Text("\(pass.left) XP").font(ArcanaStyle.font(.number, 16)).lineLimit(1).minimumScaleFactor(13 / 16).accessibilityLabel(String(localized: "\(pass.left) XP to go"))
                    Text(pass.title).font(ArcanaStyle.font(.text, 14)).lineLimit(1).minimumScaleFactor(13 / 14)
                } else {
                    Text(String(localized: "Season pass")).font(ArcanaStyle.font(.text, 14)).lineLimit(2).minimumScaleFactor(13 / 14).multilineTextAlignment(.center)
                        .accessibilityLabel(String(localized: "Every reward is yours"))
                }
            }
            .modifier(ArcanaOnPaper())
        }
    }

    private var rank: some View {
        LookHomeButton(role: .rank, content: content) {
            let title = content.rankTitle ?? content.rank.title
            VStack(spacing: 2) {
                RankEmblem(tier: content.rank.tier, size: 58).saturation(content.rankTitle == nil ? 1 : 0).padding(.vertical, -2)
                ArcanaStyle.words(title, .word, title.count > 10 ? 14 : 17).lineLimit(2).minimumScaleFactor(13 / 17).multilineTextAlignment(.center).accessibilityLabel(title)
            }
            .modifier(ArcanaOnPaper())
        }
    }
}

/// Ink words that may meet a sun ray or a leaf: a breath of paper lies behind them.
private struct ArcanaOnPaper: ViewModifier {
    func body(content: Content) -> some View {
        content.foregroundStyle(ArcanaStyle.inkColor).shadow(color: Color(hex: ArcanaStyle.paper), radius: 2).shadow(color: Color(hex: ArcanaStyle.paper), radius: 3)
    }
}

/// Where Home's parts stand, from the horizon up. Drawn on 390 x 844; a short phone gives up some of every card.
struct ArcanaHomePlan: Equatable {
    let size: CGSize
    let disc: CGFloat, sunMiddle: CGFloat
    let way: CGSize, wayTop: CGFloat, wayStep: CGFloat
    let deckWidth: CGFloat, deckTop: CGFloat
    let sideWidth: CGFloat, sideHeight: CGFloat, sideArt: CGFloat, sideMiddle: CGFloat
    let flankWidth: CGFloat, flankHeight: CGFloat, flankMiddle: CGFloat

    init(size: CGSize) {
        self.size = size
        let roomy = size.height >= 660, wide = min(1.12, max(1, size.width / 390))
        disc = roomy ? 114 : 100
        sunMiddle = size.height - disc / 2 - 13
        way = CGSize(width: (roomy ? 88 : 82) * wide, height: (roomy ? 134 : 118) * wide)
        wayStep = 84 * wide
        wayTop = sunMiddle - disc / 2 - (roomy ? 142 : 118) * wide
        // Your deck reaches a little behind the hand and up to the line of news.
        let top: CGFloat = 78, room = wayTop + (roomy ? 14 : 10) - top
        deckWidth = min(size.width * 0.72, room / ArcanaTarot.ratio).rounded(.down)
        deckTop = top + max(0, (room - ArcanaTarot.height(deckWidth)) * 0.6)
        // They leave the name on your deck free.
        sideWidth = min(116, max(94, (size.width - deckWidth) / 2 + ArcanaTarot.panel(deckWidth).minX - 8)).rounded(.down)
        sideHeight = (roomy ? 160 : 146) * wide
        sideArt = (roomy ? 74 : 60) * wide
        sideMiddle = wayTop - sideHeight / 2 - (roomy ? 4 : -2)
        flankWidth = 92
        flankHeight = 98
        flankMiddle = size.height - 3 - flankHeight / 2
    }
}
