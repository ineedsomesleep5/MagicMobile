import SwiftUI
import UIKit

/// Home in The Gate: your commander stands in the open gate, its ring lit in your deck's colours, and the steps lead down to Play.
/// What is on slides past in the sky; the season pass is a smaller gate whose doors open as you earn it.
struct GateHome: View {
    let content: ArenaHomeContent
    let size: CGSize
    let chooseDeck: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let plan = GateHomePlan(size: size, above: proxy.safeAreaInsets.top)
            ZStack(alignment: .topLeading) {
                GateHomeScene(plan: plan, commander: content.deck?.commander, colors: content.deck?.colors ?? [])
                MenuHeader(name: content.name, rank: content.rank, rankTitle: content.rankTitle, friendsOnline: content.friendsOnline, unread: content.unread,
                           profile: content.openProfile, friends: content.friends, settings: content.settings)
                features.frame(width: size.width, height: GateHomePlan.featuresHeight).lookArrive(1).offset(y: plan.featuresTop)
                Group {
                    deck.frame(width: size.width, height: GateHomePlan.deckHeight).lookArrive(2).offset(y: plan.deckTop)
                    ways.frame(width: size.width, height: GateHomePlan.waysHeight).lookArrive(3).offset(y: plan.waysTop)
                    foot(plan).frame(width: size.width, height: plan.footHeight, alignment: .top).lookArrive(4).offset(y: plan.footTop)
                }
                .foregroundStyle(.white)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }

    // MARK: What is on

