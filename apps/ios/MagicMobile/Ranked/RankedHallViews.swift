import SwiftUI

// MARK: - Ranked Hall

/// Ranked's front room: your rank card, Play Ranked, the live leaderboard and your past seasons. Android's
/// RankedHallScreen matches it.
struct RankedHallView: View {
    @ObservedObject var account: PlayerAccount
    let rank: RankState
    let play: () -> Void
    let leaderboard: () -> Void
    let profile: () -> Void
    let back: () -> Void
    /// This season's games for the season pass (SeasonPass).
    var pass: SeasonPass.Progress? = nil
    /// The playing deck's commander, for the gilded foil's prize card.
    var commander: String? = nil
    /// Opens the Collection, where you wear what the pass gave you.
    var collection: () -> Void = {}

    @State private var appeared = Date()
    @State private var shown = false
    /// The top three and your place, for the Leaderboard choice (nil offline).
    @State private var teaser: RankedLeaderboard?
    /// Compact height: the phone held sideways.
    @Environment(\.verticalSizeClass) private var verticalSize

    private var tier: RankTier { rank.shownPosition.tier }

    /// One hero (Caleb, 2026-12-30, from the mocked page they liked): the season's end, your emblem inside an arc of
    /// how far through the tier you are, what is left to the next rank, and Play Ranked. Under it the ladder, the top of the table
    /// with your own place, the season pass and past seasons. The Ranked tab's page, so no back chevron.
    var body: some View {
        let wide = verticalSize == .compact
        TavernLobbyPage(title: "", back: back, showsBack: false, contentWidth: wide ? 920 : nil, scrolls: false) {
            if wide {
                // Ink's brush runs on past its button.
                HStack(alignment: .top, spacing: LookSkin.look == .ink ? 46 : 26) {
                    VStack(spacing: 0) { hero(dial: 168) }.frame(width: 270)
                    pageScroll { tierRow; standings; passCard; seasonStrip }
                }
            } else {
                pageScroll { hero(dial: 252); tierRow; standings; passCard; seasonStrip }
            }
        }
        .onAppear { shown = true }
        .task { teaser = await account.rankedLeaderboard(.everyone, limit: 3) }
    }

