import Foundation

/// Remembers when KeyVox first opened on this device, for anything that depends on how long
/// someone has had the app.
@MainActor
final class AppFirstLaunchStore {
    private let defaults: UserDefaults

    init(
        defaults: UserDefaults,
        now: () -> Date = Date.init
    ) {
        self.defaults = defaults

        if defaults.object(forKey: UserDefaultsKeys.App.firstLaunchAt) == nil {
            defaults.set(now(), forKey: UserDefaultsKeys.App.firstLaunchAt)
        }
    }

    var firstLaunchAt: Date? {
        defaults.object(forKey: UserDefaultsKeys.App.firstLaunchAt) as? Date
    }
}