    private var features: some View {
        let count = content.features.count
        // Two stand beside each other; the edge of a third says that there is more.
        let width = count == 1 ? size.width - 32 : min(260, (size.width - 46) / (count == 2 ? 2 : 2.12))
        return ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 14) { ForEach(content.features) { feature($0).frame(width: width, height: GateHomePlan.featuresHeight, alignment: .leading) } }.scrollTargetLayout()
        }
        .scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).scrollBounceBehavior(.basedOnSize, axes: .horizontal).scrollClipDisabled()
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .accessibilityElement(children: .contain).accessibilityIdentifier("home.news")
    }

    private func feature(_ feature: ArenaFeature) -> some View {
        LookHomeButton(role: .feature(feature), content: content) {
            HStack(spacing: 8) {
                ArenaFocusedArt(art: feature.art).frame(width: 46, height: 46).clipShape(Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 2)).background { Circle().fill(.white).shadow(color: GateStyle.shadow.opacity(0.4), radius: 4, y: 2) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(feature.title).font(GateStyle.font(.number, size: 15)).lineLimit(feature.countdown == nil ? 3 : 2).minimumScaleFactor(13 / 15).multilineTextAlignment(.leading)
                    if let countdown = feature.countdown {
                        LookCountdown(end: countdown.at) { Text("\(countdown.label) \($0)").monospacedDigit() }
                            .font(GateStyle.font(.text, size: 14)).lineLimit(1).minimumScaleFactor(13 / 14).accessibilityIdentifier("home.feature.\(feature.id).countdown")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(GateStyle.ink)
        }
        .overlay(alignment: .topLeading) {
            if feature.dismiss != nil {
                LookHomeButton(role: .dismiss(feature), content: content) {
                    GateIcon(symbol: "xmark", size: 13).foregroundStyle(GateStyle.ink).frame(width: 22, height: 22).background(Circle().fill(.white).overlay(Circle().strokeBorder(GateStyle.stoneSide, lineWidth: 1)))
                }
                .offset(x: -16, y: -14)
            }
        }
    }

    // MARK: Your deck

    private var deck: some View {
        LookHomeButton(role: .deck(chooseDeck), content: content) {
            VStack(spacing: 4) {
                HStack(spacing: 9) {
                    Text(content.deck?.name ?? String(localized: "Choose a deck")).font(GateStyle.font(.title, size: 34)).lineLimit(1).minimumScaleFactor(0.5)
                    GateIcon(symbol: "swap", size: 16).foregroundStyle(GateStyle.navy).frame(width: 27, height: 27).background(Circle().fill(.white))
                }
                .frame(height: 40)
                HStack(spacing: 9) {
                    if let bracket = content.bracket { Text(bracket.title).font(GateStyle.font(.label, size: 16)).lineLimit(1).minimumScaleFactor(13 / 16) }
                    if let deck = content.deck { ArenaPips(colors: deck.colors, size: 18) }
                }
                .frame(height: 20)
            }
            .modifier(GateNightWords())
            .frame(maxWidth: size.width - 32)
        }
    }

    // MARK: The ways in

    private var ways: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { ForEach(content.tiles) { way($0).frame(maxWidth: .infinity) } }.padding(.horizontal, 8).frame(maxWidth: 560)
            ScrollView(.horizontal) { HStack(spacing: 22) { ForEach(content.tiles) { way($0) } }.padding(.horizontal, 20) }.scrollIndicators(.hidden)
        }
    }

    private func way(_ tile: ArenaHomeTile) -> some View {
        LookHomeButton(role: .tile(tile), content: content) {
            VStack(spacing: 4) {
                GateIcon(symbol: Self.signs[tile.id] ?? "circle", size: 25)
                Text(tile.title).font(GateStyle.font(.label, size: 15)).lineLimit(1).fixedSize()
            }
            .modifier(GateNightWords())
        }
    }

    private static let signs = ["quick": "bolt.fill", "ranked": "trophy.fill", "tables": "person.3.fill", "draft": "draft", "friends": "person.2.fill"]

    // MARK: Play, between the season pass and your rank

    private func foot(_ plan: GateHomePlan) -> some View {
        HStack(alignment: .top, spacing: 2) {
            LookHomeButton(role: .pass, content: content) { flank(content.pass?.title ?? String(localized: "Season pass"), plan) { pass(plan.flankHeight) } }
            LookHomeButton(role: .play, content: content) {
                GateMenuButton(model: LookMenuButtonModel(font: GateStyle.font(.title, size: plan.roomy ? 38 : 33), play: true), label: AnyView(Text(String(localized: "Play"))))
                    .frame(height: plan.roomy ? 74 : 64)
            }
            LookHomeButton(role: .rank, content: content) {
                flank(content.rankTitle ?? content.rank.title, plan) { RankEmblem(tier: content.rank.tier, size: plan.flankHeight).saturation(content.rankTitle == nil ? 1 : 0) }
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: 520)
    }

    private func flank<Picture: View>(_ word: String, _ plan: GateHomePlan, @ViewBuilder picture: () -> Picture) -> some View {
        VStack(spacing: 4) {
            picture().frame(width: 98, height: plan.flankHeight)
            Text(word).font(GateStyle.font(.label, size: 14)).lineLimit(2).minimumScaleFactor(13 / 14).multilineTextAlignment(.center)
                .frame(height: 34, alignment: .top).modifier(GateNightWords())
        }
        .frame(width: 98)
    }

    private func pass(_ height: CGFloat) -> some View {
        GateDoors(share: content.pass == nil ? 1 : min(1, max(0, content.passShare)), width: height * 396 / 340)
            .overlay(alignment: .bottom) {
                Group {
                    if let pass = content.pass {
                        Text("\(pass.left) XP").font(GateStyle.font(.number, size: 14)).monospacedDigit().lineLimit(1).minimumScaleFactor(13 / 14)
                            .accessibilityLabel(String(localized: "\(pass.left) XP to go"))
                    } else {
                        GateIcon(symbol: "checkmark", size: 15).accessibilityElement().accessibilityLabel(String(localized: "Every reward is yours"))
                    }
                }
                .foregroundStyle(.white).padding(.horizontal, 10).frame(minWidth: 52, minHeight: 23)
                .background(GatePlate().fill(GateStyle.navy).overlay(GatePlate().stroke(Color(hex: 0xF0C25C), lineWidth: 1.25)))
                .offset(y: 3)
            }
    }
}

/// White words on the shaded steps.
private struct GateNightWords: ViewModifier {
    func body(content: Content) -> some View { content.shadow(color: Color(hex: 0x0B1730, opacity: 0.85), radius: 3, y: 1) }
}

/// Where Home's parts stand: the words from the foot up, the gate in the room between them and the sky. Drawn on 390 x 844.
struct GateHomePlan: Equatable {
    static let featuresHeight: CGFloat = 54, deckHeight: CGFloat = 66, waysHeight: CGFloat = 52

    let size: CGSize
    /// The status bar's height: the sky runs under it.
    let above: CGFloat
    let roomy: Bool
    let featuresTop: CGFloat, flankHeight: CGFloat, footHeight: CGFloat
    let footTop: CGFloat, waysTop: CGFloat, deckTop: CGFloat
    /// How large the painting is drawn, and how far it is pushed up, from the top of the screen.
    let scale: CGFloat, sceneTop: CGFloat

    /// The painting is 390 wide; its gate reaches from x 28 to 362, from the keystone's 160 down to a floor at 444.
    static let floor: CGFloat = 444, middle = CGPoint(x: 195, y: 346.2), radius: CGFloat = 116.6

