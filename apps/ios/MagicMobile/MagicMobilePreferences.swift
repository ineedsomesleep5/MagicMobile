import Foundation

/// Where the app keeps what the player chose and earned. UI tests get a store of their own.
enum MagicMobilePreferences {
    static let current: UserDefaults = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ondevice-setup-ui-test"),
           let value = ProcessInfo.processInfo.environment["MAGICMOBILE_UI_TEST_PREFERENCES"],
           let id = UUID(uuidString: value),
           let store = UserDefaults(suiteName: "MagicMobile.UITests.\(id.uuidString)") {
            return store
        }
        #endif
        return .standard
    }()
}
