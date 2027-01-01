import SwiftUI

/// The pictures of a profile, drawn straight on the page in the menus' gold (docs/ARENA_STYLE.md, "No boxes in the menus").
/// Your own profile and other players' share the charts; Android draws the same set (ProfileVisuals.kt).
enum ProfilePalette {
    static var win: Color { ArenaMenuStyle.win }
    static let winDeep = Color(red: 0.93, green: 0.50, blue: 0.22)
    static var loss: Color { ArenaMenuStyle.loss }
    static var draw: Color { ArenaMenuStyle.veil(0.3) }

    static func mana(_ symbol: String) -> Color {
        switch symbol {
        case "W": return Color(red: 0.97, green: 0.92, blue: 0.74)
        case "U": return Color(red: 0.30, green: 0.55, blue: 0.90)
        case "B": return Color(red: 0.46, green: 0.36, blue: 0.52)
        case "R": return Color(red: 0.89, green: 0.30, blue: 0.22)
        case "G": return Color(red: 0.32, green: 0.68, blue: 0.36)
        default: return Color(white: 0.6)
        }
    }
}

/// A section's title, and a count beside it when there is one.
struct ProfileSectionTitle: View {
    let text: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(ArenaMenuStyle.title(21))
                .foregroundStyle(ArenaMenuStyle.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 6)
            if let trailing {
                Text(trailing).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
            }
        }
    }
}

/// A filter as a word, the chosen one white over a short ember line, as on every menu page.
struct ProfileChip: View {
    let title: String
    var detail: String?
    let selected: Bool
    var identifier: String?
    let action: () -> Void

    var body: some View {
        Button { GameAudio.shared.play(.uiTap); action() } label: {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if LookSkin.look == .today { Text(title).font(ArenaMenuStyle.font(15, .semibold)) } else { LookWord(title: title, on: selected, size: 16) }
                if let detail { Text(detail).font(ArenaMenuStyle.font(13, .medium)).monospacedDigit().opacity(0.8) }
            }
            .foregroundStyle(selected ? ArenaMenuStyle.bright : ArenaMenuStyle.dim)
            .lineLimit(1).fixedSize()
            .padding(.bottom, 5)
            .overlay(alignment: .bottom) { if LookSkin.look == .today { Capsule().fill(selected ? ArenaMenuStyle.emberWord : .clear).frame(height: 2.5) } }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(detail.map { "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(identifier ?? title)
    }
}

/// A row of filters running to the page's edges.
struct ProfileFilterRow<Words: View>: View {
    @ViewBuilder let words: Words

    var body: some View {
        ScrollView(.horizontal) { HStack(spacing: 20) { words }.padding(.horizontal, 16) }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .padding(.horizontal, -16)
    }
}

// MARK: The record

/// How much is won, large, over a bar of wins, draws and losses, then three numbers. The public profile draws the same.
struct ProfileRecordFigure: View {
    let summary: ProfileSummary

    private var percent: Int { Int((summary.winRate * 100).rounded()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(percent)%").font(ArenaMenuStyle.title(42)).monospacedDigit().foregroundStyle(ArenaMenuStyle.text)
                    Text(String(localized: "Won")).font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                    Spacer(minLength: 0)
                }
                bar
                Text(split).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Win rate \(percent) percent: \(summary.wins) wins, \(summary.losses) losses, \(summary.draws) draws"))
            .accessibilityIdentifier("profile.winRate")
            HStack(alignment: .top, spacing: 12) {
                BigNumber(value: summary.averageTurns.map { String(format: "%.1f", $0) } ?? "–", label: String(localized: "Avg. turns"))
                streak(summary.currentStreak, String(localized: "Streak"))
                streak(summary.bestStreak, String(localized: "Best"))
            }
        }
    }

    private var split: String {
        var words = [String(localized: "\(summary.wins) wins"), String(localized: "\(summary.losses) losses")]
        if summary.draws > 0 { words.append(String(localized: "\(summary.draws) draws")) }
        return words.joined(separator: " · ")
    }

    private var bar: some View {
        GeometryReader { proxy in
            let room = proxy.size.width / CGFloat(max(1, summary.games))
            HStack(spacing: 0) {
                Rectangle().fill(ProfilePalette.win).frame(width: room * CGFloat(summary.wins))
                Rectangle().fill(ProfilePalette.draw).frame(width: room * CGFloat(summary.draws))
                Rectangle().fill(ProfilePalette.loss)
            }
        }
        .frame(height: 7).clipShape(Capsule())
    }

    private func streak(_ value: Int, _ title: String) -> some View {
        BigNumber(value: "\(value)", label: title)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "\(title): \(value) wins in a row"))
    }
}

