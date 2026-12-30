import Foundation

/// "Report a card" (Caleb, 2026-12-30): what went wrong with one card, sent as a bug through Send feedback
/// (mm_send_feedback). The table as the player saw it rides along in the note, shown to them before it goes, so a rules
/// problem can be set up again. Card names only: no player names, hands of others, or decklists.
struct CardReport: Equatable {
    enum Problem: String, CaseIterable, Identifiable {
        case noTrigger, wrongEffect, cannotUse, text, other
        var id: String { rawValue }
        var title: String {
            switch self {
            case .noTrigger: return String(localized: "Didn't trigger")
            case .wrongEffect: return String(localized: "Wrong effect")
            case .cannotUse: return String(localized: "Couldn't use it")
            case .text: return String(localized: "Text or picture")
            case .other: return String(localized: "Something else")
            }
        }
    }

    var card = ""
    var problem: Problem = .noTrigger
    var note = ""
    var includesTable = true

    /// The note as it is sent; nil without a card, or with nothing said about "something else".
    func message(table: String) -> String? {
        let name = card.trimmingCharacters(in: .whitespacesAndNewlines), said = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, problem != .other || !said.isEmpty else { return nil }
        var parts = ["Card: \(name)", "Problem: \(problem.rawValue)"]
        if !said.isEmpty { parts.append(said) }
        if includesTable, !table.isEmpty { parts.append(table) }
        return FeedbackDraft.message(FeedbackDraft.cleanMessage(parts.joined(separator: "\n")))
    }

    /// What was on the table: the turn, the stack, and each side's permanents, theirs first by seat.
    static func table(_ snapshot: GameSnapshot, engine: String?) -> String {
        var lines = ["Turn \(snapshot.turn), \(snapshot.step ?? snapshot.phase), \(snapshot.isViewer(snapshot.activePlayerId) ? "my turn" : "their turn")"]
        if let engine { lines[0] += ", engine \(engine.prefix(10))" }
        let stack = snapshot.stackTopFirst.map(\.displayName)
        if !stack.isEmpty { lines.append("Stack: \(stack.prefix(12).joined(separator: ", "))") }
        var seat = 0
        for player in snapshot.players {
            let mine = snapshot.isViewer(player.playerId)
            if !mine { seat += 1 }
            let cards = counted(player.zones.battlefield)
            lines.append("\(mine ? "Me" : "Opponent \(seat)") (\(player.life)): \(cards.isEmpty ? "nothing" : cards)")
        }
        return clip(lines.joined(separator: "\n"), 2500)
    }

    /// "Forest x3, Sol Ring": hidden cards as "face-down card".
    private static func counted(_ cards: [ZoneCard]) -> String {
        var order: [String] = [], counts: [String: Int] = [:]
        for card in cards {
            let name = card.card.faceDown == true ? "face-down card" : card.card.name
            if counts[name] == nil { order.append(name) }
            counts[name, default: 0] += 1
        }
        return order.map { counts[$0]! > 1 ? "\($0) x\(counts[$0]!)" : $0 }.joined(separator: ", ")
    }

    /// The cards a player could mean, the stack first, then the table, their hand and the graveyards.
    static func names(_ snapshot: GameSnapshot) -> [String] {
        var shown: [String] = snapshot.stackTopFirst.map(\.displayName)
        for player in snapshot.players {
            let table: [ZoneCard] = player.zones.battlefield + player.zones.command
            for card in table where card.card.faceDown != true { shown.append(card.card.name) }
        }
        for player in snapshot.players where snapshot.isViewer(player.playerId) { shown += player.zones.hand.map(\.card.name) }
        for player in snapshot.players { shown += player.zones.graveyard.map(\.card.name) }
        var seen = Set<String>()
        return shown.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private static func clip(_ text: String, _ limit: Int) -> String { text.count <= limit ? text : String(text.prefix(limit)) + "…" }
}
