import Foundation

/// The table browser (supabase/migrations/20261203130000_table_browser.sql): how many players are online, and the public
/// tables and draft rooms with a seat open. A host lists its table while it waits for players; the house rules are the
/// draft's six (PackDraft.HouseRule), left out of the packs at a draft and agreed on at a game table. Web: tableBrowser.ts.
enum TableKind: String, Equatable, Sendable { case game, draft }

/// What a host says about a table (Caleb, 2026-12-30: "tags like casual, bracket 3 only … whoever the host sets"). A fixed
/// list, so tables filter and nobody's words need checking. Web: tableBrowser.ts TABLE_TAGS; server: mm_table_publish.
enum TableTag: String, CaseIterable, Identifiable, Equatable, Sendable {
    case casual, highPower, cedh, precons, newPlayers, noRush, voice

    var id: String { rawValue }

    var title: String {
        switch self {
        case .casual: return String(localized: "Casual")
        case .highPower: return String(localized: "High power")
        case .cedh: return String(localized: "cEDH")
        case .precons: return String(localized: "Precons only")
        case .newPlayers: return String(localized: "New players")
        case .noRush: return String(localized: "No rush")
        case .voice: return String(localized: "Voice chat")
        }
    }

    /// One mood a table: casual, high power and cEDH rule each other out.
    static let moods: Set<TableTag> = [.casual, .highPower, .cedh]

    /// The tags after a tap on one.
    static func toggled(_ tag: TableTag, in tags: [TableTag]) -> [TableTag] {
        if tags.contains(tag) { return tags.filter { $0 != tag } }
        let kept = moods.contains(tag) ? tags.filter { !moods.contains($0) } : tags
        return allCases.filter { kept.contains($0) || $0 == tag }
    }
}

/// The deck brackets a table takes. Nil on a listing is any.
struct TableBrackets: Equatable, Sendable {
    let low: Int
    let high: Int

    init?(_ low: Int, _ high: Int) {
        guard 1 <= low, low <= high, high <= 5 else { return nil }
        self.low = low; self.high = high
    }

    var title: String {
        low == high ? String(localized: "Bracket \(low) only") : String(localized: "Brackets \(low)–\(high)")
    }

    func allows(_ bracket: Int?) -> Bool { bracket.map { (low...high).contains($0) } ?? false }

    /// The range after a tap on one of the five brackets: a tap outside stretches it there, a tap on an end takes that end
    /// off, a tap inside leaves only that one, and the last one tapped again goes back to any.
    static func tapped(_ bracket: Int, in range: TableBrackets?) -> TableBrackets? {
        guard let range else { return TableBrackets(bracket, bracket) }
        if bracket < range.low { return TableBrackets(bracket, range.high) }
        if bracket > range.high { return TableBrackets(range.low, bracket) }
        if range.low == range.high { return nil }
        if bracket == range.low { return TableBrackets(range.low + 1, range.high) }
        if bracket == range.high { return TableBrackets(range.low, range.high - 1) }
        return TableBrackets(bracket, bracket)
    }
}

/// The deck someone would bring to a table, as far as its terms go.
struct TableDeck: Equatable, Sendable {
    let bracket: Int?
    let isPrecon: Bool
}

/// What a host lists (mm_table_publish).
struct TableListing: Equatable, Sendable {
    var code: String
    var kind: TableKind
    var seats: Int
    var openSeats: Int
    var bracket: Int?
    var rules: [PackDraft.HouseRule]
    /// The other players seated so far (the host not counted).
    var players: [String] = []
    var tags: [TableTag] = []
    /// The decks this table takes; nil is any.
    var brackets: TableBrackets? = nil
    /// The host's commander, for the table's art. Only ever looked up as a card, never shown as words.
    var commander: String? = nil

    /// Why a deck can't sit here, or nil when it can.
    func refusal(_ deck: TableDeck) -> String? {
        TableHostChoice.refusal(deck, tags: tags, brackets: brackets)
    }
}

/// One row of mm_lobby: a listing, its host's name and how long it has waited.
struct PublicTable: Equatable, Identifiable, Sendable {
    var listing: TableListing
    var host: String
    /// Seconds since the table was first listed.
    var since: Int? = nil
    var id: String { listing.code }
}

/// Hosting from the Tables tab: how many players, listed or by code only, and the house rules joiners agree to.
struct TableHostChoice: Equatable, Sendable {
    var seats = 4
    var listed = true
    var rules: [PackDraft.HouseRule] = []
    var tags: [TableTag] = []
    var brackets: TableBrackets? = nil

    func refusal(_ deck: TableDeck) -> String? { Self.refusal(deck, tags: tags, brackets: brackets) }