/// The last ten results, newest first, as letters: a win in gold, a loss in rose, a draw quiet.
struct FormStrip: View {
    let results: [RankOutcome]

    var body: some View {
        HStack(spacing: 11) {
            ForEach(Array(results.enumerated()), id: \.offset) { _, result in
                Text(result == .win ? "W" : result == .loss ? "L" : "D").font(ArenaMenuStyle.title(17))
                    .foregroundStyle(result == .win ? ProfilePalette.win : result == .loss ? ProfilePalette.loss : ArenaMenuStyle.dim)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Last \(results.count) games: \(results.filter { $0 == .win }.count) wins, \(results.filter { $0 == .loss }.count) losses"))
    }
}

/// One line of a record: what (a mode, a tier, a commander) beside its picture, the record, and the share won as a plain bar.
struct ProfileRecordLine<Leading: View>: View {
    let title: String
    let line: ProfileInsights.Line
    @ViewBuilder var leading: Leading

    var body: some View {
        HStack(spacing: 14) {
            leading.frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(ArenaMenuStyle.font(16, .medium)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 8)
                    Text("\(line.wins)–\(line.losses)").font(ArenaMenuStyle.title(17)).monospacedDigit().foregroundStyle(ArenaMenuStyle.text)
                }
                PlainBar(share: line.winRate)
            }
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(title): \(line.wins) wins, \(line.losses) losses"))
    }
}

/// A commander's or a way to play's picture, round, beside a line about it.
struct ProfileRoundArt<Picture: View>: View {
    var size: CGFloat = 44
    @ViewBuilder let picture: Picture

    var body: some View { picture.frame(width: size, height: size).clipShape(Circle()).accessibilityHidden(true) }
}

// MARK: Games over time

/// The last eight weeks as bars standing on the page: the games won in gold at the foot, the rest pale above.
struct WeeklyBars: View {
    let weeks: [ProfileSummary.Week]
    var barHeight: CGFloat = 104

    private static let utc = TimeZone(identifier: "UTC") ?? .gmt

    var body: some View {
        let peak = CGFloat(max(3, weeks.map(\.games).max() ?? 0))
        HStack(alignment: .bottom, spacing: 8) { ForEach(weeks) { week in column(week, unit: barHeight / peak) } }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("profile.weeks")
    }

    private func column(_ week: ProfileSummary.Week, unit: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(week.games == 0 ? " " : "\(week.games)").font(ArenaMenuStyle.title(15)).monospacedDigit().foregroundStyle(ArenaMenuStyle.text)
                .padding(.bottom, 5)
            VStack(spacing: 0) {
                Rectangle().fill(ArenaMenuStyle.veil(0.22)).frame(height: CGFloat(week.games - week.wins) * unit)
                Rectangle().fill(ProfilePalette.win).frame(height: CGFloat(week.wins) * unit)
            }
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5, style: .continuous))
            Rectangle().fill(ArenaMenuStyle.veil(0.14)).frame(height: 1).padding(.horizontal, -4).padding(.bottom, 7)
            Text(week.start.formatted(Date.FormatStyle(timeZone: Self.utc).month(.abbreviated).day()))
                .font(ArenaMenuStyle.small(11, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Week of \(week.start.formatted(Date.FormatStyle(timeZone: Self.utc).month(.wide).day())): \(week.games) games, \(week.wins) wins"))
    }
}

// MARK: Rank history

/// Rank over time: the standing after each ranked game, a gold line across the ladder's tiers.
struct RankHistoryChart: View {
    let points: [ProfileSummary.RankPoint]
    var height: CGFloat = 150

    private var tiers: [(tier: RankTier, low: Int)] {
        RankTier.allCases.map { ($0, $0.rawValue * RankPosition.divisions * RankPosition.pipsPerDivision) }
    }

