import UIKit

/// Whether the screen keeps space along its bottom edge for the home indicator. An iPhone with a
/// Home button keeps none.
enum AppHomeIndicatorPresence {
    static var hasHomeIndicator: Bool {
        guard let window = AppForegroundWindow.current else { return true }
        return window.safeAreaInsets.bottom > 0
    }
}
