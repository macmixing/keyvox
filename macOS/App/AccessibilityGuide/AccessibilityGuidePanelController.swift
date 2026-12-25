import AppKit
import SwiftUI

/// Keeps the Accessibility guide next to System Settings until KeyVox has access or System Settings quits.
@MainActor
final class AccessibilityGuidePanelController {
    static let shared = AccessibilityGuidePanelController()

    private let followInterval: TimeInterval = 1.0 / 30.0
    private let accessCheckInterval: TimeInterval = 0.3
    private let settingsLaunchTimeout: TimeInterval = 10

    private var panel: NSPanel?
    private var model: AccessibilityGuideModel?
    private var settingsApp: NSRunningApplication?
    private var wasSettingsFrontmost = false
    private var settingsWindowNumbers = Set<CGWindowID>()
    private var launchDeadline = Date.distantPast
    private var followTimer: Timer?
    private var accessTimer: Timer?

    func present() {
        dismiss()
        launchDeadline = Date().addingTimeInterval(settingsLaunchTimeout)
        panel = makePanel()
        followTimer = scheduleTimer(every: followInterval) { $0.followSettingsWindow() }
        accessTimer = scheduleTimer(every: accessCheckInterval) { $0.refreshAccessState() }
    }

    func dismiss() {
        followTimer?.invalidate()
        followTimer = nil
        accessTimer?.invalidate()
        accessTimer = nil
        panel?.close()
        panel = nil
        model = nil
        settingsApp = nil
        wasSettingsFrontmost = false
        settingsWindowNumbers = []
    }

    private func followSettingsWindow() {
        guard let panel else { return }

        if settingsApp == nil {
            settingsApp = NSRunningApplication
                .runningApplications(withBundleIdentifier: SystemSettingsWindowLocator.bundleIdentifier)
                .first
        }
        guard let settingsApp else {
            if Date() > launchDeadline { dismiss() }
            return
        }
        guard !settingsApp.isTerminated else {
            dismiss()
            return
        }
        guard let settingsWindows = SystemSettingsWindowLocator.windows(ownedBy: settingsApp.processIdentifier),
              let visibleFrame = screen(containing: settingsWindows.frame)?.visibleFrame else {
            panel.orderOut(nil)
            return
        }

        let origin = AccessibilityGuidePlacement.origin(
            panelSize: panel.frame.size,
            settingsFrame: settingsWindows.frame,
            visibleFrame: visibleFrame
        )
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }

        // Sharing the app picker's level keeps the guide above it. Once another app is active, the guide
        // drops back to the normal level right above System Settings, so it never covers that app.
        let isSettingsFrontmost = settingsApp.isActive
        let didWindowsChange = settingsWindows.numbers != settingsWindowNumbers
        if !panel.isVisible || isSettingsFrontmost != wasSettingsFrontmost || didWindowsChange {
            panel.level = isSettingsFrontmost ? .modalPanel : .normal
            if isSettingsFrontmost {
                panel.orderFrontRegardless()
            } else {
                panel.order(.above, relativeTo: Int(settingsWindows.frontNumber))
            }
        }
        wasSettingsFrontmost = isSettingsFrontmost
        settingsWindowNumbers = settingsWindows.numbers
    }

    private func refreshAccessState() {
        guard !AccessibilityAccessRequester.hasAccessToAllApps else {
            dismiss()
            return
        }

        let isRecentlyRequested = AccessibilityRecentRequests.includesKeyVox
        guard let model, model.isKeyVoxRecentlyRequested != isRecentlyRequested else { return }
        model.isKeyVoxRecentlyRequested = isRecentlyRequested
        if let contentView = panel?.contentView { panel?.setContentSize(contentView.fittingSize) }
    }

    private func screen(containing frame: CGRect) -> NSScreen? {
        NSScreen.screens.max {
            let first = $0.frame.intersection(frame)
            let second = $1.frame.intersection(frame)
            return first.width * first.height < second.width * second.height
        }
    }

    private func makePanel() -> NSPanel {
        let model = AccessibilityGuideModel(isKeyVoxRecentlyRequested: AccessibilityRecentRequests.includesKeyVox)
        self.model = model
        let hostingView = NSHostingView(
            rootView: AccessibilityGuideView(
                model: model,
                appURL: Bundle.main.bundleURL,
                onClose: { [weak self] in self?.dismiss() }
            )
        )
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: hostingView.fittingSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .normal
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.contentView = hostingView
        return panel
    }

    private func scheduleTimer(
        every interval: TimeInterval,
        action: @escaping @MainActor (AccessibilityGuidePanelController) -> Void
    ) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
            }
        }
        // Common modes keep the guide following while the app icon is being dragged.
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