    var body: some View {
        VStack(spacing: 6) {
            Canvas { context, size in draw(&context, size) }
                .frame(height: height)
            if let first = points.first, let last = points.last, points.count > 1 {
                HStack {
                    Text(first.date.formatted(date: .abbreviated, time: .omitted))
                    Spacer()
                    Text(last.date.formatted(date: .abbreviated, time: .omitted))
                }
                .font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summaryText)
        .accessibilityIdentifier("profile.rankHistory")
    }

    private var summaryText: String {
        guard let first = points.first, let last = points.last else { return String(localized: "Rank history: no ranked games yet") }
        if points.count == 1 { return String(localized: "Rank history: \(last.position.title) after one ranked game") }
        return String(localized: "Rank history: from \(first.position.title) to \(last.position.title) over \(points.count) ranked games")
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        guard !points.isEmpty else { return }
        let values = points.map(\.points)
        let low = max(0, (values.min() ?? 0) - 3)
        let high = max(low + 10, (values.max() ?? 0) + 3)
        // The tiers' names stand in a column of their own, so the line and its dots never cross them.
        let left: CGFloat = 70, right: CGFloat = 10, top: CGFloat = 16, bottom: CGFloat = 6
        let width = size.width - left - right, plot = size.height - top - bottom
        func y(_ value: Int) -> CGFloat { top + (1 - CGFloat(value - low) / CGFloat(high - low)) * plot }
        func x(_ index: Int) -> CGFloat { points.count == 1 ? left + width / 2 : left + CGFloat(index) / CGFloat(points.count - 1) * width }

        // A line where each tier in view starts, with its name standing on it; the lowest tier stands on the chart's foot.
        for entry in tiers where entry.low < high && entry.low + (entry.tier == .mythic ? high : 16) > low {
            let foot = y(max(low, entry.low))
            var rule = Path(); rule.move(to: CGPoint(x: 0, y: foot)); rule.addLine(to: CGPoint(x: size.width, y: foot))
            context.stroke(rule, with: .color(ArenaMenuStyle.veil(0.1)), lineWidth: 1)
            context.draw(Text(entry.tier.name).font(ArenaMenuStyle.font(LookSkin.look == .today ? 12 : 14, .semibold)).foregroundStyle(LookSkin.current.light ? ArenaMenuStyle.text : entry.tier.tint.opacity(0.9)),
                         at: CGPoint(x: 0, y: foot - 9), anchor: .leading)
        }
        var area = Path(), line = Path()
        for (index, value) in values.enumerated() {
            let point = CGPoint(x: x(index), y: y(value))
            if index == 0 { line.move(to: point); area.move(to: CGPoint(x: point.x, y: top + plot)); area.addLine(to: point) }
            else { line.addLine(to: point); area.addLine(to: point) }
        }
        area.addLine(to: CGPoint(x: x(values.count - 1), y: top + plot)); area.closeSubpath()
        let own = LookSkin.look != .today, deep = own ? ArenaMenuStyle.gold : ProfilePalette.winDeep
        context.fill(area, with: .linearGradient(Gradient(colors: [deep.opacity(0.38), .clear]),
                                                 startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + plot)))
        context.stroke(line, with: .linearGradient(Gradient(colors: [own ? deep : Color(red: 1, green: 0.88, blue: 0.56), deep]),
                                                   startPoint: CGPoint(x: left, y: 0), endPoint: CGPoint(x: left + width, y: 0)),
                       style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        for (index, value) in values.enumerated().dropLast() {
            let dot = Path(ellipseIn: CGRect(x: x(index) - 2.5, y: y(value) - 2.5, width: 5, height: 5))
            context.fill(dot, with: .color(own ? deep : Color(red: 1, green: 0.9, blue: 0.62)))
        }
        if let last = values.last, let tier = points.last?.position.tier {
            let center = CGPoint(x: x(values.count - 1), y: y(last))
            var glow = context
            glow.addFilter(.shadow(color: tier.tint, radius: 7))
            glow.fill(Path(ellipseIn: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12)), with: .color(tier.tint))
            context.stroke(Path(ellipseIn: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12)), with: .color(ArenaMenuStyle.bright.opacity(0.85)), lineWidth: 1.5)
        }
    }
}

