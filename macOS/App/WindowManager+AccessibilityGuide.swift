import Foundation

extension WindowManager {
    @MainActor
    func requestAccessibilityAccess() {
        AccessibilityAccessRequester.requestAccess()

        guard AccessibilityAccessRequester.requiresManualSetup,
              !AccessibilityAccessRequester.hasAccessToAllApps else { return }
        openAccessibilitySettings()
    }

    @MainActor
    func openAccessibilitySettings() {
        AccessibilityAccessRequester.openSystemSettings()

        guard AccessibilityAccessRequester.requiresManualSetup else { return }
        AccessibilityGuidePanelController.shared.present()
    }
}
