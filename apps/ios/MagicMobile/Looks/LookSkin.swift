import SwiftUI

/// A look's colours and letters for every page, sheet and choice screen (docs/THEMES.md). `ArenaMenuStyle` and `ArenaGlass` answer
/// with the chosen look's, so a page written with those names is drawn in every look. Today's values are the ones the app has had.
struct LookSkin {
    /// Words on the page, and quieter words.
    var text = Color(red: 0.95, green: 0.92, blue: 0.86)
    var dimming = 0.66
    /// The accent: values, chosen words, small headings.
    var gold = Color(red: 0.98, green: 0.84, blue: 0.52)
    /// The warm light behind a chosen thing, and the Play panel's seam.
    var ember = Color(red: 1, green: 0.50, blue: 0.30)
    var seam = Color(red: 1, green: 0.52, blue: 0.20)
    /// A win in gold, a loss in a muted rose (no web green and red).
    var win = Color(red: 0.98, green: 0.84, blue: 0.52)
    var loss = Color(red: 0.84, green: 0.56, blue: 0.53)
    /// Engraved metal for the chosen emblem; a dull pewter for the rest.
    var metal = LinearGradient(colors: [Color(red: 1, green: 0.95, blue: 0.78), Color(red: 0.94, green: 0.75, blue: 0.42), Color(red: 0.60, green: 0.39, blue: 0.14)],
                               startPoint: .top, endPoint: .bottom)
    var pewter = LinearGradient(colors: [Color(red: 0.90, green: 0.87, blue: 0.80), Color(red: 0.58, green: 0.54, blue: 0.48)], startPoint: .top, endPoint: .bottom)
    /// The chosen segment, row diamond or tab fill, and the words on it.
    var goldFill = LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.56), Color(red: 0.80, green: 0.56, blue: 0.22)], startPoint: .top, endPoint: .bottom)
    var onGold = Color(red: 0.11, green: 0.06, blue: 0.03)
    /// The call to action's own colour where it is only a spot (a switch, a small round button), and the rim around it.
    var orange = LinearGradient(stops: [.init(color: Color(red: 1, green: 0.70, blue: 0.29), location: 0),
                                        .init(color: Color(red: 0.957, green: 0.478, blue: 0.11), location: 0.48),
                                        .init(color: Color(red: 0.79, green: 0.26, blue: 0.05), location: 1)], startPoint: .top, endPoint: .bottom)
    var orangeRim = Color(red: 1, green: 0.84, blue: 0.59).opacity(0.9)
    /// The page itself, and a sheet over it from top to foot.
    var ground = Color(red: 0.043, green: 0.051, blue: 0.067)
    var glassTop = Color(red: 0.078, green: 0.09, blue: 0.122)
    var glassBottom = Color(red: 0.071, green: 0.082, blue: 0.112)
    var hairline = LinearGradient(colors: [Color(red: 0.96, green: 0.94, blue: 0.88).opacity(0.2), Color(red: 0.96, green: 0.94, blue: 0.88).opacity(0.14)],
                                  startPoint: .top, endPoint: .bottom)
    /// A light page with dark words. Fills that lighten a dark page then darken it (`ArenaMenuStyle.veil`), and the shadow behind
    /// words becomes a light one (`shade`).
    var light = false
    /// Titles, names on plates and big numbers; and labels, rows, captions and body.
    var title: (CGFloat, Font.Weight) -> Font = { .system(size: $0, weight: $1, design: .serif) }
    var label: (CGFloat, Font.Weight) -> Font = { .system(size: $0, weight: $1) }

    static let today = LookSkin()

    /// The chosen look's. The root view sets it before it draws and gives its pages the look's name as identity, so a change
    /// redraws everything at once.
    private(set) static var current = of(.stored)
    private(set) static var look = AppLook.stored
    /// A light look turns to night while a game is played: its questions, sheets and panels stand over a dimmed table, where dark
    /// words can't be read. The result is a page again.
    private(set) static var night = false
    /// The result of the game being played stands over its table.
    private static var resultStands = false

    /// `decided`: the game is over. Its last hit is still played at the table, so the night lasts until the result's page is there.
    static func use(_ look: AppLook, playing: Bool = false, decided: Bool = false) {
        if !playing || !decided { resultStands = false }
        let page = of(look), night = playing && page.light && !resultStands
        // Before the guard: at launch the look is already the stored one.
        PackPaint.lettering = packFaces[look]
        guard look != self.look || night != self.night else { return }
        self.look = look
        self.night = night
        current = night ? page.atNight(look) : page
    }

    /// The result's page is being drawn.
    static func showResult() {
        resultStands = true
        use(look, playing: true, decided: true)
    }

    /// The title face a booster's name is pressed in.
    private static let packFaces: [AppLook: String] = [.ink: "Anton-Regular", .arcana: "Gloock-Regular", .tavern: "Caprasimo-Regular", .ember: "BarlowCondensed-BlackItalic", .observatory: "Marcellus-Regular", .gate: "Marcellus-Regular", .modern: "SourceSerif4Roman-Bold"]

    /// The look as a game wears it: a light look's words for a dark page.
    static var dusk: LookSkin { let page = of(look); return page.light ? page.atNight(look) : page }

    /// The same look with light words on its own dark blue.
    private func atNight(_ look: AppLook) -> LookSkin {
        var skin = self
        let gate = look == .gate
        skin.light = false
        skin.text = Color(red: 1, green: 0.98, blue: 0.94)
        skin.dimming = 0.74
        skin.gold = gate ? Color(hex: 0xFFCF6E) : Color(hex: 0xF2D489)
        skin.win = skin.gold
        skin.loss = Color(hex: 0xFF9C8C)
        skin.metal = LookSkin.today.metal
        skin.pewter = LookSkin.today.pewter
        skin.ground = gate ? Color(hex: 0x0F1C38) : Color(hex: 0x0E1A48)
        skin.glassTop = gate ? Color(hex: 0x1B305C) : Color(hex: 0x1B2A63)
        skin.glassBottom = gate ? Color(hex: 0x14264A) : Color(hex: 0x131F52)
        skin.hairline = LinearGradient(colors: [skin.text.opacity(0.26), skin.text.opacity(0.18)], startPoint: .top, endPoint: .bottom)
        return skin
    }

    private static func of(_ look: AppLook) -> LookSkin {
        switch look {
        case .today: today
        case .ink: .ink
        case .arcana: .arcana
        case .tavern: .tavern
        case .observatory: .observatory
        case .ember: .ember
        case .gate: .gate
        default: .modern
        }
    }
}

