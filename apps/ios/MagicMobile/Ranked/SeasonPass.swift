import SwiftUI

/// The free season pass (Caleb, 2026-12-01: "a reason to come back"; 2026-12-03: "make sure the XP actually gains
/// something"). Every game you finish this season earns XP: 2 for a win, 1 otherwise, and twice that on a Saturday or Sunday
/// while the server's `doubleWeekends` switch is on (on unless named off). Seven cosmetic rewards, each yours for good once
/// reached: 10 XP the season's sleeve on your library; 20 the Volcano table; 25 a gilded foil on your commander; 35 the
/// Utopia table; 50 every table; 75 the living sleeve (its light moves); 100 the gilded deck (gold on every card you play)
/// and the season's trophy (the server's `pass_xp` award rule). Tables you own are yours to pick in Quick Match and Ranked.
/// Web: seasonPass.ts (the same numbers and reward ids).
enum SeasonPass {
    enum Reward: String, CaseIterable { case sleeve, tableVolcano, gilded, tableUtopia, tables, livingSleeve, gildedDeck }
    static let rewards: [(at: Int, reward: Reward, title: String)] = [
        (10, .sleeve, String(localized: "Season Sleeve")),
        (20, .tableVolcano, String(localized: "Volcano Table")),
        (25, .gilded, String(localized: "Gilded Foil")),
        (35, .tableUtopia, String(localized: "Utopia Table")),
        (50, .tables, String(localized: "Every Table")),
        (75, .livingSleeve, String(localized: "Living Sleeve")),
        (100, .gildedDeck, String(localized: "Gilded Deck")),
    ]
    static let length = 100
    /// How far from the last reward to the next, 0 to 1; 1 once every reward is yours.
    static func share(_ points: Int) -> Double {
        guard let next = rewards.firstIndex(where: { points < $0.at }) else { return 1 }
        let from = next == 0 ? 0 : rewards[next - 1].at
        return Double(points - from) / Double(rewards[next].at - from)
    }
    /// The tables single rewards give (ArenaTableTheme raw values); `tables` gives them all.
    static let rewardTables: [(reward: Reward, table: String)] = [(.tableVolcano, "volcano"), (.tableUtopia, "utopia")]
    /// The house table, which comes with the first table reward.
    static let houseTable = "walnut"

    struct Progress: Equatable {
        let season: String
        let points: Int
        let games: Int
        var wins = 0
        let weekendGames: Int
        var reached: [Reward] { SeasonPass.rewards.filter { points >= $0.at }.map(\.reward) }
    }

    static func isWeekend(_ date: Date, calendar: Calendar = .current) -> Bool { calendar.isDateInWeekend(date) }

    /// One game's XP: 2 for a win, 1 for a loss or draw, doubled on a weekend while double weekends are on.
    static func gameXP(outcome: RankOutcome, date: Date, doubleWeekends: Bool, calendar: Calendar = .current) -> Int {
        (outcome == .win ? 2 : 1) * (doubleWeekends && isWeekend(date, calendar: calendar) ? 2 : 1)
    }

    /// This season's XP from its games, once each by id.
    static func progress(_ matches: [MatchRecord], now: Date = Date(), doubleWeekends: Bool, calendar: Calendar = .current) -> Progress {
        let season = RankLadder.season(for: now)
        var seen = Set<MatchRecord.ID>(), games = 0, wins = 0, weekend = 0, points = 0
        for match in matches where !seen.contains(match.id) && RankLadder.season(for: match.date) == season {
            seen.insert(match.id)
            games += 1
            if match.outcome == .win { wins += 1 }
            if isWeekend(match.date, calendar: calendar) { weekend += 1 }
            points += gameXP(outcome: match.outcome, date: match.date, doubleWeekends: doubleWeekends, calendar: calendar)
        }
        return Progress(season: season, points: points, games: games, wins: wins, weekendGames: weekend)
    }

    /// What one finished game did for the pass (the result shows it, web GameResult PassGain): the XP before it, the XP it
    /// earned, and whether a double weekend doubled it.
    struct Gain: Equatable {
        let before: Int
        let gained: Int
        let doubled: Bool
        var after: Int { before + gained }
        /// The reward this game reached, if any.
        var reached: (reward: Reward, title: String)? {
            SeasonPass.rewards.first { before < $0.at && after >= $0.at }.map { ($0.reward, $0.title) }
        }
        /// The stretch of the track the bar shows: from the reward before the one reached or next, to it.
        var span: (from: Int, to: Int)? {
            let target = reached?.reward ?? SeasonPass.nextReward(after)?.reward
            guard let target, let index = SeasonPass.rewards.firstIndex(where: { $0.reward == target }) else { return nil }
            return (index == 0 ? 0 : SeasonPass.rewards[index - 1].at, SeasonPass.rewards[index].at)
        }
    }

