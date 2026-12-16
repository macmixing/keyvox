import AppKit

/// Finds the area System Settings covers on screen, including sheets and pickers that reach past its main window.
enum SystemSettingsWindowLocator {
    struct Windows {
        let frontNumber: CGWindowID
        let numbers: Set<CGWindowID>
        /// The area in AppKit screen coordinates.
        let frame: CGRect
    }

    static let bundleIdentifier = "com.apple.systempreferences"

    /// The app picker moves up to the modal level while System Settings is active. Menus sit above this range.
    private static let windowLayers = NSWindow.Level.normal.rawValue...NSWindow.Level.modalPanel.rawValue

    /// Nil while System Settings has no window on screen.
    static func windows(ownedBy processIdentifier: pid_t) -> Windows? {
        guard let primaryScreen = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        // Window lists run from front to back.
        var frontNumber: CGWindowID?
        var numbers = Set<CGWindowID>()
        var area = CGRect.null
        for window in list where window[kCGWindowOwnerPID as String] as? pid_t == processIdentifier {
            guard let layer = window[kCGWindowLayer as String] as? Int,
                  windowLayers.contains(layer),
                  let number = window[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { continue }
            frontNumber = frontNumber ?? number
            numbers.insert(number)
            area = area.union(frame)
        }
        guard let frontNumber else { return nil }

        // Window lists measure from the top of the primary screen; AppKit measures from its bottom.
        area.origin.y = primaryScreen.frame.maxY - area.maxY
        return Windows(frontNumber: frontNumber, numbers: numbers, frame: area)
    }
}