// MARK: Icons

/// An icon by the system's name for it. Today's look shows the system's own; every other look has its own drawing
/// (`Assets.xcassets/Looks/Glyphs`, made by scripts/looks/glyphs.py), heavy in Ink, the Tavern and Modern, fine in the rest. It sizes
/// with the letters beside it, as the system's do. Write `Image(sign:)`, `Label(_:sign:)` and `Button(_:sign:)`, never `systemName`.
enum LookGlyph {
    private static let lock = NSLock()
    private static var known: [String: String] = [:]

    /// The asset's name; nil where the system's own is meant (today's look, Apple's and Google's marks).
    static func asset(_ symbol: String, look: AppLook = LookSkin.look) -> String? {
        guard look != .today else { return nil }
        let weight = look == .ink || look == .tavern || look == .ember || look == .modern ? "bold" : "fine", key = "\(weight).\(symbol)"
        lock.lock()
        defer { lock.unlock() }
        if let name = known[key] { return name.isEmpty ? nil : name }
        let name = ["glyph.fill.\(symbol)", "glyph.\(key)"].first { UIImage(named: $0) != nil } ?? ""
        known[key] = name
        return name.isEmpty ? nil : name
    }

    /// The same icon in outline, where there is one.
    static func line(_ symbol: String) -> String {
        let line = symbol.replacingOccurrences(of: ".fill", with: "")
        return line == symbol || (asset(line) ?? UIImage(systemName: line).map { _ in line }) == nil ? symbol : line
    }

    /// What VoiceOver says for an icon that stands alone without a label of its own.
    static func spoken(_ symbol: String) -> String? {
        switch symbol {
        case "xmark", "xmark.circle.fill": String(localized: "Close")
        case "chevron.left", "arrow.uturn.backward": String(localized: "Back")
        case "plus", "plus.circle", "plus.circle.fill": String(localized: "Add")
        case "ellipsis", "ellipsis.circle": String(localized: "More")
        case "magnifyingglass": String(localized: "Search")
        case "checkmark", "checkmark.circle.fill": String(localized: "Selected")
        default: nil
        }
    }
}

extension UIImage {
    static func sign(_ symbol: String, configuration: UIImage.Configuration? = nil) -> UIImage? {
        LookGlyph.asset(symbol).flatMap { UIImage(named: $0, in: nil, with: configuration) } ?? UIImage(systemName: symbol, withConfiguration: configuration)
    }
}

extension Image {
    init(sign symbol: String) {
        guard let asset = LookGlyph.asset(symbol) else { self.init(systemName: symbol); return }
        if let spoken = LookGlyph.spoken(symbol) { self.init(asset, label: Text(spoken)) } else { self.init(decorative: asset) }
    }
}

extension Label where Title == Text, Icon == Image {
    init(_ title: LocalizedStringKey, sign: String) { self.init { Text(title) } icon: { Image(sign: sign) } }
    @_disfavoredOverload init<S: StringProtocol>(_ title: S, sign: String) { self.init { Text(title) } icon: { Image(sign: sign) } }
}

extension Button where Label == SwiftUI.Label<Text, Image> {
    init(_ title: LocalizedStringKey, sign: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(title, sign: sign) }
    }
    @_disfavoredOverload init<S: StringProtocol>(_ title: S, sign: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(title, sign: sign) }
    }
}