    static func gain(before: Int, outcome: RankOutcome, date: Date, doubleWeekends: Bool, calendar: Calendar = .current) -> Gain {
        Gain(before: before, gained: gameXP(outcome: outcome, date: date, doubleWeekends: doubleWeekends, calendar: calendar),
             doubled: doubleWeekends && isWeekend(date, calendar: calendar))
    }

    /// The XP a reward is reached at.
    static func rewardAt(_ reward: Reward) -> Int { rewards.first { $0.reward == reward }?.at ?? length }

    /// The XP a table unlocks at: its own reward, or every table's (walnut comes with the first table reward).
    static func tableUnlockAt(_ table: String) -> Int {
        if let own = rewardTables.first(where: { $0.table == table }) { return rewardAt(own.reward) }
        return table == houseTable ? rewardTables.map { rewardAt($0.reward) }.min() ?? rewardAt(.tables) : rewardAt(.tables)
    }

    // MARK: Rewards kept on this phone: once reached they stay through later seasons; sleeves are per season.

    static let rewardsKey = "magicmobile.pass.rewards"
    static let sleeveKey = "magicmobile.pass.sleeve"
    static let gildedKey = "magicmobile.pass.gilded"
    static let livingKey = "magicmobile.pass.living"
    static let gildedDeckKey = "magicmobile.pass.gildedDeck"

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

    /// Kept, or just `reached` by this season's progress.
    static func owns(_ reward: Reward, _ progress: Progress?, in defaults: UserDefaults = MagicMobilePreferences.current) -> Bool {
        has(reward, in: defaults) || progress?.reached.contains(reward) == true
    }

    /// The tables you may pick (ArenaTableTheme raw values, in `all`'s order), kept or just reached: every one with "tables",
    /// else those the single rewards gave, with the walnut house table alongside the first. Empty until then: every game
    /// draws its own.
    static func ownedTables(_ all: [String], progress: Progress?, in defaults: UserDefaults = MagicMobilePreferences.current) -> [String] {
        if owns(.tables, progress, in: defaults) { return all }
        var picked = Set(rewardTables.filter { owns($0.reward, progress, in: defaults) }.map(\.table))
        if !picked.isEmpty { picked.insert(houseTable) }
        return all.filter(picked.contains)
    }

    /// The seasons whose sleeve you earned, newest first.
    static func sleeves(in defaults: UserDefaults = MagicMobilePreferences.current) -> [String] {
        kept(defaults).keys.filter { $0.hasPrefix("sleeve:") }.map { String($0.dropFirst(7)) }.sorted(by: >)
    }

    /// The sleeve your library wears (web chosenSleeve): the one chosen in the Collection (a season id), none for "off",
    /// else the newest you earned. A chosen season you no longer hold falls back to the newest.
    static func chosenSleeve(_ earned: [String], choice: String?) -> String? {
        if choice == "off" { return nil }
        if let choice, earned.contains(choice) { return choice }
        return earned.first
    }

    /// The Collection's sleeve choice: a season id, "off", or nothing yet (the newest).
    static func sleeveChoice(in defaults: UserDefaults = MagicMobilePreferences.current) -> String? {
        // Not `string(forKey:)`: it reads the old switch's stored `false` as "0", which would turn the sleeve back on.
        switch defaults.object(forKey: sleeveKey) {
        case let choice as String: return choice
        case let on as Bool: return on ? nil : "off"
        default: return nil
        }
    }
    static func setSleeveChoice(_ choice: String, in defaults: UserDefaults = MagicMobilePreferences.current) {
        defaults.set(choice, forKey: sleeveKey)
    }

    /// The deck the game on the table was started with (set as a game begins), for its own sleeve (DeckLooks).
    static var playingDeckID: String?

    /// The sleeve your library shows in this game: the playing deck's own, else the Collection's.
    static func shownSleeve(in defaults: UserDefaults = MagicMobilePreferences.current) -> String? {
        DeckLooks(defaults: defaults).sleeve(deckID: playingDeckID, earned: sleeves(in: defaults), collectionChoice: sleeveChoice(in: defaults))
    }
    /// Whether your commander wears the gilded foil: earned, and not switched back to the rainbow in the Collection.
    static func gilded(in defaults: UserDefaults = MagicMobilePreferences.current) -> Bool {
        has(.gilded, in: defaults) && defaults.object(forKey: gildedKey) as? Bool != false
    }
    /// The living sleeve (75 XP): earned, and not switched back to still.
    static func living(in defaults: UserDefaults = MagicMobilePreferences.current) -> Bool {
        has(.livingSleeve, in: defaults) && defaults.object(forKey: livingKey) as? Bool != false
    }
    /// The gilded deck (100 XP): a still gold edge on every card of yours; earned and not switched off.
    static func gildedDeck(in defaults: UserDefaults = MagicMobilePreferences.current) -> Bool {
        has(.gildedDeck, in: defaults) && defaults.object(forKey: gildedDeckKey) as? Bool != false
    }

