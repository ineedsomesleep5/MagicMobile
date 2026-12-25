import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Reduce Motion: the system's switch, or the player's own (Settings → Board: System, On, Off). Every view reads
/// `@Environment(\.magicReduceMotion)` instead of the system's value, and code outside a view reads `MagicMotion.reduced`.
/// Web: setReduceMotion in Options.tsx.
enum MagicMotion {
    enum Setting: String, CaseIterable, Identifiable {
        case system, on, off
        var id: String { rawValue }
        var title: String {
            switch self {
            case .system: String(localized: "System")
            case .on: String(localized: "On")
            case .off: String(localized: "Off")
            }
        }
    }

    static let key = "magicmobile.reduceMotion"
    /// Where the setting lives; the app points it at its preferences (UI tests use their own suite).
    static var defaults: UserDefaults = .standard

    static func resolve(_ setting: Setting, system: Bool) -> Bool {
        switch setting {
        case .system: system
        case .on: true
        case .off: false
        }
    }

    static var setting: Setting { Setting(rawValue: defaults.string(forKey: key) ?? "") ?? .system }

    static var systemReduced: Bool {
        #if canImport(UIKit)
        UIAccessibility.isReduceMotionEnabled
        #else
        false
        #endif
    }

    static var reduced: Bool { resolve(setting, system: systemReduced) }
}

private struct MagicReduceMotionKey: EnvironmentKey {
    /// Outside the app's root (a hosted view of its own) the value is read fresh.
    static var defaultValue: Bool { MagicMotion.reduced }
}

extension EnvironmentValues {
    /// Reduce Motion as the player chose it (MagicMotion): use this, never `accessibilityReduceMotion`.
    var magicReduceMotion: Bool {
        get { self[MagicReduceMotionKey.self] }
        set { self[MagicReduceMotionKey.self] = newValue }
    }
}

/// At the app's root: the resolved choice for every view below, following the system switch and the setting live.
struct MagicReduceMotionRoot: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var system
    @AppStorage(MagicMotion.key, store: MagicMotion.defaults) private var setting = MagicMotion.Setting.system.rawValue

    func body(content: Content) -> some View {
        content.environment(\.magicReduceMotion, MagicMotion.resolve(MagicMotion.Setting(rawValue: setting) ?? .system, system: system))
    }
}
