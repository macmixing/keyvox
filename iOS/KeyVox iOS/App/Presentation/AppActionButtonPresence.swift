import Foundation

/// Whether the device has an Action Button, for the setup pages and copy that teach it. iPad and
/// devices with a hinge have none.
enum AppActionButtonPresence {
    static func hasActionButton(isPad: Bool, hasHinge: Bool) -> Bool {
        isPad == false && hasHinge == false
    }
}

extension AppHingePresence {
    /// Whether this device has an Action Button. It reads the published hinge state, so a view
    /// that observes this object updates when the system reports a hinge after launch.
    var hasActionButton: Bool {
        AppActionButtonPresence.hasActionButton(isPad: AppDevice.isPad, hasHinge: hasHinge)
    }
}
