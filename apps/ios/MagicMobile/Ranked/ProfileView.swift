import SwiftUI

/// The player's own profile, made to be looked at: rank and its history, the record, games over time, the commanders played
/// most (as art), color identity, trophies and the latest games. It all stands on the page itself, in the look of
/// `PublicProfileView`. A game with a saved detailed record opens the match dashboard. Android's PlayerProfileScreen
/// matches it.
struct PlayerProfileView: View {
    @ObservedObject var record: PlayerRecordStore
    @ObservedObject var account: PlayerAccount
    let playerName: String
    /// Commanders of the player's own decks (saved, then included), offered as the profile picture.
    var deckCommanders: [String] = []
    /// The playing deck's commander: the portrait until the player chooses one (web Profile, 2026-12-02).
    var playingCommander: String?
    /// The season pass's Collection (sleeves, commander finish, table); nil hides its tiles.
    var openCollection: (() -> Void)?
    let back: () -> Void
    @StateObject private var details = ProfileGameDetails()
    /// How far the words have come up behind a new look's title; they end below it. The art may run under it.
    @State private var tucked: CGFloat = 0
    @State private var deckFilter: String?
    @State private var resultFilter: ResultFilter = .all
    @State private var showAllGames = false
    @State private var review: ProfileDashboardRequest?
    @State private var metadata: NativeDeckMetadataCatalogue?
    @State private var previewAsOthers = false
    /// The title or portrait being chosen, in a panel over the page.
    @State private var choosing: Chooser?
    /// The words under the art: the player, or what they show.
    @State private var tab: ProfileTab = .overview
    /// Compact height: the phone held sideways.
    @Environment(\.verticalSizeClass) private var verticalSize

    enum Chooser { case title, picture }
    enum ProfileTab: Hashable { case overview, customization }

