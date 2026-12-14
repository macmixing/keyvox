import KeyVoxClips
import UIKit

/// The Clips button and its drawer: a tap opens the drawer in the keys' place, the starred clips
/// and Scratch in the user's order, and the button stays on while it is open; a tap on a tile
/// inserts its text exactly as saved and closes the drawer, and a tap on the button closes it. A
/// long press on the button inserts the first of them, Scratch included, without opening the
/// drawer. The
/// keyboard reads the clips only when it needs them and holds none while the drawer is closed.
extension KeyboardViewController {
    @objc
    func handleClipsTap() {
        interactionHaptics.emitLightIfEnabled()
        if isClipsDrawerOpen {
            isClipsDrawerOpen = false
        } else {
            openClipsDrawer()
        }
    }

    /// Inserts the first starred clip or Scratch, with the success haptic; when that has no text it
    /// changes nothing and plays the medium haptic, as a dictation change that cannot apply does.
    @objc
    func handleClipsLongPress(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        guard insertClipText(starredClipsStore.snapshot().firstText) else {
            interactionHaptics.emitMediumIfEnabled()
            return
        }
        interactionHaptics.emitSuccessIfEnabled()
        isClipsDrawerOpen = false
    }

    /// Binds `rootView`'s Clips drawer, showing the clips again when the drawer was open before
    /// the views were built again.
    func configureClipsDrawer(in rootView: KeyboardRootView) {
        let drawerView = rootView.clipsDrawerView
        if isClipsDrawerOpen {
            loadClipsDrawer()
        }
        drawerView.onTap = { [weak self] model in
            self?.insertFromClipsDrawer(model.text)
        }
        drawerView.onMove = { [weak self, weak drawerView] _, _ in
            guard let drawerView else { return }
            self?.starredClipsStore.reorder(drawerView.reorderableClipIDs)
        }
        drawerView.onReorderStep = { [weak self] in
            self?.characterKeyHaptics.emitKeypressIfEnabled()
        }
    }

    func unconfigureClipsDrawer(_ drawerView: KeyboardClipsDrawerView) {
        drawerView.onTap = nil
        drawerView.onMove = nil
        drawerView.onReorderStep = nil
    }

    /// Puts the keys back at once, with no flip, as the keyboard goes away.
    func leaveClipsDrawer() {
        rootContainerView?.closeClipsDrawerAtOnce()
        isClipsDrawerOpen = false
    }

    /// Shows the clips as they stand now in a drawer that is open, as when the user comes back
    /// from changing them in the app.
    func reloadClipsDrawerIfOpen() {
        guard isClipsDrawerOpen else { return }
        loadClipsDrawer()
    }

    private func openClipsDrawer() {
        finishPendingSwipe()
        // A second tap can reopen the drawer before the closing wave finishes clearing it.
        if let drawer = rootContainerView?.clipsDrawerView, !drawer.isHidden {
            drawer.clear()
        }
        loadClipsDrawer()
        isClipsDrawerOpen = true
    }

    private func loadClipsDrawer() {
        rootContainerView?.clipsDrawerView.show(
            KeyboardClipsDrawerView.Content(snapshot: starredClipsStore.snapshot()),
            font: appSettingsStore.pageFont,
            animated: false
        )
    }

    /// Inserts a tapped tile's text as a key types its character and closes the drawer; a tile
    /// with no text, as Scratch is while empty, changes nothing.
    private func insertFromClipsDrawer(_ text: String) {
        guard insertClipText(text) else {
            interactionHaptics.emitMediumIfEnabled()
            return
        }
        characterKeyHaptics.emitKeypressIfEnabled()
        isClipsDrawerOpen = false
    }

    /// Types `text` exactly as saved; false when there is nothing to type.
    private func insertClipText(_ text: String) -> Bool {
        guard text.isEmpty == false else { return false }
        finishPendingSwipe()
        endSwipedWordDeletion()
        dismissRescuedDictation()
        var page = symbolPage
        guard textInputController.handleKeyActivation(.character(text), typesExactly: true, symbolPage: &page) else {
            return false
        }
        handleTypingContextChange()
        return true
    }
}
