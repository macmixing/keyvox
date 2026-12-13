import UIKit

/// The split keyboard on the key grid.
///
/// Where the keyboard may split (`KeyboardSplitState`), the page showing is one built to split
/// (`KeyboardKeyGridPage`), and its keys, the toolbar's slots above them, and the space bar's
/// language code follow the split. Two fingers spreading apart across the keys ask for the split
/// and two pinching together for the join (`KeyboardSplitGestureDetector`); the fingers type
/// nothing, hold no key, and open nothing once they have, and the bubbles of the keys under them
/// go as soon as they start to move apart or together.
///
/// A second finger's landing types the character the first holds, so two thumbs type in order.
/// Two fingers that may be starting the gesture look the same at that moment, so there the
/// character is held back instead and typed as soon as either finger lifts or another lands,
/// which keeps overlapping taps typing the same text in the same order; when the fingers turn out
/// to be splitting or joining the keyboard, it is dropped.
extension KeyboardKeyGridView {
    /// A character settled as typed while its finger is still down, with the finger it came from.
    struct HeldBackCharacter {
        let kind: KeyboardKeyKind
        let session: KeyboardKeyTouchSession
        /// Whether the character was picked from a held key's popup.
        let isHeldKeyChoice: Bool
    }

    /// Lays the keys out as `state` says, with no animation: on a page built to split where the
    /// keyboard may, split or joined, and otherwise on the page every other display shows.
    func setSplitState(_ state: KeyboardSplitState) {
        guard state != splitState else { return }
        let couldSplit = splitState.canSplit
        splitState = state
        if state.canSplit != couldSplit {
            // A page that may split is built to, so the page showing changes.
            showPage()
        } else {
            cancelAllTouches()
            currentPage?.setSplit(state.isSplit)
            showLanguageCode()
        }
        currentPage.map { $0.showDuplicateKeys($0.isSplit) }
        setNeedsLayout()
    }

    /// Puts the toolbar's ten slots over the halves while split, five and five, and side by side
    /// otherwise.
    func layoutTopRowReferences() {
        guard let lastLeftSlot = topRowKeyView(for: .lastBeforeSplit) else { return }
        let gap = splitState.isSplit
            ? KeyboardSplitGeometry.toolbarMiddleGap(gridWidth: bounds.width)
            : UIStackView.spacingUseDefault
        setTopRowReferenceSpacing(gap, after: lastLeftSlot)
    }

    /// Where a key press counts as having landed, for the engine that weighs taps against the
    /// letter keys: where the finger was, on its key. A tap on the second copy of a key the split
    /// shows twice counts as the same tap on the first copy, the one the engine knows.
    func typedPlace(of session: KeyboardKeyTouchSession) -> (location: CGPoint, keyFrame: CGRect) {
        guard let keyView = session.keyView else {
            return (session.activationLocation, .null)
        }
        let frame = keyView.convert(keyView.bounds, to: self)
        guard let original = currentPage?.keyView(duplicatedBy: keyView) else {
            return (session.activationLocation, frame)
        }
        let originalFrame = original.convert(original.bounds, to: self)
        return (
            CGPoint(
                x: session.activationLocation.x + originalFrame.minX - frame.minX,
                y: session.activationLocation.y + originalFrame.minY - frame.minY
            ),
            originalFrame
        )
    }

    // MARK: - Two-finger gesture

    /// Follows a landing finger for the split gesture. Returns true when it and the one finger
    /// already down may be starting the gesture, so the character that finger holds is held back
    /// instead of typed.
    func beginSplitGestureWatch(for touch: UITouch) -> Bool {
        guard splitState.canSplit else { return false }
        // Fingers already swiping a word, steering the cursor, or choosing from a held key's
        // popup are not starting the gesture, and neither is a finger joining them. Nor is a
        // finger landing on delete, which deletes as it lands, so the character the finger
        // already down holds goes in before it.
        if spaceTrackpadController.isActive || heldKeyController.hasOpened
            || touchSessions.values.contains(where: \.isSwipe)
            || keyView(at: touch.location(in: self))?.model.kind == .delete {
            splitGestureDetector.suspendUntilFingersLift()
        }
        splitGestureDetector.touchBegan(
            ObjectIdentifier(touch),
            at: touch.location(in: self),
            time: touch.timestamp
        )
        return splitGestureDetector.isWatching
    }

    /// Follows a moving finger for the split gesture. Returns true when the two fingers have just
    /// split or joined the keyboard: every key they held has let go, typing nothing.
    func followSplitGesture(of touch: UITouch) -> Bool {
        guard splitState.canSplit else { return false }
        if spaceTrackpadController.isActive || heldKeyController.hasOpened {
            endSplitGestureWatchForTyping()
            return false
        }
        let hadStarted = splitGestureDetector.hasStarted
        guard let gesture = splitGestureDetector.touchMoved(
            ObjectIdentifier(touch),
            to: touch.location(in: self),
            pitch: bounds.width / KeyboardSplitGeometry.standardRowUnits
        ) else {
            if splitGestureDetector.hasStarted, hadStarted == false {
                hideKeyBubblesForSplitGesture()
            }
            return false
        }
        releaseKeysForSplitGesture()
        onSplitGesture?(gesture)
        return true
    }

    /// Ends the watch because the fingers down are typing after all, as when a held key's popup
    /// opens, Compact Keys open, or the space bar becomes a trackpad, and types the characters
    /// held back for them.
    func endSplitGestureWatchForTyping() {
        splitGestureDetector.suspendUntilFingersLift()
        typeHeldBackCharacters()
    }

    /// Forgets a finger that lifted or was cancelled, typing first the characters held back for
    /// it and the finger beside it, which were typing after all.
    func endSplitGestureWatch(for touch: UITouch) {
        typeHeldBackCharacters()
        splitGestureDetector.touchEnded(ObjectIdentifier(touch))
    }

    /// Settles the characters still held down as typed, as a second finger's landing does, but
    /// keeps them back until the fingers show whether they are typing.
    func holdBackPendingCharacters() {
        heldBackCharacters += settlePendingCharacters()
    }

    /// Types the characters held back, in the order their fingers landed.
    func typeHeldBackCharacters() {
        guard heldBackCharacters.isEmpty == false else { return }
        let characters = heldBackCharacters
        heldBackCharacters.removeAll()
        characters.forEach(type)
    }

    /// Takes away the bubbles of the keys under two fingers that have started to split or join the
    /// keyboard, and the held key's popup still to open, well before the fingers make the gesture,
    /// so only the keys show as they move. The keys still type as they would if the fingers turn
    /// out to be typing, and until the watch ends no bubble or popup shows again (`showPopup`).
    private func hideKeyBubblesForSplitGesture() {
        dismissPopup(ownedBy: popupOwnerKeyView)
        cancelHeldKey()
    }

    /// Lets go of every key the fingers of the split gesture held, so none types, repeats, opens a
    /// popup, steers the cursor, or looks pressed, and drops the characters held back for them.
    /// The globe's touch stays with the system, which follows it to its lift.
    private func releaseKeysForSplitGesture() {
        heldBackCharacters.removeAll()
        let systemSessions = touchSessions.filter { $0.value.kind == .nextKeyboard }
        resetInteractionState()
        systemSessions.values.forEach { $0.showsPressed = false }
        touchSessions = systemSessions
    }
}
