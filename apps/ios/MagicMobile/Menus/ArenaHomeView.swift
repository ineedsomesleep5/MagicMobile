import SwiftUI

/// Art shipped with the app for the home page: a commander's art crop at 1252 px (Scryfall's 626 px crop, upscaled 2×), so
/// it stays sharp at 3× where a card image's art window (about 408 px) went soft. `focus` is the point the crop keeps in
/// view (a face, a head), as a fraction of the picture.
struct ArenaHomeArt {
    let asset: String
    let focus: UnitPoint
    /// A card's own art instead of a shipped picture (a new precon's commander), fetched like every card's.
    var card: String? = nil
}

/// One piece of the home page's news.
struct ArenaFeature: Identifiable {
    let id: String
    let kicker: String
    let title: String
    let art: ArenaHomeArt
    let action: () -> Void
    /// A live countdown in the page's corner (the event card): its label and the moment it counts to.
    var countdown: (label: String, at: Date)? = nil
    /// The page has an X that takes it off the home page for good (a "New" card).
    var dismiss: (() -> Void)? = nil
}

/// A way to play or a page, as a picture under the news.
struct ArenaHomeTile: Identifiable {
    let id: String
    let title: String
    let art: ArenaHomeArt
    let action: () -> Void
}

/// What the home page shows.
struct ArenaHomeContent {
    var name: String
    var features: [ArenaFeature]
    var tiles: [ArenaHomeTile]
    /// The deck Play starts with, and every deck to change it to.
    var deck: ArenaDeckBoxModel?
    var bracket: CommanderBracket?
    /// The deck's list, for a look that shows some of its cards (`LookDeckCards`).
    var deckList: DeckList? = nil
    var sections: [ArenaDeckSection]
    let selectDeck: (String) -> Void
    let newDeck: () -> Void
    /// The season pass's next reward and how far along the way there you are (0 to 1); nil once every reward is yours.
    var pass: (left: Int, title: String)?
    var passShare: Double
    var rank: RankPosition
    /// Set while placing, in place of the rank's own title.
    var rankTitle: String? = nil
    var friendsOnline: Int
    var unread: Bool
    let play: () -> Void
    let friends: () -> Void
    let settings: () -> Void
    let openProfile: () -> Void
    let openPass: () -> Void
}

