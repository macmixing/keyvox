import Foundation

/// Reads the list macOS shows as Recently Requested in the add menu of the Accessibility settings page.
enum AccessibilityRecentRequests {
    private static let domain = "com.apple.universalaccess" as CFString
    private static let key = "axAuthWarnRecentlyDeniedApplications" as CFString

    static var includesKeyVox: Bool {
        CFPreferencesAppSynchronize(domain)
        return includes(
            bundleIdentifier: Bundle.main.bundleIdentifier,
            in: CFPreferencesCopyAppValue(key, domain)
        )
    }

    static func includes(bundleIdentifier: String?, in storedValue: Any?) -> Bool {
        guard let bundleIdentifier, let requests = storedValue as? [[String: Any]] else { return false }
        return requests.contains { $0["bundleIdentifier"] as? String == bundleIdentifier }
    }
}
