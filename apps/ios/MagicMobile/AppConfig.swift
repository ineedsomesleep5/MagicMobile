import Foundation

/// What the server can change without a build (mm_app_config; docs/SERVER_CONTROLS.md): a news banner for the main menu,
/// card-name fixes for deck imports, switches for newer features, and a newer AI deck file. The phone keeps the last copy,
/// so it applies offline too. Android's AppConfig and the web's appConfig.ts read the same reply.
struct AppConfig: Equatable, Sendable {
    struct Notice: Equatable, Sendable {
        let id: String
        let text: String
    }

    /// An ai-decks.json the server offers (AIDeckUpdates).
    struct DeckFile: Equatable, Sendable {
        let revision: Int
        let url: URL
        let sha256: String
    }

    /// The server's event card (`event`): it shows on the home page until it ends, and its action opens `play`.
    struct Event: Equatable, Sendable {
        enum Play: String, Sendable { case quick, ranked, draft, custom }
        let id: String
        let title: String
        var kicker: String?
        var starts: Date?
        let ends: Date
        var play: Play?
    }

    /// A Quick Match level as the server tunes it (`quickFair`): the AI deck's Power and the AI's skill.
    struct QuickLevel: Equatable, Sendable { let power: Double; let skill: Int }

    static let maxNameFixes = 500

    var notice: Notice?
    var event: Event?
    /// The name a deck site sends → the app's card name (used only when that card is in the catalogue).
    var nameFixes: [String: String] = [:]
    var switches: [String: Bool] = [:]
    /// By card catalogue hash: a file only suits the catalogue it was built for.
    var deckFiles: [String: DeckFile] = [:]
    /// "easy", "medium" and "hard"; empty while the app's own numbers count.
    var quickMatch: [String: QuickLevel] = [:]

    /// A switch the server hasn't named is on, unless the feature says otherwise (voiceChat).
    func isOn(_ name: String, default fallback: Bool = true) -> Bool { switches[name] ?? fallback }

    /// mm_app_config's reply; nil when it isn't one.
    static func parse(_ data: Data) -> AppConfig? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var config = AppConfig()
        if let notice = root["notice"] as? [String: Any], let id = notice["id"] as? String, let text = notice["text"] as? String,
           !id.isEmpty, !text.isEmpty {
            config.notice = Notice(id: String(id.prefix(80)), text: String(text.prefix(280)))
        }
        if let event = root["event"] as? [String: Any], let id = event["id"] as? String, let title = event["title"] as? String,
           !id.isEmpty, !title.isEmpty, let ends = (event["ends"] as? String).flatMap(Self.date) {
            let kicker = (event["kicker"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(40)) }
            config.event = Event(id: String(id.prefix(80)), title: String(title.prefix(80)), kicker: kicker,
                                 starts: (event["starts"] as? String).flatMap(Self.date), ends: ends,
                                 play: (event["play"] as? String).flatMap(Event.Play.init(rawValue:)))
        }
        if let fixes = root["nameFixes"] as? [String: Any] {
            for (from, to) in fixes.prefix(maxNameFixes) {
                if let to = to as? String, !from.isEmpty, !to.isEmpty, from.count <= 200, to.count <= 200 { config.nameFixes[from] = to }
            }
        }
        if let switches = root["switches"] as? [String: Any] {
            for (name, value) in switches { if let on = value as? Bool { config.switches[name] = on } }
        }
        if let files = root["aiDecks"] as? [String: Any] {
            for (catalogue, value) in files {
                guard let file = value as? [String: Any], let revision = file["revision"] as? Int, revision > 0,
                      let url = (file["url"] as? String).flatMap(URL.init(string:)), url.scheme == "https",
                      let sha256 = file["sha256"] as? String, sha256.count == 64 else { continue }
                config.deckFiles[catalogue] = DeckFile(revision: revision, url: url, sha256: sha256)
            }
        }
        if let levels = root["quickMatch"] as? [String: Any] {
            for (name, value) in levels {
                guard let level = value as? [String: Any], let power = level["power"] as? Double, (1...10).contains(power),
                      let skill = level["skill"] as? Int, (1...10).contains(skill) else { continue }
                config.quickMatch[name] = QuickLevel(power: power, skill: skill)
            }
        }
        return config
    }

    /// An ISO 8601 time, with or without fractions of a second (the web reads any `Date.parse` string).
    static func date(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }
}

/// A hash that stays the same from launch to launch and phone to phone, as Swift's own doesn't (FNV-1a).
func stableHash(_ text: String) -> UInt64 {
    text.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 }
}

/// How much an Arena world moves this game. The server can turn it off or to half rate with no build, and `worldMotionTest` stills
/// the world in half of all games, so the heat reports compare the two on the same phones (docs/SERVER_CONTROLS.md).
enum WorldMotion: String, Sendable {
    case full, half, off

    static func plan(match: String?, config: AppConfig) -> WorldMotion {
        if !config.isOn("worldMotion") { return .off }
        if config.isOn("worldMotionHalf", default: false) { return .half }
        guard config.isOn("worldMotionTest", default: false), let match else { return .full }
        return stableHash("motion:\(match)") % 2 == 0 ? .full : .off
    }
}

/// The phone's copy of the server's settings (UserDefaults), readable from any thread.
final class AppConfigStore: @unchecked Sendable {
    static let shared = AppConfigStore()
    static let didChange = Notification.Name("MagicMobile.AppConfig.didChange")
    static let defaultsKey = "magicmobile.appConfig"
    /// The notice the player closed, by id: it doesn't come back.
    static let dismissedNoticeKey = "magicmobile.appConfig.dismissedNotice"

    private let lock = NSLock()
    private let defaults: UserDefaults
    private var value: AppConfig

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        value = defaults.data(forKey: Self.defaultsKey).flatMap(AppConfig.parse) ?? AppConfig()
    }

    var current: AppConfig { lock.withLock { value } }

    /// Keeps a reply from the server; anything else is ignored and the last copy stays.
    func store(_ data: Data) {
        guard let parsed = AppConfig.parse(data) else { return }
        let changed = lock.withLock { () -> Bool in
            defer { value = parsed }
            return value != parsed
        }
        defaults.set(data, forKey: Self.defaultsKey)
        if changed { NotificationCenter.default.post(name: Self.didChange, object: nil) }
    }

    /// The notice to show on the main menu, unless the player closed it.
    var shownNotice: AppConfig.Notice? {
        guard let notice = current.notice, defaults.string(forKey: Self.dismissedNoticeKey) != notice.id else { return nil }
        return notice
    }

    func dismissNotice(_ notice: AppConfig.Notice) {
        defaults.set(notice.id, forKey: Self.dismissedNoticeKey)
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }
}
