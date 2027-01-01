import SwiftUI

/// Another player's profile (or your own, as others see it): their rank and its history, record, commanders, colors and
/// recent games with the names of who they played. Add friend, Challenge, Block and Report live here. Opponents' names
/// open their profiles in turn. One page like Home and your own profile (Caleb, 2026-12-30: "I need it to be unified"):
/// their commander's art to the top edge with their name on it, then each part under a large heading, no boxes. Sideways
/// the art is the left of the screen. Android's PublicProfileScreen has the same parts.
struct PublicProfileView: View {
    @ObservedObject var account: PlayerAccount
    /// Joins a friend's open table by its code (set at the root; nil hides the button).
    @Environment(\.joinFriendTable) private var joinFriendTable
    let username: String
    /// Challenges a friend who is online to a Quick Match or a Ranked game (nil hides the button).
    var challenge: ((String, PlayMode) -> Void)? = nil
    /// Your ranked step this season: Ranked challenges need a friend in the same tier.
    var myRankStep: Int? = nil
    let close: () -> Void

    private enum Load: Equatable {
        case loading
        case loaded(PublicProfile)
        case notFound
        case unavailable
        case failed(String)
    }

    /// The profiles opened one from another (an opponent's name); back returns along them.
    @State private var stack: [String] = []
    @State private var load: Load = .loading
    @State private var confirmBlock = false
    @State private var confirmReport = false
    @State private var showAllGames = false
    @State private var messageWith: String?
    /// The name has left the screen, so the bar says it, on ground of its own.
    @State private var passed = false