    private func pageScroll<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        // To the page's edges with the margin inside, so the prizes and Play's glow are never cut at it.
        ScrollView { VStack(alignment: .leading, spacing: 26) { content() }.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 34) }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize).mask(ArenaScrollFade()).padding(.horizontal, -16).accessibilityIdentifier("lobby.scroll")
    }

    @ViewBuilder private func hero(dial: CGFloat) -> some View {
        if LookSkin.look != .today && verticalSize != .compact { lookHero } else { ownHero(dial: dial) }
    }

    private var lookHero: some View {
        LookRankStage(model: LookRankModel(
            position: rank.shownPosition, placing: rank.isPlacing, title: rank.shownTitle, next: toGo, season: seasonEnds,
            record: String(localized: "\(rank.wins) wins · \(rank.losses) losses"), share: share, play: AnyView(playButton)))
            .modifier(HallEntrance(shown: shown, delay: 0))
            .accessibilityElement(children: .contain).accessibilityIdentifier("ranked.hall.standing")
    }

    private var share: Double {
        rank.isPlacing ? Double(RankLadder.placementMatches - rank.placementLeft) / Double(max(1, RankLadder.placementMatches)) : rank.shownPosition.tierShare
    }

    private var playButton: some View {
        Button(String(localized: "Play Ranked")) { GameAudio.shared.play(.menuPlay); play() }
            .buttonStyle(ArenaPlayButtonStyle(fontSize: 23)).accessibilityIdentifier("ranked.hall.play")
    }

    private func ownHero(dial: CGFloat) -> some View {
        let at = rank.shownPosition
        return VStack(spacing: 0) {
            Text(seasonEnds).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.dim).padding(.bottom, 6)
            RankDial(share: share, tint: tier.tint)
                .frame(width: dial, height: dial).padding(.bottom, -dial * 0.14)
                .overlay {
                    RankBadge(position: at, size: dial * 0.55, showsPips: false, spin: .init(start: appeared, turns: 1, duration: 1.2), unplaced: rank.isPlacing)
                        .background { RankGlow(tier: tier, size: dial * 0.95) }.offset(y: -dial * 0.07)
                }
            Text(rank.shownTitle).font(ArenaMenuStyle.title(38)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Text(toGo).font(ArenaMenuStyle.font(16, .medium)).foregroundStyle(ArenaMenuStyle.dim).padding(.top, 2)
            playButton.frame(height: verticalSize == .compact ? 48 : 60).padding(.top, 18)
            Text(String(localized: "\(rank.wins) wins · \(rank.losses) losses")).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim).padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .modifier(HallEntrance(shown: shown, delay: 0))
        .accessibilityElement(children: .contain).accessibilityIdentifier("ranked.hall.standing")
    }

    /// "3 pips to Platinum III", or the placement match you're on.
    private var toGo: String {
        if rank.isPlacing { return String(localized: "Placement \(RankLadder.placementMatches - rank.placementLeft + 1) of \(RankLadder.placementMatches)") }
        let at = rank.shownPosition
        guard at.tier != .mythic else { return String(localized: "\(at.pips) pips past the summit") }
        let left = RankPosition.pipsPerDivision - at.pips, next = RankPosition(points: at.points + left).title
        return left == 1 ? String(localized: "One pip to \(next)") : String(localized: "\(left) pips to \(next)")
    }

    /// The table's top three and your own place, each a line; all of it opens the leaderboard.
    @ViewBuilder private var standings: some View {
        let top = teaser?.entries.prefix(3) ?? [], me = teaser?.me
        Button { GameAudio.shared.play(.uiOpen); leaderboard() } label: {
            VStack(spacing: 0) {
                HStack {
                    Text(String(localized: "Leaderboard")).font(ArenaMenuStyle.title(21)).foregroundStyle(ArenaMenuStyle.text)
                    Spacer()
                    if let teaser, teaser.online > 0 { LeaderboardOnlineDot(size: 7) }
                    Text(String(localized: "See all")).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                }
                .frame(minHeight: 44)
                ForEach(top) { standing($0) }
                if let me, !top.contains(where: { $0.username == me.username }) { standing(me) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .modifier(HallEntrance(shown: shown, delay: 0.12))
        .accessibilityElement(children: .combine).accessibilityIdentifier("ranked.hall.leaderboard")
    }

    private func standing(_ entry: RankedLeaderboard.Entry) -> some View {
        HStack(spacing: 14) {
            Text("\(entry.position)").font(ArenaMenuStyle.title(19)).monospacedDigit().foregroundStyle(entry.you ? ArenaMenuStyle.gold : ArenaMenuStyle.text).frame(width: 34, alignment: .leading)
            ArenaArt(name: entry.commander ?? "", focus: 0.15).frame(width: 40, height: 40).clipShape(Circle())
            Text(entry.username).font(ArenaMenuStyle.title(17, .semibold)).foregroundStyle(entry.you ? ArenaMenuStyle.gold : ArenaMenuStyle.text).lineLimit(1)
            Spacer(minLength: 6)
            Text(entry.rank.title).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1)
        }
        .frame(minHeight: 56).overlay(alignment: .bottom) { RowRule(strength: 0.07) }
    }

    @ViewBuilder private var passCard: some View {
        if let pass {
            SeasonPassTrack(progress: pass, doubleWeekends: AppConfigStore.shared.current.isOn("doubleWeekends"), commander: commander,
                            openCollection: collection)
                .modifier(HallEntrance(shown: shown, delay: 0.14))
        }
    }

    private var seasonEnds: String {
        guard let end = RankLadder.seasonEnd(rank.season) else { return RankLadder.seasonName(rank.season) }
        let days = max(0, Int(ceil(end.timeIntervalSinceNow / 86_400)))
        if days <= 1 { return String(localized: "Season ends tomorrow") }
        return String(localized: "Season ends in \(days) days")
    }

    /// The ladder as one row of emblems, Bronze to Mythic, yours larger and marked; the bracket each allows under its name.
    private var tierRow: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(RankTier.allCases, id: \.self) { step in
                let reached = !rank.isPlacing && step <= tier
                let current = !rank.isPlacing && step == tier
                VStack(spacing: 4) {
                    RankEmblem(tier: step, size: current ? 50 : 38)
                        .saturation(reached ? 1 : 0.2)
                        .shadow(color: current ? step.tint.opacity(0.7) : .clear, radius: 8)
                    Text(step.name).font(ArenaMenuStyle.font(13, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(current ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                    Text(String(localized: "Bracket \(step.maxDeckBracket)")).font(ArenaMenuStyle.small(11.5, .medium)).lineLimit(1)
                        .minimumScaleFactor(0.7).foregroundStyle(ArenaMenuStyle.dim)
                }
                .frame(maxWidth: .infinity)
                .opacity(reached || current ? 1 : 0.6)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(String(localized: "\(step.name): decks up to Bracket \(step.maxDeckBracket)"))
                .accessibilityAddTraits(current ? [.isSelected] : [])
            }
        }
        .modifier(HallEntrance(shown: shown, delay: 0.08))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ranked.hall.tiers")
    }

    private var seasonStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Past seasons")).font(ArenaMenuStyle.title(21)).foregroundStyle(ArenaMenuStyle.text)
            if rank.history.isEmpty {
                Text(String(localized: "First season")).font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            } else {
                ScrollView(.horizontal) { HStack(alignment: .top, spacing: 18) { ForEach(rank.history.prefix(6), id: \.season) { seasonChip($0) } } }
                    .scrollIndicators(.hidden).scrollClipDisabled()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ranked.hall.seasons")
    }

    private func seasonChip(_ record: SeasonRecord) -> some View {
        VStack(spacing: 2) {
            RankEmblem(tier: record.final.tier, size: 64).padding(.bottom, 6)
            Text(record.final.title).font(ArenaMenuStyle.title(16)).foregroundStyle(ArenaMenuStyle.text)
            Text(RankLadder.seasonName(record.season)).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            Text("\(record.wins)–\(record.losses)").font(ArenaMenuStyle.font(14, .semibold)).monospacedDigit().foregroundStyle(ArenaMenuStyle.text.opacity(0.85))
        }
        .lineLimit(1).frame(minWidth: 92)
        .accessibilityElement(children: .combine)
    }

    static func daysLeft(_ season: String) -> String {
        guard let end = RankLadder.seasonEnd(season) else { return "" }
        let days = max(0, Int(ceil(end.timeIntervalSinceNow / 86_400)))
        return days == 1 ? String(localized: " · 1 day left") : String(localized: " · \(days) days left")
    }
}

/// The hall's cards rise into place one after another.
private struct HallEntrance: ViewModifier {
    let shown: Bool
    let delay: Double
    @Environment(\.magicReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 28)
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.82).delay(delay), value: shown)
    }
}