/// The home page (Caleb, 2026-12-30: "lean more towards what we originally had", after a page that was all one commander's art):
/// what's on as a large picture to swipe through, the ways in as picture tiles, your deck, and Play. Every picture keeps close
/// to its own shape, so none is cropped to a strip, and the page is the flat dark of every other page.
struct ArenaHomeView: View {
    @Environment(\.brandAmbientMotion) private var ambient
    @Environment(\.magicReduceMotion) private var reduceMotion
    let content: ArenaHomeContent
    let compact: Bool
    @State private var shown: String?
    @State private var choosingDeck = false

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                if !compact { landscape(proxy.size) }
                else if LookSkin.look == .today { portrait(proxy.size) }
                else { LookHome(content: content, size: proxy.size, chooseDeck: { choosingDeck = true }) }
            }
            if choosingDeck {
                PlayDeckChooser(sections: content.sections, selected: Binding(get: { content.deck?.id ?? "" }, set: { content.selectDeck($0) }), compact: compact,
                                newDeck: content.newDeck, close: { choosingDeck = false })
                    .transition(.move(edge: .bottom).combined(with: .opacity)).zIndex(2)
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.9), value: choosingDeck)
        .background {
            // On its side Home stands on the menus' own ground, which begins behind their bar.
            if LookSkin.look == .today { ArenaGlass.ground.ignoresSafeArea() } else if compact { LookGround(page: .home) }
        }
        .foregroundStyle(ArenaMenuStyle.text)
        // The page steps away while a panel covers the menu, so nothing shows half under a panel's foot.
        // Ember's stripes take it away: gone before they come, it would leave its bare ground.
        .opacity(ambient || LookSkin.look == .ember ? 1 : 0)
        .animation(.easeOut(duration: 0.2), value: ambient)
    }

    // MARK: Layouts

    private func portrait(_ size: CGSize) -> some View {
        let tall = size.height > 640, gap: CGFloat = 10
        // What the header, your deck, Play and the pass leave is the pictures': a little over half for the news.
        let room = size.height - ArenaMenuStyle.barHeight - 60 - 60 - (tall ? 52 : 0) - 44
        let news = min((size.width - 40) / 1.42, room * 0.53), tile = min(124, (room - news - gap) / 2)
        return VStack(spacing: 0) {
            header
            features(width: size.width - 40, height: news).padding(.top, 8)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: gap), GridItem(.flexible(), spacing: gap)], spacing: gap) {
                ForEach(content.tiles) { HomeTileView(tile: $0).frame(height: tile) }
            }
            .padding(.top, 14)
            Spacer(minLength: 0)
            deckRow.frame(height: 56).padding(.bottom, 4)
            playButton(fontSize: 26).frame(height: 60)
            if tall { pass.frame(height: 52) } else { Color.clear.frame(height: 8) }
        }
        .padding(.horizontal, 20)
    }

    private func landscape(_ size: CGSize) -> some View {
        let gap: CGFloat = 10, height = size.height - 52 - 34, news = min(size.width * 0.5, height * 1.5)
        return VStack(spacing: 12) {
            HStack(spacing: gap) {
                features(width: news, height: height)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: gap), GridItem(.flexible(), spacing: gap)], spacing: gap) {
                    ForEach(content.tiles) { HomeTileView(tile: $0).frame(height: (height - gap) / 2) }
                }
            }
            HStack(spacing: 20) {
                deckRow
                playButton(fontSize: 22).frame(width: 230)
            }
            .frame(height: 52)
        }
        .padding(.horizontal, 20).padding(.top, 10)
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    // MARK: What's on

    private func features(width: CGFloat, height: CGFloat) -> some View {
        let ids = content.features.map(\.id), at = shown.flatMap { ids.firstIndex(of: $0) } ?? 0
        return ScrollView(.horizontal) {
            HStack(spacing: 10) { ForEach(content.features) { HomeFeatureView(feature: $0).frame(width: width, height: height).id($0.id) } }.scrollTargetLayout()
        }
        .scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).scrollPosition(id: $shown).scrollClipDisabled(compact)
        .frame(width: width, height: height)
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 5) {
                ForEach(ids.indices, id: \.self) { index in Capsule().fill(Color.white.opacity(index == at ? 1 : 0.4)).frame(width: index == at ? 14 : 5, height: 5) }
            }
            .shadow(color: .black.opacity(0.6), radius: 2).padding(16).animation(.easeOut(duration: 0.2), value: at).allowsHitTesting(false).accessibilityHidden(true)
        }
        // The pages turn by themselves until a finger or a panel takes over.
        .task(id: "\(at)-\(ambient)-\(choosingDeck)") {
            guard ids.count > 1, !reduceMotion, ambient, !choosingDeck else { return }
            do { try await Task.sleep(for: .seconds(9)) } catch { return }
            withAnimation(.easeInOut(duration: 0.5)) { shown = ids[(at + 1) % ids.count] }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("home.news")
    }

    // MARK: Your deck and Play

    private var header: some View {
        MenuHeader(name: content.name, rank: content.rank, rankTitle: content.rankTitle, friendsOnline: content.friendsOnline, unread: content.unread,
                   profile: content.openProfile, friends: content.friends, settings: content.settings)
            .padding(.horizontal, -20)
    }

    private var deckRow: some View {
        Button { GameAudio.shared.play(.uiOpen); choosingDeck = true } label: {
            HStack(spacing: 12) {
                ArenaArt(name: content.deck?.commander ?? "", colors: content.deck?.colors ?? [], focus: 0.2).frame(width: 46, height: 46).clipShape(Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(content.deck?.name ?? String(localized: "Choose a deck")).font(ArenaMenuStyle.title(18)).lineLimit(1).minimumScaleFactor(0.8)
                    if let bracket = content.bracket { Text(bracket.title).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(SwellStyle.bracket(bracket.rawValue)).lineLimit(1) }
                }
                Spacer(minLength: 6)
                Text(String(localized: "Change")).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityElement(children: .combine).accessibilityHint(String(localized: "Changes the deck you play")).accessibilityIdentifier("home.deck")
    }

    private func playButton(fontSize: CGFloat) -> some View {
        Button { GameAudio.shared.play(.menuPlay); content.play() } label: { Text(String(localized: "Play")) }
            .buttonStyle(ArenaPlayButtonStyle(fontSize: fontSize)).accessibilityIdentifier("menu.play")
    }

    private var pass: some View {
        Button { GameAudio.shared.play(.uiOpen); content.openPass() } label: {
            VStack(spacing: 7) {
                HStack {
                    Text(content.pass.map(\.title) ?? String(localized: "Season pass")).font(ArenaMenuStyle.font(14, .semibold)).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(content.pass.map { String(localized: "\($0.left) XP to go") } ?? String(localized: "Every reward is yours")).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1)
                }
                PlainBar(share: content.passShare)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle()).accessibilityElement(children: .combine).accessibilityIdentifier("home.pass")
    }
}

/// The countdown's redraws: only when its words change (HomeEvent.nextCountdownChange), once a minute until its last hour.
struct CountdownSchedule: TimelineSchedule {
    let end: Date

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries { Entries(end: end, upcoming: startDate) }

    struct Entries: Sequence, IteratorProtocol {
        let end: Date
        var upcoming: Date?

        mutating func next() -> Date? {
            let date = upcoming
            upcoming = date.flatMap { HomeEvent.nextCountdownChange(after: $0, at: end) }
            return date
        }
    }
}

/// One thing that's on: its picture, what it is, and its countdown when it has one.
struct HomeFeatureView: View {
    let feature: ArenaFeature

    var body: some View {
        let light = LookSkin.current.light, shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Button { GameAudio.shared.play(.uiOpen); feature.action() } label: {
            ZStack(alignment: .bottomLeading) {
                ArenaFocusedArt(art: feature.art)
                LinearGradient(stops: [.init(color: .clear, location: 0.42), .init(color: light ? ArenaMenuStyle.captionShade : ArenaGlass.ground.opacity(0.85), location: 1)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    Text(feature.kicker).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(light ? ArenaMenuStyle.caption.opacity(0.88) : ArenaMenuStyle.gold).lineLimit(1)
                    Text(feature.title).font(ArenaMenuStyle.title(26)).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.leading)
                }
                .shadow(color: .black.opacity(0.9), radius: 4).padding(.leading, 18).padding(.trailing, 90).padding(.bottom, 14)
            }
            .overlay(alignment: .topTrailing) {
                if let countdown = feature.countdown {
                    TimelineView(CountdownSchedule(end: countdown.at)) { context in
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(countdown.label).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.caption.opacity(0.9))
                            Text(HomeEvent.countdownText(countdown.at.timeIntervalSince(context.date))).font(ArenaMenuStyle.title(20)).monospacedDigit()
                        }
                        .fixedSize().shadow(color: .black, radius: 4).padding(.horizontal, 16).padding(.vertical, 12)
                    }
                    .accessibilityIdentifier("home.feature.\(feature.id).countdown")
                }
            }
            .foregroundStyle(ArenaMenuStyle.caption).clipShape(shape).contentShape(shape)
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityElement(children: .combine).accessibilityIdentifier("home.feature.\(feature.id)")
        .overlay(alignment: .topLeading) {
            if let dismiss = feature.dismiss {
                Button { GameAudio.shared.play(.uiTap); withAnimation(.easeOut(duration: 0.2)) { dismiss() } } label: {
                    Image(sign: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white).frame(width: 32, height: 32).background(Circle().fill(.black.opacity(0.5)))
                        .frame(width: 48, height: 48).contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle()).accessibilityLabel(String(localized: "Hide \(feature.title)")).accessibilityIdentifier("home.feature.\(feature.id).dismiss")
            }
        }
    }
}