    enum ResultFilter: String, CaseIterable, Identifiable {
        case all, wins, losses, draws
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return String(localized: "All")
            case .wins: return String(localized: "Wins")
            case .losses: return String(localized: "Losses")
            case .draws: return String(localized: "Draws")
            }
        }
        func includes(_ outcome: RankOutcome) -> Bool {
            switch self {
            case .all: return true
            case .wins: return outcome == .win
            case .losses: return outcome == .loss
            case .draws: return outcome == .draw
            }
        }
    }

    private var unlocked: Set<Achievement> { record.achievements }
    private var earnedServerTrophies: Int { account.trophies.filter { $0.awardedAt != nil }.count }

    /// The chosen commander's art to the page's edges with the name on it, then the player's story or what they show, a tap
    /// apart. Upright the art leads the page and leaves with it; sideways it stands beside the page.
    var body: some View {
        let scoped = deckFilter.map { id in record.matches.filter { $0.deckID == id } } ?? record.matches
        let wide = verticalSize == .compact
        return TavernLobbyPage(title: "", back: back, showsBack: false, contentWidth: wide ? 940 : nil, scrolls: false) {
            if wide {
                HStack(alignment: .top, spacing: 16) {
                    scroller { nameBlock(size: 34); page(scoped) }
                    hero(wide: true).frame(width: 330).padding(.bottom, 4)
                }
            } else {
                scroller {
                    // The art runs to the page's edges and up under the bar.
                    Group {
                        if LookSkin.look == .today { hero(wide: false) } else {
                            LookProfileStage(model: LookProfileModel(name: playerName.isEmpty ? String(localized: "Player") : playerName, title: record.title?.title,
                                                                     commander: portrait, choosePortrait: { choose(.picture) }, chooseTitle: { choose(.title) }))
                        }
                    }
                    .frame(height: 400).padding(.horizontal, -16).padding(.top, -8)
                    page(scoped)
                }
            }
        }
        .arenaPanel(isPresented: Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } }), maxWidth: 620) {
            chooserPanel
        }
        .onAppear { record.refreshSeason() }
        .task { await details.refresh() }
        .fullScreenCover(item: $review) { request in
            MatchHistoryDashboard(game: request.game, exactDeck: false, layoutFixture: request.fixture, metadata: metadata)
        }
        .fullScreenCover(isPresented: $previewAsOthers) {
            if let name = account.username {
                PublicProfileView(account: account, username: name, challenge: nil) { previewAsOthers = false }
            }
        }
    }

    /// The scroll runs to the page's edges and keeps the page's margin inside it, so it never cuts the art short.
    private func scroller<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) { content() }.padding(.horizontal, 16).padding(.bottom, 34)
                .onGeometryChange(for: CGFloat.self) { min(42, max(0, -$0.frame(in: .scrollView).minY - 290)) } action: { tucked = $0 }
        }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .mask(ArenaScrollFade(top: tucked > 0 && LookSkin.look != .today ? 16 : 0, clear: LookSkin.look == .today ? 0 : tucked))
            .padding(.horizontal, -16)
            .accessibilityIdentifier("lobby.scroll")
    }

    @ViewBuilder private func page(_ scoped: [MatchRecord]) -> some View {
        // The words start in line with the page (PlayWords keeps 20 pt of its own on each side).
        PlayWords(options: [(ProfileTab.overview, String(localized: "Overview"), "profile.tab.Overview"),
                            (ProfileTab.customization, String(localized: "Customization"), "profile.tab.Customization")], selection: $tab)
            .padding(.horizontal, -20)
        switch tab {
        case .overview: overview(scoped)
        case .customization: customization.padding(.top, 12)
        }
    }

    private func overview(_ scoped: [MatchRecord]) -> some View {
        var summary = ProfileSummary(matches: scoped)
        // The rank history is the ranked standings, whatever deck the totals are narrowed to.
        if deckFilter != nil { summary.rankPoints = ProfileSummary(matches: record.matches).rankPoints }
        return VStack(alignment: .leading, spacing: 34) {
            identity
            standing(summary)
            games(summary, scoped: scoped)
            settings
        }
        .padding(.top, 10)
    }

    /// A part of the page: its title and its pictures, on the page itself.
    private func part<Content: View>(_ title: String, _ identifier: String, trailing: String? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ProfileSectionTitle(text: title, trailing: trailing)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    /// What the player has been given and where they stand on the ladder.
    @ViewBuilder private func standing(_ summary: ProfileSummary) -> some View {
        // Trophies stand on their own shelf; they stay in `awards` for the ceremony.
        let awards = account.awards.filter { !$0.shelf }
        if !awards.isEmpty { part(String(localized: "Awards"), "profile.awards") { AwardShelf(awards: awards) } }
        rankHistory(summary)
        seasonBadges
    }

    /// The record and its charts, all decks or one, then the trophies and the games themselves.
    @ViewBuilder private func games(_ summary: ProfileSummary, scoped: [MatchRecord]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if record.stats.decks.count > 1 { deckFilterRow }
            recordPart(summary, scoped: scoped)
        }
        insightParts(ProfileInsights(games: scoped.map(ProfileGame.init)))
        weeksPart(summary)
        if !summary.commanders.isEmpty { part(String(localized: "Most played commanders"), "profile.commandersPart") { CommanderTiles(shares: summary.commanders) } }
        if !summary.colors.isEmpty { part(String(localized: "Color identity"), "profile.colorsPart") { ProfileColorShares(shares: summary.colors) } }
        trophies
        gamesPart(scoped)
    }

    /// The account, who can see it all, and what this phone keeps.
    @ViewBuilder private var settings: some View {
        AccountSignInCard(account: account)
        privacy
        ProfileHistorySettings(details: details)
    }

    // MARK: Privacy

    /// Who may open this profile: Public (the default), Friends only or Private. The server enforces it.
    private var privacy: some View {
        let signedIn = account.phase == .ready && account.username != nil
        return part(String(localized: "Who can see your profile"), "profile.privacyCard") {
            PlayWords(options: ProfileVisibility.allCases.map { ($0, $0.title, "profile.privacy.\($0.rawValue)") },
                      selection: Binding(get: { account.visibility }, set: { setVisibility($0) }), size: 16)
                .padding(.horizontal, -20).padding(.vertical, -8)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("profile.privacy")
                .disabled(!signedIn || !account.visibilityKnown)
                .opacity(signedIn && account.visibilityKnown ? 1 : 0.55)
            Text(privacyNote(signedIn: signedIn))
                .font(ArenaMenuStyle.font(15, .regular)).foregroundStyle(ArenaMenuStyle.dim).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("profile.privacy.note")
            if signedIn && account.profilesAvailable {
                Button(String(localized: "See it as others do")) { previewAsOthers = true }
                    .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                    .accessibilityIdentifier("profile.privacy.preview")
            }
        }
    }

    private func setVisibility(_ value: ProfileVisibility) {
        guard value != account.visibility else { return }
        Task { await account.setVisibility(value) }
    }

    private func privacyNote(signedIn: Bool) -> String {
        if !signedIn { return String(localized: "Choose your player name in Friends to share a profile with other players.") }
        if !account.visibilityKnown { return String(localized: "Privacy settings arrive with the next server update. Until then your profile stays as it is.") }
        return account.visibility.detail
    }

    // MARK: The player

    /// The name, large in serif, with the chosen title in gold under it.
    private func nameBlock(size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(playerName.isEmpty ? String(localized: "Player") : playerName)
                .font(ArenaMenuStyle.title(size))
                .foregroundStyle(ArenaMenuStyle.text)
                .shadow(color: ArenaMenuStyle.shade.opacity(0.8), radius: 4)
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("profile.name")
            if let title = record.title {
                Text(title.title).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.gold).shadow(color: ArenaMenuStyle.shade.opacity(0.8), radius: 4)
            }
        }
    }

    /// The player in three numbers (games, win rate and trophies), then the season's rank with its record and peak.
    private var identity: some View {
        let rank = record.rank
        let all = ProfileSummary(matches: record.matches)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                progressTile("\(all.games)", String(localized: "Games"))
                progressTile(all.games == 0 ? "–" : "\(Int((Double(all.wins) / Double(all.games) * 100).rounded()))%", String(localized: "Won"))
                progressTile("\(unlocked.count + earnedServerTrophies)", String(localized: "Trophies"))
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("profile.career")
            HStack(alignment: .center, spacing: 14) {
                RankBadge(position: rank.shownPosition, size: 62, showsPips: false, unplaced: rank.isPlacing)
                VStack(alignment: .leading, spacing: 3) {
                    Text(rank.shownTitle).font(ArenaMenuStyle.title(24)).foregroundStyle(ArenaMenuStyle.text)
                    Text(String(localized: "\(rank.wins) wins · \(rank.losses) losses this season")).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                    if rank.peak != rank.position && !rank.isPlacing {
                        Text(String(localized: "Peak \(rank.peak.title)")).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
        }
    }

    /// A number that matters, large, over what it counts.
    private func progressTile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(ArenaMenuStyle.title(32)).monospacedDigit().foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// The chosen commander as Arena's avatar art: full height beside the player sideways, across the top upright with the
    /// name over it. Its name sits at the foot, with the cosmetics pills at the bottom right, as Arena's Avatars pills do.
    /// A tap on the art chooses another portrait.
    private func hero(wide: Bool) -> some View {
        ZStack(alignment: .bottom) {
            Button { choose(.picture) } label: {
                ArenaArt(name: portrait ?? "", colors: [], variant: .inspection, focus: 0.16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(BrandPressStyle())
            .accessibilityLabel(record.shownCommander.map { String(localized: "Profile picture: \($0)") } ?? String(localized: "Profile picture"))
            .accessibilityHint(String(localized: "Choose a portrait"))
            .accessibilityIdentifier("profile.picture")
            LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0.6), location: 0), .init(color: .clear, location: 0.25), .init(color: .clear, location: 0.45),
                                   .init(color: ArenaGlass.ground.opacity(0.85), location: 0.82), .init(color: ArenaGlass.ground, location: 1)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 6) {
                if !wide { nameBlock(size: 42) }
                HStack(alignment: .bottom, spacing: 8) {
                    if let commander = record.shownCommander {
                        Text(commander).font(ArenaMenuStyle.font(13, .semibold)).italic()
                            .foregroundStyle(ArenaMenuStyle.text.opacity(0.85)).lineLimit(2).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 6)
                    titleButton
                    portraitButton
                }
            }
            .padding(.horizontal, wide ? 14 : 16).padding(.bottom, wide ? 14 : 4)
        }
        .clipShape(RoundedRectangle(cornerRadius: wide ? 16 : 0, style: .continuous))
    }

    // MARK: Customization

    /// What the player shows, as pictures side by side with their names under them; a tap opens the chooser, or the Collection
    /// for what the season pass gave. The title is a word, so it stands on a line of its own.
    private var customization: some View {
        let width: CGFloat = 104
        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                look(String(localized: "Portrait"), width: width, identifier: "profile.customize.picture", action: { choosing = .picture }) {
                    ArenaArt(name: portrait ?? "", colors: [], focus: 0.2).frame(width: width, height: width * 1.395)
                        .clipShape(LookPicture(radius: 10))
                }
                if let openCollection {
                    // What the season pass dressed the player in; both open the Collection.
                    look(String(localized: "Sleeve"), width: width, identifier: "profile.customize.sleeve", action: openCollection) {
                        SleeveCard(season: SeasonPass.chosenSleeve(SeasonPass.sleeves(), choice: SeasonPass.sleeveChoice()), width: width)
                    }
                    look(String(localized: "Commander finish"), width: width, identifier: "profile.customize.finish", action: openCollection) {
                        FoilCard(commander: portrait, gilded: SeasonPass.gilded(), width: width)
                    }
                }
            }
            PlayRow(title: String(localized: "Title"), value: record.title?.title ?? String(localized: "No title"),
                    identifier: "profile.customize.title") { choosing = .title }
        }
    }

    /// The portrait: the chosen commander, else the playing deck's.
    private var portrait: String? { record.shownCommander ?? playingCommander }

    private func look<Face: View>(_ title: String, width: CGFloat, identifier: String, action: @escaping () -> Void, @ViewBuilder face: () -> Face) -> some View {
        Button {
            GameAudio.shared.play(.uiOpen)
            action()
        } label: {
            VStack(spacing: 10) {
                face()
                Text(title).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
            }
            .frame(width: width)
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
    }

    private var titleButton: some View {
        Button { choose(.title) } label: { Text(String(localized: "Title")).fixedSize() }
            .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
            .accessibilityLabel(String(localized: "Choose a title"))
            .accessibilityIdentifier("profile.title")
    }

    private var portraitButton: some View {
        // One word, sized to it: a pill is never cut short (the judge, 2026-10-22).
        Button { choose(.picture) } label: { Text(String(localized: "Portrait")).fixedSize() }
            .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
            .accessibilityLabel(String(localized: "Choose a portrait"))
            .accessibilityIdentifier("profile.commander")
    }

    private func choose(_ chooser: Chooser) {
        GameAudio.shared.play(.uiOpen)
        choosing = chooser
    }

    // MARK: Choosers

    /// The titles as lines, the portraits as pictures; a tap chooses and closes.
    private var chooserPanel: some View {
        VStack(spacing: 0) {
            ArenaPanelHeader(title: choosing == .title ? String(localized: "Choose a title") : String(localized: "Choose a portrait"),
                             closeIdentifier: "profile.chooser.close")
            ScrollView {
                Group {
                    if choosing == .title { titleList } else { pictureGrid }
                }
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var titleList: some View {
        VStack(spacing: 0) {
            titleRow(nil)
            ForEach(Achievement.allCases.filter(unlocked.contains), id: \.self) { titleRow($0) }
        }
    }

    private func titleRow(_ value: Achievement?) -> some View {
        let on = record.title == value
        return Button {
            GameAudio.shared.play(.uiConfirm)
            record.title = value
            choosing = nil
        } label: {
            HStack(spacing: 12) {
                Text(value?.title ?? String(localized: "No title")).font(ArenaMenuStyle.title(19, .semibold))
                    .foregroundStyle(on ? ArenaMenuStyle.gold : ArenaMenuStyle.text).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if on { Image(sign: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold) }
            }
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(ArenaMenuStyle.veil(0.08)).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("profile.title.\(value?.rawValue ?? "none")")
    }

    private var pictureGrid: some View {
        let choices = pictureChoices, columns = [GridItem(.adaptive(minimum: 100), spacing: 12, alignment: .top)]
        return VStack(alignment: .leading, spacing: 18) {
            LazyVGrid(columns: columns, spacing: 16) {
                pictureTile(nil, art: record.stats.commanders.first?.label)
                ForEach(choices.played, id: \.self) { pictureTile($0, art: $0) }
            }
            if !choices.decks.isEmpty {
                ProfileSectionTitle(text: String(localized: "Your decks")).padding(.top, 8)
                LazyVGrid(columns: columns, spacing: 16) { ForEach(choices.decks, id: \.self) { pictureTile($0, art: $0) } }
            }
        }
    }

    /// One portrait: the commander's art with its name under it; "Most played" (nil) follows the games.
    private func pictureTile(_ value: String?, art: String?) -> some View {
        let on = record.favoriteCommander == value, shape = LookPicture(radius: 14)
        return Button {
            GameAudio.shared.play(.uiConfirm)
            record.favoriteCommander = value
            choosing = nil
        } label: {
            VStack(spacing: 8) {
                Color.clear.aspectRatio(0.86, contentMode: .fit)
                    .overlay { ArenaArt(name: art ?? "", colors: [], focus: 0.2) }
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(on ? ArenaMenuStyle.emberWord : .clear, lineWidth: 2))
                    .shadow(color: on ? ArenaMenuStyle.ember.opacity(0.5) : .clear, radius: 9)
                Text(value ?? String(localized: "Most played"))
                    .font(ArenaMenuStyle.title(14, .semibold)).foregroundStyle(on ? ArenaMenuStyle.bright : ArenaMenuStyle.text)
                    .lineLimit(2, reservesSpace: true).multilineTextAlignment(.center).minimumScaleFactor(0.9)
                    .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(value ?? String(localized: "Most played"))
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    /// The portrait choices besides "Most played": commanders played most, then the player's decks' commanders, and a
    /// choice from a deck since deleted, which stays selectable.
    private var pictureChoices: (played: [String], decks: [String]) {
        var played = Array(record.stats.commanders.prefix(12).map(\.label))
        var seen = Set(played)
        let decks = deckCommanders.filter { !$0.isEmpty && seen.insert($0).inserted }
        if let current = record.favoriteCommander, !seen.contains(current) { played.append(current) }
        return (played, decks)
    }

    // MARK: Rank

    /// The climb, then where each past season finished, as the Ranked Hall shows it (the judge, 2026-10-22: one answer).
    private func rankHistory(_ summary: ProfileSummary) -> some View {
        part(String(localized: "Rank history"), "profile.season") {
            if summary.rankPoints.isEmpty {
                ProfileEmptyNote(text: String(localized: "Play ranked games to chart your climb."))
            } else {
                RankHistoryChart(points: summary.rankPoints)
            }
            VStack(spacing: 0) { ForEach(record.rank.history.prefix(4), id: \.season) { pastSeason($0) } }
        }
    }

    private func pastSeason(_ past: SeasonRecord) -> some View {
        HStack(spacing: 14) {
            RankEmblem(tier: past.final.tier, size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(past.final.title).font(ArenaMenuStyle.title(17)).foregroundStyle(ArenaMenuStyle.text)
                Text(RankLadder.seasonName(past.season)).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
            Spacer(minLength: 0)
            Text("\(past.wins)–\(past.losses)").font(ArenaMenuStyle.title(17)).monospacedDigit().foregroundStyle(ArenaMenuStyle.text)
        }
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { Rectangle().fill(ArenaMenuStyle.veil(0.08)).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    /// The badge each season earned at its peak, the season in play still being earned (Caleb, 2026-10-26).
    private var seasonBadges: some View {
        let badges = SeasonBadge.earned(rank: record.rank)
        return part(String(localized: "Season badges"), "profile.seasonBadges") {
            if badges.isEmpty {
                ProfileEmptyNote(text: String(localized: "Play ranked to earn this season's badge."))
            } else {
                SeasonBadgeShelf(badges: badges)
            }
        }
    }

    // MARK: Filters

    /// All decks, or one: the totals, charts and games below follow it.
    private var deckFilterRow: some View {
        ProfileFilterRow {
            ProfileChip(title: String(localized: "All decks"), detail: "\(record.matches.count)", selected: deckFilter == nil,
                        identifier: "profile.filter.deck.all") { deckFilter = nil; showAllGames = false }
            ForEach(record.stats.decks.prefix(8)) { deck in
                ProfileChip(title: deck.label, detail: "\(deck.games)", selected: deckFilter == deck.id,
                            identifier: "profile.filter.deck.\(deck.id)") { deckFilter = deck.id; showAllGames = false }
            }
        }
        .accessibilityIdentifier("profile.filter.decks")
    }

    // MARK: Record

    private func recordPart(_ summary: ProfileSummary, scoped: [MatchRecord]) -> some View {
        let form = ProfileInsights(games: scoped.prefix(ProfileInsights.formCount).map(ProfileGame.init)).form
        return part(deckFilter.flatMap { id in record.stats.decks.first { $0.id == id }?.label } ?? String(localized: "Record"),
                    "profile.stats", trailing: String(localized: "\(summary.games) games")) {
            if summary.games == 0 {
                ProfileEmptyNote(text: String(localized: "Your games show here after you play."))
            } else {
                ProfileRecordFigure(summary: summary)
                if form.count >= 3 {
                    VStack(alignment: .leading, spacing: 4) {
                        FormStrip(results: form)
                        Text(String(localized: "Recent form")).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                    }
                    .padding(.top, 8)
                    .accessibilityIdentifier("profile.form")
                }
            }
        }
    }

    // MARK: Insights

    /// Highlights, records by mode and by ranked tier, and how the player does against each commander (ProfileInsights).
    @ViewBuilder private func insightParts(_ insights: ProfileInsights) -> some View {
        if insights.fastestWin != nil || insights.averageMinutes != nil || insights.bestDeck != nil { highlights(insights) }
        if insights.modes.count > 1 || !insights.tiers.isEmpty { records(insights) }
        if !insights.matchups.isEmpty {
            part(String(localized: "Matchups"), "profile.matchups", trailing: String(localized: "most faced")) {
                ForEach(insights.matchups) { line in
                    ProfileRecordLine(title: String(localized: "vs \(line.id)"), line: line) { ProfileRoundArt { ArenaArt(name: line.id, focus: 0.15) } }
                }
            }
        }
    }

    private func highlights(_ insights: ProfileInsights) -> some View {
        part(String(localized: "Highlights"), "profile.highlights") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 18) {
                if let fastest = insights.fastestWin { BigNumber(value: String(localized: "Turn \(fastest)"), label: String(localized: "Fastest win")) }
                if let minutes = insights.averageMinutes {
                    BigNumber(value: String(localized: "\(Int(minutes.rounded())) min"), label: String(localized: "Avg. game"))
                }
                if let wins = insights.averageTurnsInWins { BigNumber(value: String(format: "%.1f", wins), label: String(localized: "Turns in wins")) }
                if let losses = insights.averageTurnsInLosses {
                    BigNumber(value: String(format: "%.1f", losses), label: String(localized: "Turns in losses"))
                }
            }
            if let best = insights.bestDeck {
                ProfileRecordLine(title: String(localized: "Best deck: \(best.id)"), line: best) {
                    ProfileRoundArt { ArenaArt(name: record.stats.decks.first { $0.label == best.id }?.detail ?? "", focus: 0.15) }
                }
                .padding(.top, 6)
            }
        }
    }

    private func records(_ insights: ProfileInsights) -> some View {
        part(String(localized: "Records"), "profile.records") {
            ForEach(insights.modes) { line in
                ProfileRecordLine(title: Self.modeName(line.id), line: line) { ProfileRoundArt { ArenaFocusedArt(art: Self.modeArt(line.id)) } }
            }
            if !insights.tiers.isEmpty {
                Text(String(localized: "Ranked by tier")).font(ArenaMenuStyle.title(17)).foregroundStyle(ArenaMenuStyle.text)
                    .padding(.top, 8).accessibilityAddTraits(.isHeader)
                ForEach(insights.tiers) { line in
                    let tier = RankTier.allCases.first { String(describing: $0) == line.id } ?? .bronze
                    ProfileRecordLine(title: tier.name, line: line) { RankEmblem(tier: tier, size: 40) }
                }
            }
        }
    }

    /// The picture on that way's card in Play.
    private static func modeArt(_ mode: String) -> ArenaHomeArt {
        (mode == "ranked" ? ArenaPlayMode.ranked : mode == "quick" ? .quick : .custom).art
    }

    static func modeName(_ mode: String) -> String {
        switch mode {
        case "ranked": return String(localized: "Ranked")
        case "quick": return String(localized: "Quick Match")
        default: return String(localized: "Casual")
        }
    }

    private func weeksPart(_ summary: ProfileSummary) -> some View {
        part(String(localized: "Games over time"), "profile.weeksPart", trailing: String(localized: "last 8 weeks")) {
            if summary.weeks.allSatisfy({ $0.games == 0 }) {
                ProfileEmptyNote(text: String(localized: "Nothing played in the last eight weeks."))
            } else {
                WeeklyBars(weeks: summary.weeks)
            }
        }
    }

    // MARK: Trophies

    private var trophies: some View {
        part(String(localized: "Trophies"), "profile.achievements",
             trailing: "\(unlocked.count + earnedServerTrophies)/\(Achievement.allCases.count + account.trophies.count)") {
            TrophyShelf(unlocked: unlocked, server: account.trophies)
        }
    }

    // MARK: Games

    private func gamesPart(_ scoped: [MatchRecord]) -> some View {
        let visible = scoped.filter { resultFilter.includes($0.outcome) }
        return part(String(localized: "Recent games"), "profile.history", trailing: String(localized: "\(visible.count) shown")) {
            ProfileFilterRow {
                ForEach(ResultFilter.allCases) { filter in
                    ProfileChip(title: filter.title, selected: resultFilter == filter, identifier: "profile.filter.result.\(filter.rawValue)") {
                        resultFilter = filter; showAllGames = false
                    }
                }
            }
            .padding(.vertical, -6)
            if record.matches.isEmpty {
                ProfileEmptyNote(text: String(localized: "Your games show here after you play."))
            } else if visible.isEmpty {
                ProfileEmptyNote(text: String(localized: "No games match these filters."))
            }
            VStack(spacing: 0) { ForEach(visible.prefix(showAllGames ? 40 : 6)) { match in gameCard(match) } }
            if visible.count > 6 {
                Button(showAllGames ? String(localized: "Show fewer") : String(localized: "Show more")) {
                    withAnimation { showAllGames.toggle() }
                }
                .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                .accessibilityIdentifier("profile.games.more")
            }
        }
    }

    @ViewBuilder
    private func gameCard(_ match: MatchRecord) -> some View {
        let recorded = match.engineMatchID.flatMap { details.byMatch[$0] }
        ProfileGameCard(game: ProfileGame(match),
                        identifier: recorded.map { "deckHistory.match.\($0.id.uuidString).expand" } ?? "profile.game.\(match.id.uuidString)",
                        openPlayer: nil,
                        onOpenDetail: recorded.map { game in { openDashboard(game) } })
    }

    private func openDashboard(_ game: DeckStudioRecordedGame) {
        review = ProfileDashboardRequest(game: game)
        guard metadata == nil else { return }
        Task {
            let loaded = await Task.detached(priority: .userInitiated) { try? NativeDeckMetadataCatalogue.bundled() }.value
            metadata = loaded
        }
    }
}
