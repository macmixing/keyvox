import AppKit
import ApplicationServices

/// Owns the macOS Accessibility request, the all-apps access check, and the System Settings page for both.
enum AccessibilityAccessRequester {
    static let systemSettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")

    /// Starting in macOS 27.3, people can allow only specific apps, and `AXIsProcessTrusted` is true for
    /// that too. KeyVox works in every app, so setup is finished only once all apps are allowed.
    static var hasAccessToAllApps: Bool {
        AXIsProcessTrustedWithOptions(allAppsOptions as CFDictionary?)
    }

    /// Starting in macOS 27.3, the system prompt is shown only to apps with an assistive-technology
    /// entitlement, so people have to add KeyVox in System Settings themselves.
    static var requiresManualSetup: Bool {
        if #available(macOS 27.3, *) { return true }
        return false
    }

    static func requestAccess() {
        var options = allAppsOptions ?? [:]
        options[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String] = true
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    static func openSystemSettings() {
        guard let systemSettingsURL else { return }
        NSWorkspace.shared.open(systemSettingsURL)
    }

    /// `nil` when the all-apps option is unavailable: macOS 26 crashes on a dictionary without the prompt option,
    /// even an empty one.
    private static var allAppsOptions: [String: Any]? {
        // The all-apps option first ships in the macOS 27.3 SDK, whose compiler is Swift 6.4.4.
        #if compiler(>=6.4.4)
        if #available(macOS 27.3, *) {
            return [kAXTrustedCheckOptionTargetBundleIdentifier as String: kAXTrustedCheckTargetAllApplications as String]
        }
        #endif
        return nil
    }
}