struct HomeTileView: View {
    let tile: ArenaHomeTile

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        Button { GameAudio.shared.play(.uiOpen); tile.action() } label: {
            if LookSkin.look != .today {
                // A phone on its side: the look's own door, as in Friends and How to play.
                LookDoor(title: tile.title) { ArenaFocusedArt(art: tile.art) }.contentShape(Rectangle())
            } else {
            ZStack(alignment: .bottomLeading) {
                ArenaFocusedArt(art: tile.art)
                LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: ArenaGlass.ground.opacity(0.82), location: 1)], startPoint: .top, endPoint: .bottom)
                Text(tile.title).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.8).shadow(color: ArenaMenuStyle.shade, radius: 3)
                    .padding(.horizontal, 14).padding(.bottom, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).clipShape(shape).contentShape(shape)
            }
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityElement(children: .combine).accessibilityIdentifier("home.tile.\(tile.id)")
    }
}

/// How far along something is: a plain bar.
struct PlainBar: View {
    let share: Double
    var tint = ArenaMenuStyle.gold

    var body: some View {
        Group {
            if LookSkin.look == .today { today } else { LookBar(share: share, tint: tint) }
        }
        .frame(height: 6).accessibilityHidden(true)
    }

    private var today: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(ArenaMenuStyle.veil(0.12))
                Capsule().fill(tint).frame(width: max(share > 0 ? 6 : 0, proxy.size.width * min(1, share)))
            }
        }
    }
}

