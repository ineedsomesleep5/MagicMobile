import Foundation

/// The app's looks (docs/THEMES.md): one choice for the whole app, menus and board. Stored values are shared with Android and
/// the web. Modern and Ink are there from the start; the season pass gives the others (Caleb, 2027-01-01). `today`, the look the app had
/// through autumn 2026, is put away for now: its code stays, and only UI tests open it.
enum AppLook: String, CaseIterable, Identifiable, Sendable {
    case today, modern, ink, arcana, tavern, ember, observatory, gate

    var id: String { rawValue }
    var title: String {
        switch self {
        case .today: "Classic"
        case .modern: "Modern"
        case .ink: "Ink"
        case .arcana: "Arcana"
        case .tavern: "Tavern"
        case .ember: "Ember"
        case .observatory: "Observatory"
        case .gate: "The Gate"
        }
    }

    static let key = "magicmobile.look"
    static let defaultValue = fallback.rawValue

    /// The looks the picker shows, won or not.
    static let built: Set<AppLook> = [.modern, .ink, .gate, .observatory, .tavern, .arcana, .ember]
    /// What every player has from the start.
    static let free: Set<AppLook> = [.modern, .ink]

    /// UI tests open every look, today's too, and start in that one, which most of them know. `MAGICMOBILE_UI_TEST_LOOKS=earned` gives a
    /// test what a player has.
    private static let testing: Bool = {
        #if DEBUG
        let process = ProcessInfo.processInfo
        return process.arguments.contains("--ondevice-setup-ui-test") && process.environment["MAGICMOBILE_UI_TEST_LOOKS"] != "earned"
        #else
        return false
        #endif
    }()
    private static let fallback: AppLook = testing ? .today : .modern

    /// The looks this player may wear: the free ones and those the season pass gave.
    static var open: Set<AppLook> { testing ? Set(allCases) : built.intersection(free.union(SeasonPass.looks())) }

    /// The look to show: the stored one while the player has it. The choice itself is kept, so a look that opens later comes back.
    static func resolved(_ stored: String?, open: Set<AppLook> = AppLook.open) -> AppLook {
        guard let look = stored.flatMap(AppLook.init(rawValue:)), open.contains(look) else { return fallback }
        return look
    }

    /// The chosen look as it is stored now.
    static var stored: AppLook { resolved(UserDefaults.standard.string(forKey: key)) }

    static func offered(built: Set<AppLook> = AppLook.built) -> [AppLook] { allCases.filter(built.contains) }
}

extension AppLook {
    /// The look's upright table. All share one layout; a look only says where its piles lie.
    var table: ArenaLayout { self == .modern ? .lookPortraitStacked : .lookPortrait }
}

/// Whether a crowded side's lands stand behind the row in front of them (BoardField). Off by default (Caleb, 2027-01-01).
enum BoardLands {
    static let tuckKey = "magicmobile.tuckLands"
}

/// How a card you read in a game is drawn: our own full-art card (`ShowcaseFace`) or the real printed card. One choice for every
/// look, in Settings and in the game's menu. Until the player has chosen, each look keeps its own.
enum CardDesign: String, Sendable {
    case look, fullArt, printed

    static let key = "magicmobile.cardDesign"

    func fullArt(_ look: AppLook) -> Bool { self == .look ? look == .today : self == .fullArt }
}
