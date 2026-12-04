import Foundation

/// The table browser (supabase/migrations/20261203130000_table_browser.sql): how many players are online, and the public
/// tables and draft rooms with a seat open. A host lists its table while it waits for players; the house rules are the
/// draft's six (PackDraft.HouseRule), left out of the packs at a draft and agreed on at a game table. Web: tableBrowser.ts.
enum TableKind: String, Equatable, Sendable { case game, draft }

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
            return PublicTable(listing: TableListing(code: code, kind: kind, seats: seats, openSeats: open, bracket: bracket, rules: rules,
                                                     players: Array(players)),
                               host: String(host.prefix(40)), since: since)
        }
        return TableLobby(online: online, tables: tables)
    }

    /// mm_table_publish's arguments.
    static func params(_ listing: TableListing) -> [String: Any] {
        ["p_code": listing.code, "p_kind": listing.kind.rawValue, "p_seats": listing.seats, "p_open_seats": listing.openSeats,
         "p_bracket": listing.bracket.map { $0 as Any } ?? NSNull(), "p_rules": listing.rules.map(\.rawValue),
         "p_players": Array(listing.players.prefix(3))]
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
