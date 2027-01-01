import Foundation

/// Drafted decks live on (Caleb, 2026-12-31): every draft stays on the shelf, and every game its deck finishes earns it one more
/// booster, five cards kept from a win and three from a loss. The AI drafters you meet open as many, so the games stay fair.
/// A draft is still only its seed and its steps (PackDraft.Saved); `earned` says how many cards each extra booster keeps.
extension PackDraft {
    static let shelfKey = "magicmobile.draft.shelf.v1"
    static let shelfSize = 40
    static let winKeep = 5, lossKeep = 3

    /// The latest first. A draft from before the shelf (build 90 kept one) moves onto it.
    static func loadShelf(_ defaults: UserDefaults = .standard) -> [Saved] {
        var shelf = defaults.data(forKey: shelfKey).flatMap { try? JSONDecoder().decode([Kept].self, from: $0) }?.compactMap(\.saved) ?? []
        if let old = loadSaved(defaults) {
            if !shelf.contains(where: { $0.id == old.id }) { shelf.insert(old, at: 0) }
            saveShelf(shelf, defaults)
            save(nil, defaults)
        }
        return shelf
    }

    static func saveShelf(_ shelf: [Saved], _ defaults: UserDefaults = .standard) {
        if shelf.isEmpty { defaults.removeObject(forKey: shelfKey) }
        else if let data = try? JSONEncoder().encode(Array(shelf.prefix(shelfSize))) { defaults.set(data, forKey: shelfKey) }
    }

    /// Puts a draft on the shelf, in front.
    @discardableResult
    static func shelve(_ saved: Saved, _ defaults: UserDefaults = .standard) -> [Saved] {
        let shelf = [saved] + loadShelf(defaults).filter { $0.id != saved.id }
        saveShelf(shelf, defaults)
        return shelf
    }

    @discardableResult
    static func unshelve(_ id: String, _ defaults: UserDefaults = .standard) -> [Saved] {
        let shelf = loadShelf(defaults).filter { $0.id != id }
        saveShelf(shelf, defaults)
        return shelf
    }

    /// A game with a drafted deck ended: it counts, and earns the deck a booster. Nil for any other deck.
    static func finishGame(deckID: String, won: Bool, _ defaults: UserDefaults = .standard) -> Prize? {
        guard var saved = loadShelf(defaults).first(where: { $0.id == deckID }), saved.isBuilt else { return nil }
        if won { saved.wins = saved.won + 1 } else { saved.losses = saved.lost + 1 }
        let keep = won ? winKeep : lossKeep
        saved.earned = saved.boosters + [keep]
        shelve(saved, defaults)
        return Prize(draftID: saved.id, keep: keep, waiting: saved.unopened)
    }

    /// What a finished game earned, for the result screen.
    struct Prize: Equatable {
        let draftID: String
        let keep: Int
        /// Boosters this deck has not opened yet, this one among them.
        let waiting: Int
    }

    /// One draft of the shelf; one that no longer reads is left out rather than taking the rest with it.
    private struct Kept: Decodable {
        let saved: Saved?
        init(from decoder: Decoder) throws { saved = try? Saved(from: decoder) }
    }
}

extension PackDraft.Saved {
    var id: String { "draft-\(seed)-\(seat)" }
    var won: Int { wins ?? 0 }
    var lost: Int { losses ?? 0 }
    var games: Int { won + lost }
    var boosters: [Int] { earned ?? [] }

    /// Packs opened and kept from, the commander's among them.
    var packsDone: Int {
        steps.reduce(0) { count, step in if case .booster = step { count } else { count + 1 } }
    }
    /// The thirteen packs are behind you: the deck can play.
    var isBuilt: Bool { packsDone >= PackDraft.packs }
    var unopened: Int { isBuilt ? max(0, PackDraft.packs + boosters.count - packsDone) : 0 }

    var commander: String? {
        for case .commander(let name) in steps { return name }
        return nil
    }
    /// Every card kept, the commander apart.
    var picks: [String] {
        steps.flatMap { step -> [String] in if case .keep(let names) = step { names } else { [] } }
    }
    /// The cards from the last booster a game earned.
    var newest: [String] {
        guard packsDone > PackDraft.packs, case .keep(let names) = steps.last else { return [] }
        return names
    }

    /// The seed of the drafters you meet next: your own table for the first game, new ones after it.
    var rivalSeed: Int { games == 0 ? seed : PackDraft.mixSeed(seed, seat, games, 5) }

    /// "3 wins, 1 loss"; nil before the first game.
    var record: String? {
        guard games > 0 else { return nil }
        let wins = won == 1 ? String(localized: "1 win") : String(localized: "\(won) wins")
        let losses = lost == 1 ? String(localized: "1 loss") : String(localized: "\(lost) losses")
        return "\(wins), \(losses)"
    }
}