/// Shipped home art filling its frame, cropped around its focus point rather than its centre.
struct ArenaFocusedArt: View {
    let art: ArenaHomeArt

    var body: some View {
        GeometryReader { proxy in
            if let card = art.card {
                ArenaArt(name: card, variant: .inspection, focus: 0.3)
            } else if let image = UIImage(named: art.asset), image.size.width > 0, image.size.height > 0 {
                let frame = proxy.size
                let scale = max(frame.width / image.size.width, frame.height / image.size.height)
                let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                // Put the focus at the frame's centre, then keep the picture covering the frame.
                let x = min(0, max(frame.width - size.width, frame.width / 2 - size.width * art.focus.x))
                let y = min(0, max(frame.height - size.height, frame.height / 2 - size.height * art.focus.y))
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size.width, height: size.height)
                    .offset(x: x, y: y)
                    .frame(width: frame.width, height: frame.height, alignment: .topLeading)
                    .clipped()
            } else {
                ArenaColorGlass(colors: [])
            }
        }
        .accessibilityHidden(true)
    }
}

/// A card's art, filling its frame; the deck's colours as light through glass until the art is on the phone.
/// `variant: .inspection` is the sharper image, for art drawn larger than a board card. In a frame wider than the art,
/// `focus` picks which band shows: 0 the top, 0.5 the middle, 1 the bottom (faces usually sit in the upper third).
struct ArenaArt: View {
    let name: String
    var colors: [String] = []
    var variant: CardImageCacheVariant = .board
    var focus: CGFloat = 0.5
    var art: CardArtSelection = .active

    var body: some View {
        ArtWindow(focus: focus) {
            NativeCardArtworkView(name: name, variant: variant, contentMode: .fill, artOnly: true, art: art) { _, _ in
                ArenaColorGlass(colors: colors)
            }
        }
    }
}

/// Fills its frame with a card's art, the head of its character in view; where that isn't known, the band `focus` names.
struct ArtWindow<Picture: View>: View {
    var focus: CGFloat = 0.5
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        GeometryReader { proxy in
            picture().environment(\.artBand, focus).frame(width: proxy.size.width, height: proxy.size.height).clipped()
        }
        .accessibilityHidden(true)
    }
}

/// A deck's colours as light through dark glass, standing in for art that isn't on the phone yet (no words, no pips).
struct ArenaColorGlass: View {
    let colors: [String]

    private static let tints: [String: Color] = [
        "W": Color(red: 0.93, green: 0.86, blue: 0.66), "U": Color(red: 0.2, green: 0.46, blue: 0.78),
        "B": Color(red: 0.36, green: 0.28, blue: 0.40), "R": Color(red: 0.8, green: 0.28, blue: 0.18),
        "G": Color(red: 0.22, green: 0.55, blue: 0.32)
    ]

    var body: some View {
        let chosen = ["W", "U", "B", "R", "G"].filter(colors.contains).compactMap { Self.tints[$0] }
        let palette = chosen.isEmpty ? LookSkin.current.light ? [ArenaMenuStyle.gold.opacity(0.75), ArenaMenuStyle.gold.opacity(0.3)] : [Color(red: 0.40, green: 0.41, blue: 0.44), Color(red: 0.16, green: 0.17, blue: 0.19)]
            : chosen.count == 1 ? [chosen[0], chosen[0].opacity(0.45)] : chosen
        // Until the art arrives: a dark band with only a breath of the colours (the judge, 2026-10-22: a bright gradient read
        // as a blurred picture).
        ZStack {
            // A look waits on its own page, not on a black hole.
            LookSkin.look == .today ? Color(red: 0.06, green: 0.05, blue: 0.05) : ArenaGlass.ground
            LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing).opacity(LookSkin.current.light ? 0.4 : LookSkin.look == .today ? 0.18 : 0.28)
        }
        .accessibilityHidden(true)
    }
}