    static func refusal(_ deck: TableDeck, tags: [TableTag], brackets: TableBrackets?) -> String? {
        if tags.contains(.precons), !deck.isPrecon { return TableTag.precons.title }
        if let brackets, !brackets.allows(deck.bracket) { return brackets.title }
        return nil
    }
}

/// What the lobby shows of the public tables.
struct TableFilter: Equatable, Sendable {
    var kind: TableKind? = nil
    var tag: TableTag? = nil
    /// Only tables the chosen deck can sit at.
    var fitsDeck = false

    func shows(_ table: PublicTable, deck: TableDeck) -> Bool {
        (kind == nil || table.listing.kind == kind) && (tag.map(table.listing.tags.contains) ?? true)
            && (!fitsDeck || table.listing.refusal(deck) == nil)
    }
}

struct TableLobby: Equatable, Sendable {
    var online: Int
    var tables: [PublicTable]

    private static let codeLetters = Set("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    /// mm_lobby's reply, row by row: a row that doesn't read is left out. Nil when the reply isn't a lobby at all.
    static func parse(_ data: Data) -> TableLobby? {
        parse(json: try? JSONSerialization.jsonObject(with: data))
    }

    static func parse(json: Any?) -> TableLobby? {
        guard let root = json as? [String: Any], let online = integer(root["online"]), online >= 0,
              let rows = root["tables"] as? [Any] else { return nil }
        let tables = rows.compactMap { raw -> PublicTable? in
            guard let row = raw as? [String: Any], let code = row["code"] as? String, code.count == 6,
                  code.allSatisfy(codeLetters.contains), let kind = (row["kind"] as? String).flatMap(TableKind.init(rawValue:)),
                  let host = row["host"] as? String, !host.isEmpty,
                  let seats = integer(row["seats"]), (2...4).contains(seats),
                  let open = integer(row["openSeats"]), open >= 1, open < seats else { return nil }
            let rules = (row["rules"] as? [Any] ?? []).compactMap { ($0 as? String).flatMap(PackDraft.HouseRule.init(rawValue:)) }
            let bracket = integer(row["bracket"]).flatMap { (1...5).contains($0) ? $0 : nil }
            let players = (row["players"] as? [Any] ?? []).compactMap { $0 as? String }.filter { !$0.isEmpty }
                .prefix(seats - open - 1).map { String($0.prefix(40)) }
            let since = integer(row["since"]).flatMap { $0 >= 0 ? $0 : nil }
            // A tag from a newer app is left out; the table still shows.
            let tags = (row["tags"] as? [Any] ?? []).compactMap { ($0 as? String).flatMap(TableTag.init(rawValue:)) }
            let brackets = integer(row["bracketMin"]).flatMap { low in integer(row["bracketMax"]).flatMap { TableBrackets(low, $0) } }
            return PublicTable(listing: TableListing(code: code, kind: kind, seats: seats, openSeats: open, bracket: bracket, rules: rules,
                                                     players: Array(players), tags: tags, brackets: brackets,
                                                     commander: (row["commander"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(141)) }),
                               host: String(host.prefix(40)), since: since)
        }
        return TableLobby(online: online, tables: tables)
    }

    /// mm_table_publish's arguments.
    static func params(_ listing: TableListing) -> [String: Any] {
        ["p_code": listing.code, "p_kind": listing.kind.rawValue, "p_seats": listing.seats, "p_open_seats": listing.openSeats,
         "p_bracket": listing.bracket.map { $0 as Any } ?? NSNull(), "p_rules": listing.rules.map(\.rawValue),
         "p_players": Array(listing.players.prefix(3)), "p_tags": listing.tags.map(\.rawValue),
         "p_commander": listing.commander.map { String($0.prefix(141)) as Any } ?? NSNull(),
         "p_bracket_min": listing.brackets.map { $0.low as Any } ?? NSNull(), "p_bracket_max": listing.brackets.map { $0.high as Any } ?? NSNull()]
    }

    /// How long a table has waited: "New", "4 min", "1 hr".
    static func waitedFor(_ seconds: Int) -> String {
        seconds < 60 ? String(localized: "New")
            : seconds < 3600 ? String(localized: "\(seconds / 60) min") : String(localized: "\(seconds / 3600) hr")
    }

    /// A whole JSON number (JSONSerialization hands numbers over as NSNumber; booleans are not numbers here).
    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        guard double.rounded() == double, abs(double) < 1e9 else { return nil }
        return number.intValue
    }
}

extension PackDraft.HouseRule {
    /// The rule as a chip: "No extra turns".
    var chip: String {
        let title = self.title
        return String(localized: "No \(title.prefix(1).lowercased() + title.dropFirst())")
    }
}