// MARK: Colors

/// The games played with each colour, a line and a bar each, as the deck page counts its mana.
struct ProfileColorShares: View {
    let shares: [ProfileSummary.Share]

    var body: some View {
        let most = shares.map(\.games).max() ?? 1
        VStack(spacing: 10) {
            ForEach(shares) { share in
                ShareRow(label: PlayerStats.colorName(share.id), count: share.games, most: most, color: ProfilePalette.mana(share.id)) {
                    ManaSymbolView(symbol: share.id, size: 20)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "\(PlayerStats.colorName(share.id)): \(share.games) games, \(share.wins) wins"))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile.colors")
    }
}

// MARK: Commanders

/// The most played commanders as pictures, each with its name and how often it was played and won on the art.
struct CommanderTiles: View {
    let shares: [ProfileSummary.Share]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
            ForEach(shares) { share in tile(share) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile.commanders")
    }

    private func tile(_ share: ProfileSummary.Share) -> some View {
        ZStack(alignment: .bottomLeading) {
            ArenaArt(name: share.id, focus: 0.2)
            LinearGradient(stops: [.init(color: .clear, location: 0.25), .init(color: ArenaMenuStyle.captionShade, location: 0.95)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 1) {
                Text(share.id).font(ArenaMenuStyle.title(16)).foregroundStyle(ArenaMenuStyle.caption).lineLimit(2).minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                Text(String(localized: "\(share.games) games · \(Int((share.winRate * 100).rounded()))% won"))
                    .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(LookSkin.current.light ? ArenaMenuStyle.caption.opacity(0.88) : ArenaMenuStyle.gold).lineLimit(1).minimumScaleFactor(0.8)
            }
            .shadow(color: LookSkin.current.light ? .black.opacity(0.6) : ArenaMenuStyle.shade, radius: 3).padding(10)
        }
        .frame(height: 124)
        .clipShape(LookPicture(radius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(share.id): \(share.games) games, \(share.wins) won"))
    }
}

// MARK: Trophies

/// The trophies as coins on the page: earned ones shine, the rest wait in the dark. A tap on one says what it is for, under
/// its own row.
struct TrophyShelf: View {
    let unlocked: Set<Achievement>
    /// Trophies from the server, after the built-in ones (mm_trophies).
    var server: [Award] = []
    @State private var chosen: String?
    @Environment(\.verticalSizeClass) private var verticalSize
    /// The coins' small copies are sharp up to this size (BadgeImages).
    private static let coin: CGFloat = 64

    private enum Item: Identifiable {
        case local(Achievement)
        case server(Award)
        var id: String {
            switch self {
            case .local(let achievement): achievement.rawValue
            case .server(let award): award.id
            }
        }
        var name: String {
            switch self {
            case .local(let achievement): achievement.title
            case .server(let award): award.name
            }
        }
        var detail: String {
            switch self {
            case .local(let achievement): achievement.detail
            case .server(let award): award.detail
            }
        }
    }

    private var items: [Item] { Achievement.allCases.map(Item.local) + server.map(Item.server) }

    var body: some View {
        let columns = verticalSize == .compact ? 6 : 4
        VStack(alignment: .leading, spacing: 20) {
            ForEach(Array(items.chunked(into: columns).enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(row) { item in coin(item) }
                        ForEach(0..<(columns - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                    if let item = row.first(where: { $0.id == chosen }) { note(item) }
                }
            }
        }
    }

    private func note(_ item: Item) -> some View {
        Text("\(item.name): \(item.detail)").font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.gold)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("profile.trophyNote")
            .transition(.opacity)
    }

    private func isEarned(_ item: Item) -> Bool {
        switch item {
        case .local(let achievement): unlocked.contains(achievement)
        case .server(let award): award.awardedAt != nil
        }
    }

    private func coin(_ item: Item) -> some View {
        let earned = isEarned(item)
        return Button {
            GameAudio.shared.play(.uiTap)
            withAnimation(.easeOut(duration: 0.18)) { chosen = chosen == item.id ? nil : item.id }
        } label: {
            VStack(spacing: 7) {
                face(item, earned: earned).frame(width: Self.coin, height: Self.coin)
                Text(item.name).font(ArenaMenuStyle.font(13, .medium)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8).foregroundStyle(chosen == item.id ? ArenaMenuStyle.gold : earned ? ArenaMenuStyle.text : ArenaMenuStyle.dim)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.name). \(item.detail)")
        .accessibilityValue(earned ? String(localized: "Earned") : String(localized: "Locked"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("profile.trophy.\(item.id)")
    }

    @ViewBuilder private func face(_ item: Item, earned: Bool) -> some View {
        switch item {
        case .local(let achievement): BadgeImage(url: achievement.artURL, earned: earned) { drawnCoin(achievement, earned: earned) }
        case .server(let award): AwardMedal(award: award, size: Self.coin).saturation(earned ? 1 : 0).opacity(earned ? 1 : 0.32)
        }
    }

    /// Stands in until the coin's art is on the phone.
    private func drawnCoin(_ achievement: Achievement, earned: Bool) -> some View {
        ZStack {
            Circle().fill(earned ? AnyShapeStyle(ArenaMenuStyle.metal) : AnyShapeStyle(ArenaMenuStyle.veil(0.07)))
                .shadow(color: earned ? ProfilePalette.win.opacity(0.4) : .clear, radius: 6)
            Image(sign: achievement.systemImage).font(.system(size: Self.coin * 0.4, weight: .bold))
                .foregroundStyle(earned ? Color(red: 0.30, green: 0.15, blue: 0.04) : ArenaMenuStyle.veil(0.28))
        }
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}

// MARK: Games

/// One finished game on a row of the page: the commander's art, who it was against, the deck, how it went and what it did to
/// your rank. A tap opens who played what; a game with a detailed record offers its review there (`onOpenDetail`), and on
/// another player's profile an opponent's name opens theirs (`openPlayer`).
struct ProfileGameCard: View {
    let game: ProfileGame
    var identifier: String
    var openPlayer: ((String) -> Void)?
    var onOpenDetail: (() -> Void)?
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                GameAudio.shared.play(.uiTap)
                withAnimation(.easeOut(duration: 0.18)) { expanded.toggle() }
            } label: { summary }
                .buttonStyle(BrandPressStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(label)
                .accessibilityHint(expanded ? String(localized: "Hides the details") : String(localized: "Shows the details"))
                .accessibilityIdentifier(identifier)
            if expanded { details.transition(.opacity) }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(ArenaMenuStyle.veil(0.08)).frame(height: 1) }
    }

    private var summary: some View {
        HStack(spacing: 12) {
            ArenaArt(name: game.commander ?? "", colors: game.colors, focus: 0.15).frame(width: 52, height: 52)
                .clipShape(LookPicture(radius: 11))
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "vs \(opponentText)")).font(ArenaMenuStyle.title(17)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(game.deckName.isEmpty ? (game.commander ?? String(localized: "Deck")) : game.deckName)
                    .font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.text.opacity(0.85)).lineLimit(1)
                Text(facts).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            result
        }
        .frame(minHeight: 80)
        .contentShape(Rectangle())
    }

    /// How it went, and under it what a ranked game did to your rank.
    private var result: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(resultName).font(ArenaMenuStyle.title(17)).foregroundStyle(resultColor)
            if game.rankNote != nil {
                Text(String(localized: "Not ranked")).foregroundStyle(ArenaMenuStyle.dim)
            } else if let delta = game.rankDelta, game.mode == .ranked {
                Text(pips(delta)).foregroundStyle(ArenaMenuStyle.text.opacity(0.85)).monospacedDigit()
                // A crushing loss (the AI kept 30 of its 40 life) costs two pips.
                if delta <= -2, game.outcome == .loss { Text(String(localized: "Crushing loss")).foregroundStyle(ArenaMenuStyle.dim) }
            } else if onOpenDetail != nil {
                Image(sign: "chart.line.uptrend.xyaxis").foregroundStyle(ArenaMenuStyle.gold)
            }
        }
        .font(ArenaMenuStyle.font(13, .semibold)).lineLimit(1).fixedSize()
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(game.opponents.enumerated()), id: \.offset) { _, opponent in opponentRow(opponent) }
            if game.opponents.isEmpty { Text(String(localized: "Opponents weren't recorded for this game.")) }
            Text(moment)
            if let rankLine = game.rankLine { Text(rankLine).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.gold) }
            if let rankNote = game.rankNote { Text(rankNote).font(ArenaMenuStyle.font(14, .medium)) }
            if let onOpenDetail {
                Button(String(localized: "Game review"), sign: "chart.line.uptrend.xyaxis", action: onOpenDetail)
                    .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                    .accessibilityIdentifier(identifier.replacingOccurrences(of: ".expand", with: ".review"))
            }
        }
        .font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 64).padding(.bottom, 14)
    }

    private func opponentRow(_ opponent: ProfileGame.Opponent) -> some View {
        HStack(spacing: 10) {
            if let commander = opponent.commander { ProfileRoundArt(size: 36) { ArenaArt(name: commander, focus: 0.15) } }
            VStack(alignment: .leading, spacing: 0) {
                if let openPlayer, !opponent.isAI, !opponent.hidden {
                    Button { openPlayer(opponent.name) } label: {
                        Text(opponent.name).font(ArenaMenuStyle.title(16)).foregroundStyle(ArenaMenuStyle.gold)
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(BrandPressStyle())
                    .accessibilityHint(String(localized: "Opens their profile"))
                    .accessibilityIdentifier("\(identifier).opponent.\(opponent.name)")
                } else {
                    Text(opponent.isAI ? "\(opponent.name) · \(String(localized: "AI"))" : opponent.name)
                        .font(ArenaMenuStyle.title(16)).foregroundStyle(ArenaMenuStyle.text)
                }
                if let commander = opponent.commander { Text(commander).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 48)
    }

    /// "Ranked · Player · Dec 28 · turn 9".
    private var facts: String {
        [modeText, game.date.formatted(.dateTime.month(.abbreviated).day()), game.turns.map { String(localized: "turn \($0)") }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// When it was, how many turns and how long: the details' line.
    private var moment: String {
        let minutes = game.durationSeconds.flatMap { $0 > 0 ? String(localized: "\(max(1, $0 / 60)) min") : nil }
        return [game.turns.map { String(localized: "\($0) turns") }, minutes, game.date.formatted(date: .complete, time: .shortened)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func pips(_ delta: Int) -> String {
        switch delta {
        case 0: return "±0"
        case 1: return String(localized: "+1 pip")
        case -1: return String(localized: "−1 pip")
        default: return delta > 0 ? String(localized: "+\(delta) pips") : String(localized: "−\(-delta) pips")
        }
    }

    private var label: String {
        let deck = game.deckName.isEmpty ? (game.commander ?? "") : game.deckName
        let delta = game.rankNote.map { ", \($0)" } ?? game.rankDelta.map { $0 == 0 ? "" : ", \($0 > 0 ? "+" : "")\($0) pips" } ?? ""
        return "\(resultName) against \(opponentText), \(deck), \(modeText), \(game.date.formatted(date: .abbreviated, time: .omitted))\(delta)"
    }

    private var opponentText: String {
        let names = game.opponents.map { $0.hidden ? String(localized: "a player") : $0.name }
        return names.count <= 1 ? (names.first ?? String(localized: "Opponent")) : String(localized: "\(names.count) opponents")
    }

    private var modeText: String {
        switch game.mode {
        case .quick: return String(localized: "Quick")
        case .ranked: return game.vsHuman ? String(localized: "Ranked · Player") : String(localized: "Ranked · AI")
        case .casual: return String(localized: "Custom")
        }
    }

    private var resultName: String {
        switch game.outcome { case .win: return String(localized: "Won"); case .loss: return String(localized: "Lost"); case .draw: return String(localized: "Drawn") }
    }

    private var resultColor: Color {
        switch game.outcome { case .win: return ProfilePalette.win; case .loss: return ProfilePalette.loss; case .draw: return ArenaMenuStyle.dim }
    }
}

/// A line where a picture will stand once there is something to show.
struct ProfileEmptyNote: View {
    let text: String

    var body: some View {
        Text(text).font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.dim).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