    private var shown: String { stack.last ?? username }
    private var isLoaded: Bool { if case .loaded = load { return true } else { return false } }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height
            ZStack(alignment: .bottom) {
                PageGround(page: .profile)
                Group {
                    if case .loaded(let profile) = load { page(profile, wide: wide, size: proxy.size, top: proxy.safeAreaInsets.top) } else { waiting }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let notice = account.notice, account.phase == .ready {
                    SocialNotice(text: notice) { account.notice = nil }
                }
            }
            // Sideways the bar keeps to the art, clear of the buttons beside it.
            .overlay(alignment: .topLeading) { bar.frame(width: wide && isLoaded ? proxy.size.width * 0.42 : proxy.size.width).padding(.top, wide ? 10 : 2) }
        }
        .environment(\.arenaBoard, true)
        .environment(\.tavernBoard, true)
        .preferredColorScheme(ArenaMenuStyle.scheme)
        .foregroundStyle(ArenaMenuStyle.text)
        .tint(ArenaMenuStyle.gold)
        .task(id: shown) { await reload() }
        .fullScreenCover(item: Binding(get: { messageWith.map(ConversationTarget.init) }, set: { messageWith = $0?.name })) { target in
            FriendConversationView(account: account, username: target.name) { messageWith = nil }
        }
        .onAppear { if stack.isEmpty { stack = [username] } }
        .tavernConfirmation(active: true, title: String(localized: "Block \(shown)?"),
                            message: String(localized: "They're removed from your friends and can't send you requests. You can unblock them in Friends later."),
                            isPresented: $confirmBlock,
                            actions: [TavernDialogAction(title: String(localized: "Block"), destructive: true) {
                                Task { await account.block(shown); close() }
                            }])
        .tavernConfirmation(active: true, title: String(localized: "Report \(shown)?"),
                            message: String(localized: "The developer reviews reports of a name or a profile. You can also block them."),
                            isPresented: $confirmReport,
                            actions: [TavernDialogAction(title: String(localized: "Report"), destructive: true) {
                                Task { await account.report(shown, message: nil, context: "profile") }
                            }])
    }

    private func goBack() {
        if stack.count > 1 { stack.removeLast(); showAllGames = false } else { close() }
    }

    private func reload() async {
        load = .loading
        let result = await account.publicProfile(shown)
        guard !Task.isCancelled else { return }
        switch result {
        case .profile(let profile): load = .loaded(profile)
        case .notFound: load = .notFound
        case .unavailable: load = .unavailable
        case .failed(let message): load = .failed(message)
        }
    }

    // MARK: The page

    /// Back and the ⋯ menu, over the art and always in reach. The name stands here only until the page has its own.
    private var bar: some View {
        HStack(spacing: 8) {
            PlayBackButton(action: goBack)
                .accessibilityLabel(stack.count > 1 ? String(localized: "Back") : String(localized: "Friends"))
            if case .loaded(let profile) = load {
                if passed {
                    Text(profile.username).font(ArenaMenuStyle.title(24)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityHidden(true).transition(.opacity)
                }
                Spacer(minLength: 0)
                if !profile.isSelf { moreMenu(profile) }
            } else {
                Text(shown).font(ArenaMenuStyle.title(24)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 10)
        .background {
            if passed {
                // Whole under the name, and only then thinner: a heading passing there touched it.
                VStack(spacing: 0) {
                    ArenaGlass.ground.opacity(0.97)
                    LinearGradient(colors: [ArenaGlass.ground.opacity(0.97), ArenaGlass.ground.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 24)
                }
                // Up under the clock too: the bar hangs over the page, so the safe area is not its own to ignore.
                .padding(.bottom, -26).padding(.top, -140).allowsHitTesting(false).transition(.opacity)
            }
        }
    }

    /// Before there is a profile to show: opening it, or why it can't.
    private var waiting: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch load {
            case .loading: SocialWaiting(text: String(localized: "Opening \(shown)'s profile…"))
            case .notFound: note(String(localized: "No player has that name, or you can't see them."))
            case .unavailable: note(String(localized: "Player profiles arrive with the next server update. You can still add friends and play with them."))
            case .failed(let message):
                note(message)
                Button(String(localized: "Try again")) { Task { await reload() } }
                    .buttonStyle(ArenaButtonStyle(kind: .secondary))
                    .accessibilityIdentifier("publicProfile.retry")
            case .loaded: EmptyView()
            }
        }
        .frame(maxWidth: 560, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 20).padding(.top, 72)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(ArenaMenuStyle.font(17, .medium)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("publicProfile.note")
    }

    @ViewBuilder
    private func page(_ profile: PublicProfile, wide: Bool, size: CGSize, top: CGFloat) -> some View {
        if wide {
            HStack(spacing: 0) {
                header(profile, wide: true).frame(width: size.width * 0.42)
                scroller {
                    parts(profile).padding(.horizontal, 20).padding(.top, 14)
                }
            }
        } else {
            // The art starts at the very top of the screen, under the clock, and leaves with the page.
            scroller {
                let hasArt = commander(profile) != nil
                header(profile, wide: false).frame(height: (hasArt ? max(230, min(360, size.height * 0.42)) : 220) + top)
                    .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < top + 104 } action: { now in withAnimation(.easeOut(duration: 0.15)) { passed = now } }
                parts(profile).padding(.horizontal, 20).padding(.top, 10)
            }
            .ignoresSafeArea(edges: .top)
        }
    }

    private func scroller<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(spacing: 0) { content() }.padding(.bottom, 60)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .mask(ArenaScrollFade().ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
        .accessibilityIdentifier("lobby.scroll")
    }

    private func commander(_ profile: PublicProfile) -> String? { profile.favoriteCommander ?? profile.summary.commanders.first?.id }

    /// Their commander's art, sinking into the ground, with who they are on it.
    private func header(_ profile: PublicProfile, wide: Bool) -> some View {
        let commander = self.commander(profile)
        return ZStack(alignment: .bottomLeading) {
            if let commander { art(commander, wide: wide) }
            VStack(alignment: .leading, spacing: 4) {
                if commander == nil {
                    FriendPicture(name: profile.username, size: 64).padding(.bottom, 6)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(String(localized: "Profile picture"))
                        .accessibilityIdentifier("publicProfile.picture")
                }
                Text(profile.username).font(ArenaMenuStyle.title(wide ? 32 : 40)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(1).minimumScaleFactor(0.55)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("publicProfile.name")
                standing(profile)
            }
            .shadow(color: ArenaMenuStyle.shade.opacity(0.85), radius: 5, y: 1)
            .padding(.horizontal, 20).padding(.bottom, wide ? 22 : 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("publicProfile.header")
    }

    private func art(_ commander: String, wide: Bool) -> some View {
        PlayHeroArt(commander: commander)
            .overlay {
                LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0.5), location: 0), .init(color: .clear, location: 0.26),
                                       .init(color: .clear, location: 0.42), .init(color: ArenaGlass.ground.opacity(0.82), location: 0.8),
                                       .init(color: ArenaGlass.ground, location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .overlay {
                if wide {
                    LinearGradient(stops: [.init(color: .clear, location: 0.6), .init(color: ArenaGlass.ground, location: 1)], startPoint: .leading, endPoint: .trailing)
                }
            }
            .ignoresSafeArea(edges: wide ? [.vertical, .leading] : [])
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Profile picture: \(commander)"))
            .accessibilityIdentifier("publicProfile.picture")
    }

    /// Whether they are online, their title, and what they are to you, on one line.
    private func standing(_ profile: PublicProfile) -> some View {
        HStack(spacing: 7) {
            if let online = profile.online {
                if online { FriendOnlineDot() }
                Text(online ? String(localized: "Online") : String(localized: "Offline"))
                Text(verbatim: "·").accessibilityHidden(true)
            }
            if let title = profile.title {
                Text(title).foregroundStyle(ArenaMenuStyle.gold)
                Text(verbatim: "·").accessibilityHidden(true)
            }
            // A profile you can't open says why under the buttons, once.
            if !profile.restricted || profile.relation != "none" { Text(relationText(profile)) }
        }
        .font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.text.opacity(0.85))
        .lineLimit(1).minimumScaleFactor(0.8)
    }

    private func relationText(_ profile: PublicProfile) -> String {
        switch profile.relation {
        case "self": return String(localized: "You")
        case "friend": return String(localized: "Friend")
        case "outgoing": return String(localized: "Requested")
        case "incoming": return String(localized: "Wants to be your friend")
        default: return profile.visibility == .public ? String(localized: "Public profile") : profile.visibility.title
        }
    }

    // MARK: What you can do

    @ViewBuilder
    private func actions(_ profile: PublicProfile) -> some View {
        if !profile.isSelf {
            HStack(spacing: 12) {
                switch profile.relation {
                case "friend": friendActions(profile)
                case "outgoing":
                    Button(String(localized: "Request sent")) {}.buttonStyle(ArenaPlayButtonStyle(cancel: true, fontSize: 18)).disabled(true)
                        .accessibilityIdentifier("publicProfile.requested")
                case "incoming":
                    Button(String(localized: "Decline")) { respond(profile, accept: false) }
                        .buttonStyle(ArenaPlayButtonStyle(cancel: true, fontSize: 18)).accessibilityIdentifier("publicProfile.decline")
                    Button(String(localized: "Accept request")) { respond(profile, accept: true) }
                        .buttonStyle(ArenaPlayButtonStyle(fontSize: 18)).accessibilityIdentifier("publicProfile.accept")
                default:
                    Button(String(localized: "Add friend")) { addFriend(profile) }
                        .buttonStyle(ArenaPlayButtonStyle(fontSize: 20)).accessibilityIdentifier("publicProfile.add")
                }
            }
            .frame(height: 54)
        }
    }

    @ViewBuilder
    private func friendActions(_ profile: PublicProfile) -> some View {
        let code = joinFriendTable == nil ? nil : account.friends.first(where: { $0.username == profile.username })?.joinableCode
        let plays = code != nil || (challenge != nil && profile.online == true)
        if account.messagesAvailable {
            Button { messageWith = profile.username } label: { Label(String(localized: "Message"), sign: "bubble.left.fill") }
                .buttonStyle(ArenaPlayButtonStyle(cancel: plays, fontSize: 18))
                .accessibilityIdentifier("publicProfile.message")
        }
        // A friend hosting a table with a seat open: join it from here (Caleb, 2026-10-26).
        if let join = joinFriendTable, let code {
            Button { GameAudio.shared.play(.uiConfirm); join(code); close() } label: { Text(String(localized: "Join table")) }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 18))
                .accessibilityLabel(String(localized: "Join \(profile.username)'s table"))
                .accessibilityIdentifier("publicProfile.join")
        } else if let challenge, profile.online == true { challengeMenu(profile, challenge) }
    }

    private func moreMenu(_ profile: PublicProfile) -> some View {
        TavernMenu(arrowEdge: .top) {
            TavernMenuItem(title: String(localized: "Report player"), systemImage: "exclamationmark.bubble", destructive: true) { confirmReport = true }
            TavernMenuItem(title: String(localized: "Block player"), systemImage: "hand.raised", destructive: true) { confirmBlock = true }
        } label: {
            Image(sign: "ellipsis").font(.system(size: 17, weight: .bold)).foregroundStyle(ArenaMenuStyle.text)
                .frame(width: 40, height: 40)
                .background { if LookSkin.look == .today { Circle().fill(ArenaMenuStyle.well(0.45)) } else { LookWell(round: true) } }
                .frame(width: 48, height: 48).contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "More about \(profile.username)"))
        .accessibilityIdentifier("publicProfile.more")
    }

    private func challengeMenu(_ profile: PublicProfile, _ challenge: @escaping (String, PlayMode) -> Void) -> some View {
        let mayRank = myRankStep.map { FriendChallengeRules.mayRank(myStep: $0, friendStep: profile.rank?.position?.step) } ?? false
        return TavernMenu(arrowEdge: .top) {
            TavernMenuItem(title: String(localized: "Quick Match"), systemImage: "bolt.fill") { challenge(profile.username, .quick); close() }
            TavernMenuItem(title: mayRank ? String(localized: "Ranked") : String(localized: "Ranked · same tier only"), systemImage: "shield.lefthalf.filled") {
                if mayRank { challenge(profile.username, .ranked); close() }
            }
        } label: {
            ArenaButtonFace(label: Text(String(localized: "Challenge")), kind: .primary, font: ArenaMenuStyle.title(18))
        }
        .accessibilityLabel(String(localized: "Challenge \(profile.username)"))
        .accessibilityIdentifier("publicProfile.challenge")
    }

    private func addFriend(_ profile: PublicProfile) {
        Task { await account.addFriend(profile.username); await reload() }
    }

    private func respond(_ profile: PublicProfile, accept: Bool) {
        guard let friend = account.friends.first(where: { $0.username == profile.username }) else { return }
        Task { await account.respond(to: friend, accept: accept); await reload() }
    }

    // MARK: Parts

    private func parts(_ profile: PublicProfile) -> some View {
        VStack(alignment: .leading, spacing: 34) {
            actions(profile)
            if profile.restricted { restricted(profile) } else { story(profile) }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    private func restricted(_ profile: PublicProfile) -> some View {
        HStack(spacing: 12) {
            Image(sign: "lock.fill").font(.system(size: 19, weight: .semibold)).foregroundStyle(ArenaMenuStyle.dim).accessibilityHidden(true)
            Text(profile.visibility == .friends ? String(localized: "Only friends can open this profile.") : String(localized: "This profile is private."))
                .font(ArenaMenuStyle.title(19)).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("publicProfile.restricted")
    }

    @ViewBuilder
    private func story(_ profile: PublicProfile) -> some View {
        if profile.isSelf {
            ProfileEmptyNote(text: String(localized: "This is how other players see your profile. It is \(profile.visibility.title.lowercased())."))
                .accessibilityIdentifier("publicProfile.selfNote")
        }
        if !profile.awards.isEmpty {
            part(String(localized: "Awards")) { AwardShelf(awards: profile.awards, size: 56) }
                .accessibilityIdentifier("publicProfile.awards")
        }
        rankPart(profile)
        recordPart(profile.summary)
        weeksPart(profile.summary)
        if !profile.summary.commanders.isEmpty {
            part(String(localized: "Most played commanders")) { CommanderTiles(shares: profile.summary.commanders) }
        }
        if !profile.summary.colors.isEmpty {
            part(String(localized: "Color identity")) { ProfileColorShares(shares: profile.summary.colors) }
        }
        gamesPart(profile)
    }

    private func part<Content: View>(_ title: String, trailing: String? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ProfileSectionTitle(text: title, trailing: trailing)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rankPart(_ profile: PublicProfile) -> some View {
        VStack(alignment: .leading, spacing: 30) {
            if let rank = profile.rank, let position = rank.position {
                PublicRankLine(rank: rank, position: position)
            } else {
                part(String(localized: "Rank")) { ProfileEmptyNote(text: String(localized: "\(profile.username) hasn't played ranked this season.")) }
            }
            part(String(localized: "Rank history")) {
                if profile.summary.rankPoints.isEmpty {
                    ProfileEmptyNote(text: String(localized: "No ranked games to chart yet."))
                } else {
                    RankHistoryChart(points: profile.summary.rankPoints)
                }
            }
            if !profile.seasons.isEmpty {
                part(String(localized: "Season badges")) { SeasonBadgeShelf(badges: profile.seasons, size: 52) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("publicProfile.rank")
    }

    private func recordPart(_ summary: ProfileSummary) -> some View {
        part(String(localized: "Record"), trailing: String(localized: "\(summary.games) games")) {
            if summary.games == 0 {
                ProfileEmptyNote(text: String(localized: "No games to show yet."))
            } else {
                ProfileRecordFigure(summary: summary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("publicProfile.stats")
    }

    private func weeksPart(_ summary: ProfileSummary) -> some View {
        part(String(localized: "Games over time"), trailing: String(localized: "last 8 weeks")) {
            if summary.weeks.allSatisfy({ $0.games == 0 }) {
                ProfileEmptyNote(text: String(localized: "Nothing played in the last eight weeks."))
            } else {
                WeeklyBars(weeks: summary.weeks)
            }
        }
    }

    private func gamesPart(_ profile: PublicProfile) -> some View {
        part(String(localized: "Recent games"), trailing: String(localized: "\(profile.games.count) shown")) {
            if profile.games.isEmpty { ProfileEmptyNote(text: String(localized: "No recent games to show.")) }
            VStack(spacing: 0) {
                ForEach(profile.games.prefix(showAllGames ? 30 : 6)) { game in
                    ProfileGameCard(game: game, identifier: "publicProfile.game.\(game.id)",
                                    openPlayer: { name in stack.append(name); showAllGames = false })
                }
            }
            if profile.games.count > 6 {
                Button(showAllGames ? String(localized: "Show fewer") : String(localized: "Show more")) { withAnimation { showAllGames.toggle() } }
                    .buttonStyle(ArenaButtonStyle(kind: .secondary))
                    .accessibilityIdentifier("publicProfile.games.more")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("publicProfile.history")
    }
}

/// This season's rank, as on your own profile: the emblem, its name, the season's games and the peak.
private struct PublicRankLine: View {
    let rank: PublicProfile.Rank
    let position: RankPosition

    var body: some View {
        let peak = RankPosition.atStep(rank.peakStep)
        HStack(spacing: 14) {
            RankBadge(position: position, size: 72, showsPips: false)
            VStack(alignment: .leading, spacing: 3) {
                Text(position.title).font(ArenaMenuStyle.title(25)).foregroundStyle(ArenaMenuStyle.text)
                Text(String(localized: "\(rank.wins) wins · \(rank.losses) losses this season")).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                Text(String(localized: "Peak \(peak.title)")).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct JoinFriendTableKey: EnvironmentKey {
    static let defaultValue: ((String) -> Void)? = nil
}

extension EnvironmentValues {
    /// Joins a friend's open table by its code: the menus' join flow (OnDeviceRootView.openJoinLink).
    var joinFriendTable: ((String) -> Void)? {
        get { self[JoinFriendTableKey.self] }
        set { self[JoinFriendTableKey.self] = newValue }
    }
}

private struct ConversationTarget: Identifiable {
    let name: String
    var id: String { name }
}