/// A slow breathing glow of the tier's metal behind the badge.
private struct RankGlow: View {
    let tier: RankTier
    let size: CGFloat
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            glow(0)
        } else {
            AmbientLoop(period: 5.2) { phase in glow(0.5 - 0.5 * cos(2 * .pi * phase)) }
        }
    }

    private func glow(_ breath: Double) -> some View {
        Circle()
            .fill(RadialGradient(colors: [tier.tint.opacity(0.55), tier.tint.opacity(0.12), .clear], center: .center,
                                 startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
            .scaleEffect(0.9 + 0.16 * breath)
            .opacity(0.7 + 0.3 * breath)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// How far through the tier you are: a plain arc round the emblem in the tier's metal.
struct RankDial: View {
    let share: Double
    let tint: Color

    var body: some View {
        let sweep = 0.66
        ZStack {
            Circle().trim(from: 0, to: sweep).stroke(ArenaMenuStyle.veil(0.12), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            Circle().trim(from: 0, to: sweep * max(0.012, min(1, share))).stroke(tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .shadow(color: tint.opacity(0.6), radius: 7)
        }
        .rotationEffect(.degrees(90 + 180 * (1 - sweep))).padding(18)
        .accessibilityHidden(true)
    }
}

// MARK: - Leaderboard

/// The season's standings from the server (mm_ranked_leaderboard): everyone or friends, the top three as their commanders'
/// art, rows that slide when places change, a pulsing dot for who's online and your own row pinned when it's off the list.
/// Refreshes every 20 seconds while open. Android's RankedLeaderboardScreen matches it.
struct RankedLeaderboardView: View {
    @ObservedObject var account: PlayerAccount
    let back: () -> Void

    static let refreshSeconds: UInt64 = 20

    private enum Load: Equatable {
        case loading
        case loaded(RankedLeaderboard)
        case offline
    }

    private struct ProfileTarget: Identifiable {
        let name: String
        var id: String { name }
    }

    /// Everyone, friends, or last season's champions (from the everyone board).
    private enum Tab: Hashable { case everyone, friends, champions }
    @State private var tab: Tab = .everyone
    private var scope: RankedLeaderboard.Scope { tab == .friends ? .friends : .everyone }
    @State private var load: Load = .loading
    @State private var lastPositions: [String: Int] = [:]
    /// Places gained (positive) or lost since the last refresh.
    @State private var moves: [String: Int] = [:]
    @State private var podiumUp = false
    @State private var active = true
    @State private var profile: ProfileTarget?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.joinFriendTable) private var joinFriendTable
    /// Compact height: the phone held sideways.
    @Environment(\.verticalSizeClass) private var verticalSize

    /// Sideways the podium stands on the left and the standings run down the right (Caleb, 2026-10-22), with your own row at
    /// the head of the list when it's off it; upright the podium leads and your row is pinned below.
    var body: some View {
        let wide = verticalSize == .compact
        ZStack(alignment: .bottom) {
            // Upright a look's own head names the page and leads back.
            TavernLobbyPage(title: wide || LookSkin.look == .today ? String(localized: "Leaderboard") : "", backTitle: String(localized: "Ranked Hall"), back: back,
                            showsBack: wide || LookSkin.look == .today, contentWidth: wide ? 900 : nil) {
                if wide {
                    HStack(spacing: 16) {
                        scopePicker.frame(width: 330)
                        if case .loaded(let board) = load { liveStrip(board) }
                    }
                } else {
                    scopePicker
                }
                switch load {
                case .loading:
                    SocialWaiting(text: String(localized: "Gathering the standings…"))
                case .offline:
                    note(String(localized: "The leaderboard needs your profile and a connection. Sign in from your profile, then come back."),
                         identifier: "leaderboard.offline")
                case .loaded(let board):
                    if !wide { liveStrip(board) }
                    standings(board, wide: wide)
                    if board.pinnedMe != nil && !wide { Color.clear.frame(height: 72) }
                }
            }
            if !wide, tab != .champions, case .loaded(let board) = load, let me = board.pinnedMe { pinnedRow(me) }
        }
        .onChange(of: scenePhase) { _, phase in active = phase == .active }
        .task(id: scope) {
            lastPositions = [:]
            moves = [:]
            if case .loaded(let board) = load, board.scope != scope.rawValue { load = .loading }
            while !Task.isCancelled {
                if active { await refresh() }
                try? await Task.sleep(nanoseconds: Self.refreshSeconds * 1_000_000_000)
            }
        }
        .fullScreenCover(item: $profile) { target in
            PublicProfileView(account: account, username: target.name) { profile = nil }
                .environment(\.joinFriendTable, joinFriendTable)
        }
    }

    private func refresh() async {
        let board = await account.rankedLeaderboard(scope)
        guard !Task.isCancelled else { return }
        guard let board else {
            if case .loaded = load { return }  // keep the last standings through a dropped connection
            load = .offline
            return
        }
        let now = Dictionary(board.entries.map { ($0.username, $0.position) }, uniquingKeysWith: { first, _ in first })
        var changed: [String: Int] = [:]
        for (name, position) in now {
            if let before = lastPositions[name], before != position { changed[name] = before - position }
        }
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.6, dampingFraction: 0.82)) {
            moves = changed
            lastPositions = now
            load = .loaded(board)
        }
    }

    private func open(_ entry: RankedLeaderboard.Entry) {
        GameAudio.shared.play(.uiOpen)
        profile = ProfileTarget(name: entry.username)
    }

    // MARK: Scope

    /// Everyone, friends or last season's champions, as words in line with the page (PlayWords keeps 20 pt of its own).
    private var scopePicker: some View {
        PlayWords(options: [(Tab.everyone, String(localized: "Everyone"), "leaderboard.scope.Everyone"),
                            (Tab.friends, String(localized: "Friends"), "leaderboard.scope.Friends"),
                            (Tab.champions, String(localized: "Champions"), "leaderboard.scope.Champions")], selection: $tab)
            .padding(.horizontal, -20).padding(.vertical, -8)
    }

    @ViewBuilder private func standings(_ board: RankedLeaderboard, wide: Bool) -> some View {
        if tab == .champions {
            champions(board, compact: wide)
        } else if board.entries.isEmpty {
            note(scope == .friends
                 ? String(localized: "None of your friends has played ranked this season yet. Challenge one from Friends.")
                 : String(localized: "Nobody has played ranked this season yet. Win a game to take the top spot."), identifier: "leaderboard.empty")
        } else if wide {
            HStack(alignment: .top, spacing: 26) {
                podium(Array(board.entries.prefix(3)), compact: true).frame(width: 330)
                VStack(spacing: 0) {
                    if let me = board.pinnedMe { row(me, pinned: true) }
                    rows(Array(board.entries.dropFirst(3)))
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            podium(Array(board.entries.prefix(3)), compact: false)
            rows(Array(board.entries.dropFirst(3)))
        }
    }

    // MARK: Champions
    /// Last season's top three on their podium, or when the first are crowned.
    @ViewBuilder
    private func champions(_ board: RankedLeaderboard, compact: Bool) -> some View {
        if let champions = board.champions, !champions.entries.isEmpty {
            VStack(alignment: .leading, spacing: 18) {
                Text(String(localized: "\(RankLadder.seasonName(champions.season)) champions")).font(ArenaMenuStyle.title(21))
                    .foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
                podium(champions.entries.map(\.row), compact: compact).frame(maxWidth: compact ? 420 : nil)
            }
            .accessibilityIdentifier("leaderboard.champions")
        } else {
            note(String(localized: "The first champions are crowned when \(RankLadder.seasonName(board.season)) ends."), identifier: "leaderboard.champions.empty")
        }
    }

    // MARK: Live strip

    private func liveStrip(_ board: RankedLeaderboard) -> some View {
        HStack(spacing: 9) {
            LeaderboardOnlineDot(size: 9)
            Text(board.online == 1 ? String(localized: "1 player online") : String(localized: "\(board.online) players online"))
                .font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.text)
            Spacer(minLength: 8)
            // A new look writes what fits at a size that can be read: when the season ends.
            Text(LookSkin.look != .today ? RankLadder.seasonCountdown(board.season).map { String(localized: "Season \($0)") } ?? RankLadder.seasonName(board.season)
                 : [String(localized: "\(board.total) ranked"), RankLadder.seasonName(board.season), RankLadder.seasonCountdown(board.season)]
                    .compactMap { $0 }.joined(separator: " · "))
                .font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("leaderboard.live")
    }

    // MARK: Podium

    /// The top three, first in the middle and highest, as their commanders' art. `compact` (sideways) makes them smaller so
    /// the names always show.
    private func podium(_ top: [RankedLeaderboard.Entry], compact: Bool) -> some View {
        let order = top.count == 3 ? [top[1], top[0], top[2]] : (top.count == 2 ? [top[1], top[0]] : top)
        return HStack(alignment: .bottom, spacing: 8) { ForEach(order) { podiumStep($0, compact: compact) } }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .onAppear { podiumUp = true }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("leaderboard.podium")
    }

    private func podiumStep(_ entry: RankedLeaderboard.Entry, compact: Bool) -> some View {
        let place = entry.position, first = place == 1
        let size: CGFloat = compact ? (first ? 90 : 66) : (first ? 128 : 92)
        let up = podiumUp || reduceMotion
        return Button { open(entry) } label: {
            VStack(spacing: 1) {
                picture(entry, size: size)
                    .background { if first { RankGlow(tier: entry.rank.tier, size: size * 1.7) } }
                    .padding(.bottom, 8)
                Text("\(place)").font(ArenaMenuStyle.title(first ? 34 : 27)).monospacedDigit()
                    .foregroundStyle(first ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                Text(entry.username).font(ArenaMenuStyle.title(first ? 19 : 16)).foregroundStyle(entry.you ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                    .minimumScaleFactor(0.6)
                Text(entry.title ?? entry.rank.title).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim).minimumScaleFactor(0.8)
            }
            .lineLimit(1)
            .padding(.bottom, first ? (compact ? 12 : 28) : 0)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        // They rise into place, the first one last.
        .offset(y: up ? 0 : 34).opacity(up ? 1 : 0)
        .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.76).delay(first ? 0.24 : place == 2 ? 0.12 : 0), value: podiumUp)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(entry))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("leaderboard.row.\(entry.username)")
    }

    /// Their commander's art, round, with their rank's emblem on its rim (the emblem alone without a commander) and a dot while
    /// they're online.
    private func picture(_ entry: RankedLeaderboard.Entry, size: CGFloat) -> some View {
        ZStack(alignment: .bottomTrailing) {
            if let commander = entry.commander, !commander.isEmpty {
                ArenaArt(name: commander, variant: size > 60 ? .inspection : .board, focus: 0.15).frame(width: size, height: size).clipShape(Circle())
                RankEmblem(tier: entry.rank.tier, size: max(22, size * 0.34)).offset(x: 4, y: 3)
            } else {
                RankEmblem(tier: entry.rank.tier, size: size)
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) { if entry.online { LeaderboardOnlineDot(size: size > 60 ? 12 : 9).padding(size * 0.05) } }
    }

    // MARK: Rows

    /// The standings below the podium, a tier's name over its first row.
    private func rows(_ entries: [RankedLeaderboard.Entry]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                if index == 0 || entries[index - 1].rank.tier != entry.rank.tier {
                    Text(entry.rank.tier.name).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text)
                        .padding(.top, index == 0 ? 4 : 24).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                }
                row(entry, pinned: false)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
            }
        }
    }

    /// Your row over the foot of the list: the page's own dark rises behind it.
    private func pinnedRow(_ me: RankedLeaderboard.Entry) -> some View {
        row(me, pinned: true)
            .frame(maxWidth: 728)
            .padding(.horizontal, 16).padding(.bottom, 4)
            .frame(maxWidth: .infinity)
            .background {
                LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0), location: 0), .init(color: ArenaGlass.ground.opacity(0.96), location: 0.3),
                                       .init(color: ArenaGlass.ground, location: 1)], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -30).ignoresSafeArea(edges: [.bottom, .horizontal]).allowsHitTesting(false)
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func row(_ entry: RankedLeaderboard.Entry, pinned: Bool) -> some View {
        Button { open(entry) } label: {
            HStack(spacing: 12) {
                Text("\(entry.position)").font(ArenaMenuStyle.title(19)).monospacedDigit().foregroundStyle(entry.you ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                    .lineLimit(1).minimumScaleFactor(0.6).frame(width: 34, alignment: .leading)
                picture(entry, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.username).font(ArenaMenuStyle.title(17, .semibold)).foregroundStyle(entry.you ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                    Text([entry.rank.title, entry.title, entry.winRate.map { String(localized: "\($0)% wins") }].compactMap { $0 }.joined(separator: " · "))
                        .font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                }
                .lineLimit(1)
                Spacer(minLength: 6)
                form(entry)
            }
            .frame(minHeight: 68)
            .overlay(alignment: .bottom) { if !pinned { Rectangle().fill(ArenaMenuStyle.veil(0.08)).frame(height: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(entry))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(pinned ? "leaderboard.me" : "leaderboard.row.\(entry.username)")
    }

    /// The record with a move or a streak beside it, over the pips toward the next division.
    private func form(_ entry: RankedLeaderboard.Entry) -> some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 8) {
                if let move = moves[entry.username] { moveMark(move) }
                else if let streak = entry.streak, streak >= 3 { streakMark(streak) }
                Text("\(entry.wins)–\(entry.losses)").font(ArenaMenuStyle.font(15, .semibold)).monospacedDigit().foregroundStyle(ArenaMenuStyle.text)
            }
            if entry.rank.tier != .mythic { RankPips(filled: entry.rank.pips, tier: entry.rank.tier, size: 7) }
        }
        .fixedSize()
    }

    /// Three straight wins or more: a flame with the count.
    private func streakMark(_ streak: Int) -> some View {
        HStack(spacing: 2) {
            Image(sign: "flame.fill").font(.system(size: 12, weight: .bold))
            Text("\(streak)").font(ArenaMenuStyle.font(13, .bold)).monospacedDigit()
        }
        .foregroundStyle(ArenaMenuStyle.emberWord)
    }

    private func moveMark(_ move: Int) -> some View {
        HStack(spacing: 2) {
            Image(sign: move > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill").font(.system(size: 9, weight: .bold))
            Text("\(abs(move))").font(ArenaMenuStyle.font(13, .bold)).monospacedDigit()
        }
        .foregroundStyle(move > 0 ? ArenaMenuStyle.win : ArenaMenuStyle.loss)
        .transition(.scale.combined(with: .opacity))
    }

    private func accessibilityText(_ entry: RankedLeaderboard.Entry) -> String {
        var parts = [String(localized: "Number \(entry.position)"), entry.username, entry.rank.title]
        if let title = entry.title { parts.append(title) }
        if entry.online { parts.append(String(localized: "online")) }
        parts.append(String(localized: "\(entry.wins) wins, \(entry.losses) losses"))
        if let streak = entry.streak, streak >= 3 { parts.append(String(localized: "\(streak) wins in a row")) }
        if entry.you { parts.append(String(localized: "you")) }
        return parts.joined(separator: ", ")
    }

    private func note(_ text: String, identifier: String) -> some View {
        Text(text).font(ArenaMenuStyle.font(16, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
            .accessibilityIdentifier(identifier)
    }
}

/// A glowing green dot with a slow ring pulsing out of it: this player is online now.
struct LeaderboardOnlineDot: View {
    static let color = Color(red: 0.45, green: 0.92, blue: 0.45)
    var size: CGFloat = 8
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            dot(0)
        } else {
            AmbientLoop(period: 1.6) { phase in dot(1 - (1 - phase) * (1 - phase)) }
        }
    }

    private func dot(_ pulse: Double) -> some View {
        ZStack {
            Circle().fill(Self.color.opacity(0.5))
                .scaleEffect(1 + 1.4 * pulse)
                .opacity(0.8 * (1 - pulse))
            Circle()
                .fill(RadialGradient(colors: [.white, Self.color], center: .init(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.6))
                .overlay(Circle().strokeBorder(Color.black.opacity(0.5), lineWidth: 1))
                .shadow(color: Self.color, radius: 3)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
