import Foundation

/// The keyboards that went off screen and are still in memory. The system keeps the keyboard an app
/// was left with for as long as that app is open in the background, and shows a new one when the
/// user comes back, so every app typed in would hold a whole keyboard it never shows again. Each
/// is let go of once it is off screen and another keyboard is on screen, whichever comes last: the
/// next app's keyboard can appear before the last one has gone.
@MainActor
enum KeyboardLeftBehindKeyboards {
    private struct Entry {
        weak var keyboard: KeyboardViewController?
    }

    private static var entries: [Entry] = []
    private static weak var keyboardOnScreen: KeyboardViewController?

    static func keyboardWillAppear(_ keyboard: KeyboardViewController) {
        remove(keyboard)
    }

    static func keyboardDidAppear(_ keyboard: KeyboardViewController) {
        keyboardOnScreen = keyboard
        releasePresentations()
    }

    static func keyboardDidDisappear(_ keyboard: KeyboardViewController) {
        remove(keyboard)
        entries.append(Entry(keyboard: keyboard))
        if keyboardOnScreen === keyboard {
            keyboardOnScreen = nil
        }
        guard keyboardOnScreen != nil else { return }
        // Its views must not be removed while the system is still dismissing them.
        DispatchQueue.main.async {
            releasePresentations()
        }
    }

    private static func remove(_ keyboard: KeyboardViewController) {
        entries.removeAll { $0.keyboard == nil || $0.keyboard === keyboard }
    }

    /// Has every keyboard left behind let go of what it shows and types with.
    private static func releasePresentations() {
        let keyboards = entries.compactMap(\.keyboard)
        entries.removeAll()
        for keyboard in keyboards {
            keyboard.releasePresentation()
        }
    }
}
