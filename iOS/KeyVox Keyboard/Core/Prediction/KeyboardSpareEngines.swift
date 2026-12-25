import KeyVoxPredictiveKeyboard

/// Keeps the prediction engines of the keyboard that went off screen last for the next one. Every
/// appearance of the keyboard has a controller of its own while the keyboard's process lives on, so the
/// next appearance types with engines that are already loaded and have the user's vocabulary. Keyboards
/// on screen at once, as in two apps, each have engines of their own, and engines are kept only while
/// no keyboard is on screen, so one that is never has more than its own loaded. Engines that failed
/// are let go, so the next keyboard starts over with new ones.
final class KeyboardSpareEngines {
    static let shared = KeyboardSpareEngines()

    private var engines: KeyboardPredictionEngines?
    private var keyboardsOnScreen = 0

    /// The engines kept, if any, for a keyboard coming on screen, now its alone. Call on the main
    /// thread, and `keep(_:)` once that keyboard is off screen.
    func take() -> KeyboardPredictionEngines? {
        keyboardsOnScreen += 1
        defer { engines = nil }
        return engines
    }

    /// Keeps the `engines` of a keyboard that went off screen, once what it still asked of them is
    /// done. Call from any thread.
    func keep(_ engines: KeyboardPredictionEngines) {
        engines.whenDone { [weak self] failed in
            guard let self else { return }
            keyboardsOnScreen -= 1
            if failed == false, keyboardsOnScreen == 0 {
                self.engines = engines
            }
        }
    }
}