    /// Where a prize stands on the track (0…1): evenly apart, a column each (web prizeSpot).
    static func prizeSpot(_ index: Int) -> Double { (Double(index) + 0.5) / Double(rewards.count) }

    /// The track's fill for your XP (0…1): the XP between two prizes fills the gap between them; past the last, the whole
    /// track (web trackFill).
    static func trackFill(_ points: Int) -> Double {
        var from = 0, at = 0.0
        for (index, step) in rewards.enumerated() {
            if points < step.at { return at + Double(max(0, points) - from) / Double(step.at - from) * (prizeSpot(index) - at) }
            from = step.at
            at = prizeSpot(index)
        }
        return 1
    }

    /// Which reward comes next and how much XP is left to it; nil once the pass is complete.
    static func nextReward(_ points: Int) -> (reward: Reward, title: String, left: Int)? {
        rewards.first { points < $0.at }.map { ($0.reward, $0.title, $0.at - points) }
    }
    static func title(_ reward: Reward) -> String { rewards.first { $0.reward == reward }?.title ?? "" }

    /// A season's sleeve look by its quarter, so each season's is its own (web sleevePalette): the trim, its glow and
    /// the cloth's two shades.
    struct Palette { let edge: Color; let glow: Color; let deep: Color; let mid: Color; let name: String }
    static func palette(_ season: String) -> Palette {
        let month = Int(season.split(separator: "-").last ?? "1") ?? 1
        switch ((month + 1) % 12) / 3 {
        case 0: return Palette(edge: Color(hex: 0xE8B955), glow: Color(red: 1, green: 0.72, blue: 0.30), deep: Color(hex: 0x2A080C), mid: Color(hex: 0x7A1A20), name: "Hearthfire")
        case 1: return Palette(edge: Color(hex: 0x9FE3C4), glow: Color(red: 0.44, green: 0.76, blue: 0.63), deep: Color(hex: 0x04201A), mid: Color(hex: 0x0F5A45), name: "Verdant")
        case 2: return Palette(edge: Color(hex: 0xFFC07A), glow: Color(red: 1, green: 0.47, blue: 0.35), deep: Color(hex: 0x2E0E04), mid: Color(hex: 0xA33A12), name: "Emberfall")
        default: return Palette(edge: Color(hex: 0xB9C3FF), glow: Color(red: 0.55, green: 0.59, blue: 1), deep: Color(hex: 0x090C2C), mid: Color(hex: 0x2C3890), name: "Starfall")
        }
    }
    /// The sleeve's colours: edge and glow.
    static func sleeveColours(_ season: String) -> (edge: Color, glow: Color) {
        let palette = palette(season)
        return (palette.edge, palette.glow)
    }
    /// A season's sleeve by name: its look and its years ("Hearthfire 2026–27", "Verdant 2027").
    static func sleeveName(_ season: String) -> String {
        let parts = season.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return String(localized: "Season Sleeve") }
        let (year, month) = (parts[0], parts[1])
        let endYear = month + 2 > 12 ? year + 1 : year
        return "\(palette(season).name) " + (endYear == year ? "\(year)" : "\(year)–\(String(String(endYear).suffix(2)))")
    }
}

/// A deck's own look (Caleb, 2026-12-02: "edit your sleeve and mat in the deck tab"): its sleeve (a season id, or "off")
/// and its table, each falling back to your Collection's choice when unset. Kept on this phone by deck selection id.
/// Web: DeckLooks in seasonPass.ts.
struct DeckLooks {
    static let key = "magicmobile.pass.deckLooks"
    struct Look: Equatable { var sleeve: String?; var table: String? }
    var defaults: UserDefaults = MagicMobilePreferences.current

    private func all() -> [String: [String: String]] { defaults.dictionary(forKey: Self.key) as? [String: [String: String]] ?? [:] }

    func get(_ deckID: String) -> Look {
        let stored = all()[deckID] ?? [:]
        return Look(sleeve: stored["sleeve"], table: stored["table"])
    }
    /// Sets or clears one part of a deck's look.
    func set(_ deckID: String, sleeve: String?? = .none, table: String?? = .none) {
        var everything = all()
        var look = everything[deckID] ?? [:]
        if case .some(let value) = sleeve { look["sleeve"] = value }
        if case .some(let value) = table { look["table"] = value }
        if look.isEmpty { everything[deckID] = nil } else { everything[deckID] = look }
        defaults.set(everything, forKey: Self.key)
    }
    /// The sleeve a game with this deck wears: the deck's own when it still holds, else your Collection's.
    func sleeve(deckID: String?, earned: [String], collectionChoice: String?) -> String? {
        guard let deckID, let own = get(deckID).sleeve else { return SeasonPass.chosenSleeve(earned, choice: collectionChoice) }
        return SeasonPass.chosenSleeve(earned, choice: own == "off" || earned.contains(own) ? own : collectionChoice)
    }
}

extension Color {
    /// A colour from a 0xRRGGBB literal, for palettes shared with the web's CSS.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}
