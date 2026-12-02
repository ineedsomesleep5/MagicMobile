import Foundation

/// What the Arena board's cast plate says (Board/ArenaMoments.swift; the web board's `CastPlate` in Moments.tsx): who is
/// casting what, and where each player still in the game stands, so a spell on the stack never leaves you wondering who
/// the game waits for.
struct ArenaCastPlatePlan: Equatable {
    enum Standing: Equatable {
        /// You hold priority (or the game waits on your answer).
        case yourCall
        /// Another player holds it.
        case thinking
        /// The caster, who has passed since casting.
        case passed
        case waiting

        var label: String {
            switch self {
            case .yourCall: return "Your call"
            case .thinking: return "Thinking…"
            case .passed: return "Passed"
            case .waiting: return "Waiting"
            }
        }

        /// The game waits on this player.
        var holds: Bool { self == .yourCall || self == .thinking }
    }

    struct Seat: Equatable, Identifiable {
        let id: String
        let name: String
        let standing: Standing
    }

    /// "You" or the caster's name.
    let caster: String
    let mine: Bool
    let ability: Bool
    /// The spell's name, or for an ability its source's (XMage often names an ability just "Ability").
    let name: String
    let seats: [Seat]

    var kind: String { ability ? "Ability" : "Casting" }

    var accessibilityLabel: String {
        let standings = seats.map { "\($0.name), \($0.standing.label)" }.joined(separator: "; ")
        return "\(caster) \(ability ? "activated" : "cast") \(name). \(standings)"
    }

    /// `ability` is the stack card's own reading of the object (ArenaStackCard.isAbility).
    init(top: XmageStackObject, ability: Bool, snapshot: GameSnapshot) {
        let casterID = top.controllerId
        let viewer = snapshot.viewerID
        func name(of playerID: String?) -> String {
            guard let playerID else { return "Opponent" }
            if playerID == viewer { return "You" }
            let shown = snapshot.players.first { $0.playerId == playerID }?.displayName ?? ""
            return shown.isEmpty ? "Opponent" : shown
        }
        caster = name(of: casterID)
        mine = casterID == viewer
        self.ability = ability
        let source = top.displaySourceCard?.card.name ?? top.sourceName ?? ""
        self.name = ability && !source.isEmpty ? source : top.displayName
        // Priority, or the answer the game waits on when nobody holds priority (a "you may" question).
        let holder = snapshot.priorityPlayerId ?? snapshot.waitingOnPlayerId
        seats = snapshot.players.filter { !$0.isOut }.map { player in
            let standing: Standing
            if player.playerId == holder {
                standing = player.playerId == viewer ? .yourCall : .thinking
            } else {
                standing = player.playerId == casterID ? .passed : .waiting
            }
            return Seat(id: player.playerId, name: name(of: player.playerId), standing: standing)
        }
    }
}

/// What the opponent's action strip says (Board/ArenaMoments.swift; the web board's `ActionStrip`): the newest thing
/// another player did, as one short sentence, for a few seconds. Turn dividers, smart pass's lines and your own actions
/// stay out of it, as do lines that only repeat the one before.
enum ArenaActionStripPlan {
    /// How long a line stays up (the web's 3.6 s).
    static let shownFor: TimeInterval = 3.6

    struct Line: Equatable {
        let entryID: String
        let text: String
    }

    /// The newest line to show among the entries after `seenID`. Nothing for the first look at a game (`seenID` nil:
    /// joining or resuming, nothing just happened) or when `seenID` is gone (the log was replaced).
    static func newest(in log: [GameLogEntry], after seenID: String?, viewerName: String?) -> Line? {
        guard let seenID, let seen = log.lastIndex(where: { $0.id == seenID }) else { return nil }
        for entry in log[log.index(after: seen)...].reversed() {
            if let text = text(for: entry, viewerName: viewerName) { return Line(entryID: entry.id, text: text) }
        }
        return nil
    }

    /// One entry as the strip says it, or nil when it isn't another player's action worth showing.
    static func text(for entry: GameLogEntry, viewerName: String?) -> String? {
        let plain = PromptDisplayText.clean(GameLogPresentation(entry.message).plainText)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Turn dividers and smart pass's lines, as the Arena log tells them apart (ArenaLogLine).
        if plain.isEmpty || plain.hasPrefix("TURN ") || entry.id.hasPrefix("local:auto-pass:") || plain.hasPrefix("Auto-passed") {
            return nil
        }
        if let viewerName, !viewerName.isEmpty,
           plain == viewerName || plain.hasPrefix(viewerName + " ") || plain.hasPrefix(viewerName + "'") {
            return nil
        }
        return shortened(plain, viewerName: viewerName)
    }

    /// The engine's line as one short sentence, or nil for lines that only repeat the one before (a spell leaving the
    /// stack for the battlefield, the attacker list under an attack). The web's `stripText`.
    static func shortened(_ text: String, viewerName: String? = nil) -> String? {
        if text.range(of: #" puts .+ from stack onto the Battlefield\.?$"#, options: [.regularExpression, .caseInsensitive]) != nil
            || text.range(of: #"^(Attacker|Blocker)s?:"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return nil
        }
        let ns = text as NSString
        if let match = activates.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
            return "\(ns.substring(with: match.range(at: 1))) activates \(ns.substring(with: match.range(at: 2)))"
        }
        var short = text
            .replacingOccurrences(of: #" from hand$"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #" during the game\.?$"#, with: "", options: [.regularExpression, .caseInsensitive])
        if let viewerName, !viewerName.isEmpty {
            short = short.replacingOccurrences(of: " to " + NSRegularExpression.escapedPattern(for: viewerName) + #"(?=$|[\s.,;:!?])"#,
                                               with: " to you", options: .regularExpression)
        }
        short = short.trimmingCharacters(in: .whitespacesAndNewlines)
        return short.isEmpty ? nil : short
    }

    /// "AI 1 activates: search your library … from Misty Rainforest" names only who and the source.
    private static let activates = try! NSRegularExpression(pattern: #"^(.+?) activates: .+ from (.+)$"#)
}
