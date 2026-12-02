import SwiftUI

/// The free season pass (Caleb, 2026-12-01: "a reason to come back"): every game you finish this season moves it on,
/// games on a Saturday or Sunday twice while the server's `doubleWeekends` switch is on (on unless named off). Three
/// cosmetic rewards, each yours for good once reached: 10 games, the season's sleeve on your library; 25, a gilded foil
/// on your commander; 50, choosing your table in Quick Match and Ranked. Web: seasonPass.ts (the same numbers);
/// Android: SeasonPass.kt.
enum SeasonPass {
    enum Reward: String, CaseIterable { case sleeve, gilded, tables }
    static let rewards: [(at: Int, reward: Reward, title: String)] = [
        (10, .sleeve, String(localized: "Season Sleeve")),
        (25, .gilded, String(localized: "Gilded Foil")),
        (50, .tables, String(localized: "Choose Your Table")),
    ]
    static let length = 50

    struct Progress: Equatable {
        let season: String
        let points: Int
        let games: Int
        let weekendGames: Int
        var reached: [Reward] { SeasonPass.rewards.filter { points >= $0.at }.map(\.reward) }
    }

    static func isWeekend(_ date: Date, calendar: Calendar = .current) -> Bool { calendar.isDateInWeekend(date) }

    /// This season's games, once each by id, weekend games twice when `doubleWeekends`.
    static func progress(_ matches: [MatchRecord], now: Date = Date(), doubleWeekends: Bool, calendar: Calendar = .current) -> Progress {
        let season = RankLadder.season(for: now)
        var seen = Set<MatchRecord.ID>(), games = 0, weekend = 0
        for match in matches where !seen.contains(match.id) && RankLadder.season(for: match.date) == season {
            seen.insert(match.id)
            games += 1
            if isWeekend(match.date, calendar: calendar) { weekend += 1 }
        }
        return Progress(season: season, points: games + (doubleWeekends ? weekend : 0), games: games, weekendGames: weekend)
    }

    // MARK: Rewards kept on this phone: once reached they stay through later seasons; sleeves are per season.

    static let rewardsKey = "magicmobile.pass.rewards"
    static let sleeveKey = "magicmobile.pass.sleeve"
    static let gildedKey = "magicmobile.pass.gilded"

    private static func kept(_ defaults: UserDefaults) -> [String: String] {
        defaults.dictionary(forKey: rewardsKey) as? [String: String] ?? [:]
    }

    /// Remembers what `progress` reached; true when something new was earned.
    @discardableResult
    static func keep(_ progress: Progress, in defaults: UserDefaults = MagicMobilePreferences.current) -> Bool {
        var stored = kept(defaults)
        var added = false
        for reward in progress.reached {
            let id = reward == .sleeve ? "sleeve:\(progress.season)" : reward.rawValue
            if stored[id] == nil { stored[id] = progress.season; added = true }
        }
        if added { defaults.set(stored, forKey: rewardsKey) }
        return added
    }

    static func has(_ reward: Reward, in defaults: UserDefaults = MagicMobilePreferences.current) -> Bool {
        reward == .sleeve ? !sleeves(in: defaults).isEmpty : kept(defaults)[reward.rawValue] != nil
    }

    /// The seasons whose sleeve you earned, newest first.
    static func sleeves(in defaults: UserDefaults = MagicMobilePreferences.current) -> [String] {
        kept(defaults).keys.filter { $0.hasPrefix("sleeve:") }.map { String($0.dropFirst(7)) }.sorted(by: >)
    }

    /// The sleeve you show (the newest, unless switched off in Options) and whether your commander is gilded.
    static func shownSleeve(in defaults: UserDefaults = MagicMobilePreferences.current) -> String? {
        defaults.object(forKey: sleeveKey) as? Bool == false ? nil : sleeves(in: defaults).first
    }
    static func gilded(in defaults: UserDefaults = MagicMobilePreferences.current) -> Bool {
        has(.gilded, in: defaults) && defaults.object(forKey: gildedKey) as? Bool != false
    }