    /// A page with nothing but the gate and the words under it, which begin at `words` (LookReveal).
    init(size: CGSize, words: CGFloat) {
        self.size = size
        above = 0; roomy = true; featuresTop = 0; flankHeight = 0; footHeight = 0
        footTop = size.height - 70; waysTop = footTop; deckTop = words
        scale = max(size.width / 390, min(size.width / 345, (words - 36) / Self.floor))
        sceneTop = min(0, words + 8 - Self.floor * scale)
    }

    init(size: CGSize, above: CGFloat) {
        self.size = size
        self.above = above
        roomy = size.height >= 640
        featuresTop = roomy ? 50 : 44
        flankHeight = roomy ? 72 : 58
        footHeight = flankHeight + 38
        footTop = size.height - 4 - footHeight
        waysTop = footTop - 10 - Self.waysHeight
        deckTop = waysTop - 8 - Self.deckHeight
        // The gate grows into a tall screen until it is as wide as the screen; on a short one it moves up behind the words.
        let words = above + deckTop, narrow = size.width / 390
        scale = max(narrow, min(size.width / 345, (words - 36) / Self.floor))
        sceneTop = min(0, words + 8 - Self.floor * scale)
    }
}

/// The gate above the clouds. Still: one painting, your commander, five arcs and one shade.
struct GateHomeScene: View {
    let plan: GateHomePlan
    let commander: String?
    let colors: [String]

    private var k: CGFloat { plan.scale }
    private var height: CGFloat { plan.above + plan.size.height + 110 }
    private var middle: CGPoint { CGPoint(x: plan.size.width / 2, y: plan.sceneTop + GateHomePlan.middle.y * k) }
    private var floor: CGFloat { plan.sceneTop + GateHomePlan.floor * k }

    var body: some View {
        GateArt(name: commander) { picture in
            ZStack(alignment: .topLeading) {
                GateStyle.night
                Image("gate-home").resizable().interpolation(.high).frame(width: 390 * k, height: 710 * k)
                    .offset(x: (plan.size.width - 390 * k) / 2, y: plan.sceneTop)
                let radius = GateHomePlan.radius * k, below = floor - middle.y
                GateOpening(picture: picture, radius: radius, floor: below)
                    .position(x: middle.x, y: middle.y + (below - radius) / 2)
                ring
                shades
            }
            .frame(width: plan.size.width, height: height, alignment: .topLeading)
            .clipped()
        }
        .offset(y: -plan.above)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// One arc for each colour, clockwise from the lower left; a colour your deck lacks stays dark.
    private var ring: some View {
        let arcs: [(symbol: String, from: Double, to: Double, line: UInt32, glow: UInt32)] = [
            ("W", -138, -86, 0xFFF0B8, 0xFFD873), ("U", -82, -32, 0x5FC0FF, 0x2A8DFF), ("B", -28, 28, 0xC39BFF, 0x8A4DFF), ("R", 32, 82, 0xFF9A7A, 0xE4573D), ("G", 86, 138, 0x66E88E, 0x1FBF5A),
        ]
        let middle = middle, radius = 130.7 * k
        return ZStack {
            ForEach(arcs, id: \.symbol) { arc in
                let path = Path { $0.addArc(center: middle, radius: radius, startAngle: .degrees(arc.from - 90), endAngle: .degrees(arc.to - 90), clockwise: false) }
                if colors.contains(arc.symbol) {
                    path.stroke(Color(hex: arc.glow), lineWidth: 5 * k).blur(radius: 3 * k)
                    path.stroke(Color(hex: arc.line), lineWidth: 2 * k)
                } else {
                    path.stroke(Color(hex: 0x2C3447, opacity: 0.85), lineWidth: 2 * k)
                }
            }
        }
    }

    /// A mist behind the dark words in the sky, evening behind the white ones on the steps.
    private var shades: some View {
        let navy = Color(hex: 0x14265A), words = plan.above + plan.deckTop
        func at(_ y: CGFloat) -> CGFloat { min(1, max(0, y / height)) }
        return ZStack {
            LinearGradient(stops: [.init(color: .white.opacity(0.2), location: 0), .init(color: .white.opacity(0.42), location: at(plan.above + 60)), .init(color: .white.opacity(0), location: at(plan.above + 128))],
                           startPoint: .top, endPoint: .bottom)
            LinearGradient(stops: [.init(color: navy.opacity(0), location: at(min(floor, words - 26))), .init(color: navy.opacity(0.6), location: at(words + 6)), .init(color: navy.opacity(0.72), location: at(words + 60)),
                                   .init(color: Color(hex: 0x0F1D45, opacity: 0.84), location: at(plan.above + plan.footTop)), .init(color: GateStyle.night, location: at(plan.above + plan.size.height + 10))],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}
