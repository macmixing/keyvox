import UIKit

/// The split keyboard: on the inner display of an open foldable iPhone in landscape the keys sit
/// in two halves, one under each thumb, until the user pinches them together with two fingers, and
/// split again when the user spreads two fingers apart. The keyboard remembers which, across fields
/// and apps.
extension KeyboardViewController {
    /// Whether the keyboard may split where it is now, and whether it is split.
    var splitState: KeyboardSplitState {
        KeyboardSplitState.resolve(
            display: display,
            isLandscape: isLandscape,
            isEnabled: appSettingsStore.isSplitKeyboardEnabled,
            isActive: appSettingsStore.isSplitKeyboardActive
        )
    }

    /// Splits the keyboard, or joins it, as two fingers on the keys asked, with the light haptic a
    /// change of typing language plays, and remembers it.
    func handleSplitGesture(_ gesture: KeyboardSplitGesture) {
        let state = splitState
        let split = gesture.kind == .spread
        guard state.canSplit, state.isSplit != split else { return }
        appSettingsStore.setSplitKeyboardActive(split)
        interactionHaptics.emitLightIfEnabled()
        splitGestureBeingShown = gesture
        updateUI()
        splitGestureBeingShown = nil
    }
}