    /// The sleeve's colours by the season's quarter, so each season's looks its own: edge and glow.
    static func sleeveColours(_ season: String) -> (edge: Color, glow: Color) {
        let month = Int(season.split(separator: "-").last ?? "1") ?? 1
        switch ((month + 1) % 12) / 3 {
        case 0: return (Color(red: 0.85, green: 0.64, blue: 0.25), Color(red: 1, green: 0.72, blue: 0.3))
        case 1: return (Color(red: 0.44, green: 0.76, blue: 0.63), Color(red: 0.44, green: 0.76, blue: 0.63))
        case 2: return (Color(red: 0.88, green: 0.4, blue: 0.31), Color(red: 1, green: 0.47, blue: 0.35))
        default: return (Color(red: 0.5, green: 0.55, blue: 0.88), Color(red: 0.55, green: 0.59, blue: 1))
        }
    }
}

/// The pass on the Ranked hall: a gold bar on a dark rail with its three rewards on it as diamonds over their names
/// (web RankedPage SeasonPass).
struct SeasonPassCard: View {
    let progress: SeasonPass.Progress
    let doubleWeekends: Bool

    var body: some View {
        let shown = min(progress.points, SeasonPass.length)
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                ArenaCaps(text: String(localized: "Season pass"))
                Spacer(minLength: 4)
                if doubleWeekends && SeasonPass.isWeekend(Date()) {
                    Text(String(localized: "Double progress weekend"))
                        .font(ArenaMenuStyle.font(11, .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(LinearGradient(colors: [Color(red: 1, green: 0.7, blue: 0.29), Color(red: 0.88, green: 0.38, blue: 0.11)],
                                                   startPoint: .top, endPoint: .bottom), in: Capsule())
                }
                (Text("\(shown)").font(.system(size: 18, weight: .bold, design: .serif)).foregroundColor(ArenaMenuStyle.text)
                 + Text(" / \(SeasonPass.length) " + String(localized: "games")).font(ArenaMenuStyle.font(12, .medium)).foregroundColor(ArenaMenuStyle.text.opacity(0.66)))
            }
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08)).frame(height: 8)
                    Capsule().fill(LinearGradient(colors: [Color(red: 0.73, green: 0.48, blue: 0.12), Color(red: 0.96, green: 0.77, blue: 0.36),
                                                           Color(red: 1, green: 0.91, blue: 0.65)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: width * CGFloat(shown) / CGFloat(SeasonPass.length), height: 8)
                        .shadow(color: Color(red: 0.98, green: 0.84, blue: 0.52).opacity(0.55), radius: 5)
                    ForEach(SeasonPass.rewards, id: \.at) { step in
                        let reached = progress.points >= step.at
                        VStack(spacing: 6) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 4).fill(reached ? AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.56),
                                    Color(red: 0.85, green: 0.64, blue: 0.25)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color(red: 0.11, green: 0.1, blue: 0.12)))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(red: 0.98, green: 0.84, blue: 0.52).opacity(reached ? 1 : 0.4), lineWidth: 1.5))
                                    .frame(width: 22, height: 22).rotationEffect(.degrees(45))
                                Text(reached ? "✓" : "\(step.at)").font(ArenaMenuStyle.font(10, .heavy))
                                    .foregroundStyle(reached ? Color(red: 0.16, green: 0.09, blue: 0) : ArenaMenuStyle.text.opacity(0.66))
                            }
                            Text(step.title).font(ArenaMenuStyle.font(11, .semibold)).lineLimit(1).fixedSize()
                                .foregroundStyle(reached ? ArenaMenuStyle.gold : ArenaMenuStyle.text.opacity(0.66))
                        }
                        .position(x: min(width - 30, width * CGFloat(step.at) / CGFloat(SeasonPass.length)), y: 14)
                    }
                }
            }
            .frame(height: 44)
        }
        .padding(.top, 2)
        .arenaCard(padding: 14, cornerRadius: 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Season pass, \(shown) of \(SeasonPass.length) games"))
        .accessibilityIdentifier("ranked.hall.pass")
    }
}
