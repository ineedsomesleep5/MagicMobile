import Foundation

/// A table you played lately, to play again with one tap (Caleb, 2026-12-31; the old Recently Played was lost in the redesign): your
/// deck and the deck across from it. Only solo games whose decks are both still there; the latest first, each pairing once.
struct RecentTable: Identifiable, Equatable {
    let id: UUID
    let deckID: String
    let deckName: String
    let commander: String?
    let opponentDeckID: String
    let opponentName: String
    let opponentCommander: String?
    let skill: Int
    let won: Bool?

    /// `opponent` finds the AI deck a record's opponent played, by its name and commander.
    static func list(_ matches: [MatchRecord], decks: Set<String>, limit: Int = 8, opponent: (MatchRecord.Opponent) -> String?) -> [RecentTable] {
        var seen = Set<String>(), found: [RecentTable] = []
        for match in matches.sorted(by: { $0.date > $1.date }) where found.count < limit {
            guard match.mode == .quick, decks.contains(match.deckID), match.opponents.count == 1, let foe = match.opponents.first, foe.isAI,
                  let theirs = opponent(foe), seen.insert("\(match.deckID)|\(theirs)").inserted else { continue }
            found.append(RecentTable(id: match.id, deckID: match.deckID, deckName: match.deckName, commander: match.commander, opponentDeckID: theirs,
                                     opponentName: foe.name, opponentCommander: foe.commander, skill: match.aiSkill ?? 3,
                                     won: match.outcome == .draw ? nil : match.outcome == .win))
        }
        return found
    }
}
