import Foundation

/// The app's looks (docs/THEMES.md): one choice for the whole app, menus and board. Stored values are shared with Android and
/// the web. `today` is the look the app has had since autumn 2026; it stays as it is.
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
    static let defaultValue = AppLook.today.rawValue

    /// The looks that are built. The picker shows only these, and a stored look that isn't built yet falls back to today's.
    static let built: Set<AppLook> = [.today, .modern, .ink, .gate, .observatory, .tavern, .arcana, .ember]

    static func resolved(_ stored: String?, built: Set<AppLook> = AppLook.built) -> AppLook {
        guard let look = stored.flatMap(AppLook.init(rawValue:)), built.contains(look) else { return .today }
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
