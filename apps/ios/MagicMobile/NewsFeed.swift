import Foundation

/// One piece of news (mm_news; docs/NEWS.md): our own, or another site's headline with its name and a link. Never their text
/// or pictures: `cardName` lets the app show the card's art from where it always does, with `artist` credited.
struct NewsItem: Identifiable, Equatable, Sendable {
    /// A kind this build doesn't know is `other`: a title, a date and perhaps a link still read as news.
    enum Kind: Equatable, Sendable {
        case set, commander, bans, gameChangers, headline, other(String)

        init(_ name: String) {
            switch name {
            case "set": self = .set
            case "commander": self = .commander
            case "bans": self = .bans
            case "game-changers": self = .gameChangers
            case "headline": self = .headline
            default: self = .other(name)
            }
        }
    }

    let id: String
    let kind: Kind
    let title: String
    let source: String
    let sourceName: String
    var url: URL?
    /// A set's release day, at midnight UTC; for the rest, when it was published or first seen.
    let publishedAt: Date
    var cardName: String?
    var artist: String?
    var setCode: String?
    var pinned = false
    var expiresAt: Date?

    /// Where each source's links may lead, kept in the app so that a wrong row on the server can't open another site.
    /// The same list as mm_news_sources.domains.
    static let domains: [String: [String]] = [
        "wizards": ["magic.wizards.com"],
        "scryfall-sets": ["scryfall.com"], "scryfall-commanders": ["scryfall.com"],
        "scryfall-bans": ["scryfall.com"], "scryfall-game-changers": ["scryfall.com"],
        "edhrec": ["edhrec.com"], "mtggoldfish": ["mtggoldfish.com"], "youtube": ["youtube.com"],
    ]

    static func link(_ text: String, source: String) -> URL? {
        guard text.count <= 500, !text.contains("\\"), let parts = URLComponents(string: text), parts.scheme == "https",
              parts.user == nil, parts.password == nil, parts.port == nil, let host = parts.host?.lowercased(),
              domains[source, default: []].contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { return nil }
        return parts.url
    }

    /// Nil when it can't be shown safely: no id, title, source or date, a link that isn't allowed, or a headline without one.
    init?(_ json: [String: Any]) {
        func text(_ key: String, _ limit: Int) -> String? {
            guard let value = (json[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
            return String(value.prefix(limit))
        }
        guard let id = text("id", 120), let title = text("title", 140), let source = text("source", 40),
              let publishedAt = text("publishedAt", 40).flatMap(AppConfig.date) else { return nil }
        self.id = id
        self.title = title
        self.source = source
        self.publishedAt = publishedAt
        kind = Kind(text("kind", 40) ?? "")
        sourceName = text("sourceName", 40) ?? source
        if let link = json["url"] as? String {
            guard let url = Self.link(link, source: source) else { return nil }
            self.url = url
        } else if kind == .headline { return nil }
        cardName = text("cardName", 200)
        artist = text("artist", 120)
        setCode = text("setCode", 8)
        pinned = json["pinned"] as? Bool ?? false
        expiresAt = text("expiresAt", 40).flatMap(AppConfig.date)
    }

    /// Days until a set comes out, by the player's own calendar: 0 on the day, nil afterwards and for other news.
    func daysUntilRelease(now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard kind == .set else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone
        guard let day = local.date(from: utc.dateComponents([.year, .month, .day], from: publishedAt)),
              let days = local.dateComponents([.day], from: local.startOfDay(for: now), to: local.startOfDay(for: day)).day,
              days >= 0 else { return nil }
        return days
    }
}

struct NewsFeed: Equatable, Sendable {
    static let maxItems = 40
    static let maxBytes = 256 * 1024

    var generatedAt: Date?
    /// In the server's order.
    var items: [NewsItem] = []

    /// mm_news's reply; nil when it isn't one. An item that can't be read is left out and the rest stay.
    static func parse(_ data: Data) -> NewsFeed? {
        guard data.count <= maxBytes, let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = root["v"] as? Int, version >= 1, let rows = root["items"] as? [Any] else { return nil }
        var seen = Set<String>()
        let items = rows.compactMap { ($0 as? [String: Any]).flatMap(NewsItem.init) }.filter { seen.insert($0.id).inserted }
        return NewsFeed(generatedAt: (root["generatedAt"] as? String).flatMap(AppConfig.date), items: Array(items.prefix(maxItems)))
    }
}

/// The phone's copy of the news: the last good reply on disk, and a new one asked for at most once an hour.
final class NewsFeedStore: @unchecked Sendable {
    static let shared = NewsFeedStore()
    static let didChange = Notification.Name("MagicMobile.NewsFeed.didChange")
    static let lastAskedKey = "magicmobile.news.lastAsked"
    static let interval: TimeInterval = 60 * 60

    private let lock = NSLock()
    private let file: URL
    private let defaults: UserDefaults
    private var value: NewsFeed

    init(file: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("news.json"),
         defaults: UserDefaults = .standard) {
        self.file = file
        self.defaults = defaults
        value = (try? Data(contentsOf: file)).flatMap(NewsFeed.parse) ?? NewsFeed()
    }

    /// The news that still holds.
    func items(now: Date = Date()) -> [NewsItem] {
        lock.withLock { value }.items.filter { $0.expiresAt.map { $0 > now } ?? true }
    }

    /// Asks the server unless it was asked in the last hour, whatever came of it. Anything but a good reply leaves the last copy.
    func refresh(now: Date = Date(), fetch: () async throws -> Data) async {
        let isDue = lock.withLock { () -> Bool in
            // A time still to come means the clock was set back.
            if let last = defaults.object(forKey: Self.lastAskedKey) as? Date, last <= now, now.timeIntervalSince(last) < Self.interval { return false }
            defaults.set(now, forKey: Self.lastAskedKey)
            return true
        }
        guard isDue, let data = try? await fetch(), let parsed = NewsFeed.parse(data) else { return }
        let changed = lock.withLock { () -> Bool in
            defer { value = parsed }
            return value.items != parsed.items
        }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        if changed { NotificationCenter.default.post(name: Self.didChange, object: nil) }
    }
}
