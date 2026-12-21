import Combine
import SwiftUI

/// Owns the state of the Toolbar screen: the layout it shows, what is selected, the message in its
/// panel, the gallery and its highlighted space, replacing on a full toolbar, a guided visit's
/// request to add one button, and which buttons are marked New during this visit. Every change is
/// saved to the settings store the moment it happens, with its haptic and VoiceOver announcement.
@MainActor
final class KeyboardToolbarEditor: ObservableObject {
    @Published private(set) var layout: KeyboardToolbarLayout {
        didSet { forgetNewButtonsOnToolbar() }
    }
    @Published private(set) var selection: KeyboardToolbarButton?
    @Published private(set) var message: KeyboardToolbarMessage?
    /// The button waiting to take another's place on a full toolbar.
    @Published private(set) var replacement: KeyboardToolbarButton? {
        didSet {
            if replacement == nil {
                isReplacementGuided = false
            }
        }
    }
    /// Whether the replacement under way is a guided visit's request (`addGuided(_:)`), which only
    /// choosing the button to replace, Cancel, or leaving the screen ends.
    private(set) var isReplacementGuided = false
    @Published var isGalleryPresented = false
    /// The empty space the gallery's next button goes to.
    @Published private(set) var highlightedSpace: Int?
    @Published var gallerySearchText = ""
    /// What the gallery's chosen chip shows.
    @Published private(set) var galleryFilter = KeyboardToolbarGalleryFilter.all
    /// The tile whose details are open in the gallery.
    @Published private(set) var galleryDetails: KeyboardToolbarButton?
    /// The button being held below the tray, where letting go would remove it.
    @Published private(set) var buttonHeldBelowTray: KeyboardToolbarButton?
    @Published private(set) var effects = KeyboardToolbarEffects()
    /// The buttons marked New during this visit to the screen (`KeyboardToolbarNewButtons`). A
    /// button leaves for good once it is on the toolbar, and every one leaves when the screen goes
    /// away.
    @Published private(set) var newButtons: Set<KeyboardToolbarButton> = []
    /// Whether a button is being dragged; a layout from another device waits until it is dropped.
    private(set) var isDragging = false

    private let settingsStore: AppSettingsStore
    private let defaults: UserDefaults
    private let haptics: any AppHapticsEmitting
    private let motion: () -> KeyboardToolbarMotion
    /// The buttons the current update adds.
    private let buttonsAddedInThisUpdate: Set<KeyboardToolbarButton>
    private var pendingRemoteLayout: KeyboardToolbarLayout?
    private var cancellables = Set<AnyCancellable>()

    init(
        settingsStore: AppSettingsStore,
        defaults: UserDefaults,
        haptics: any AppHapticsEmitting,
        motion: @escaping () -> KeyboardToolbarMotion,
        buttonsAddedInThisUpdate: Set<KeyboardToolbarButton> = KeyboardToolbarNewButtons.addedInThisUpdate
    ) {
        self.settingsStore = settingsStore
        self.defaults = defaults
        self.haptics = haptics
        self.motion = motion
        self.buttonsAddedInThisUpdate = buttonsAddedInThisUpdate
        layout = settingsStore.keyboardToolbarLayout

        settingsStore.$keyboardToolbarLayout
            .sink { [weak self] layout in self?.storeChanged(to: layout) }
            .store(in: &cancellables)
    }

    var isReplacing: Bool { replacement != nil }
    /// The buttons marked New, in catalog order.
    var newGalleryButtons: [KeyboardToolbarButton] {
        KeyboardToolbarButton.galleryButtons.filter(newButtons.contains)
    }
    var isDefaultLayout: Bool { layout == startingLayout }

    /// The layout Reset restores.
    private var startingLayout: KeyboardToolbarLayout {
        .starting(isLeftHanded: settingsStore.leftHandedKeyboardLayoutEnabled)
    }

    // MARK: Taps on the preview

    /// A tap on a button, in the space `space` of those it takes.
    func tapButton(_ button: KeyboardToolbarButton, atSpace space: Int) {
        if isGalleryPresented {
            closeGallery()
        } else if isReplacing {
            replaceButton(at: space)
        } else {
            change {
                message = nil
                selection = selection == button ? nil : button
            }
        }
    }

    func tapEmptySpace(_ space: Int) {
        if isReplacing {
            cancelUnguidedReplacing()
        } else if isGalleryPresented {
            guard highlightedSpace != space else { return }
            change {
                highlightedSpace = space
                galleryDetails = nil
            }
            haptics.selection()
        } else {
            openGallery(at: space)
        }
    }

    /// A tap on the empty part of the row, or anywhere else outside the gallery while it is open.
    func tapBackground() {
        if isGalleryPresented {
            closeGallery()
        } else if isReplacing {
            cancelUnguidedReplacing()
        } else {
            change {
                selection = nil
                message = nil
            }
        }
    }

    // MARK: Moving, microphone style, and removing

    /// Whether the microphone can use `style` in the current toolbar layout.
    func canChooseMicrophoneStyle(_ style: KeyboardToolbarMicrophoneStyle) -> Bool {
        layout.settingMicrophoneStyle(style) != nil
    }

    /// Switches the microphone button to `style` when it fits, saving immediately.
    func chooseMicrophoneStyle(_ style: KeyboardToolbarMicrophoneStyle) {
        guard layout.microphoneStyle != style,
              let updated = layout.settingMicrophoneStyle(style) else {
            return
        }
        change(motion().move) {
            message = nil
            layout = updated
        }
        haptics.selection()
    }

    /// Whether `button` can move one space, `step` being 1 to the right or -1 to the left.
    func canMove(_ button: KeyboardToolbarButton, by step: Int) -> Bool {
        layout.stepping(button, by: step) != nil
    }

    /// Moves `button` one space, `step` being 1 to the right or -1 to the left. It and any button
    /// it trades places with slide at the same time, the moving one drawn over the others.
    func move(_ button: KeyboardToolbarButton, by step: Int) {
        guard let moved = layout.stepping(button, by: step) else { return }
        change(motion().move) {
            message = nil
            effects.arrowMovingButton = button
            layout = moved
        }
        haptics.selection()
        announce(KeyboardToolbarCopy.moved(button.name, to: spaceNumbers(of: button)))
    }

    func remove(_ button: KeyboardToolbarButton) {
        guard let spaces = layout.spaces(of: button), let removed = layout.removing(button) else { return }
        let isFirstRemoval = defaults.bool(forKey: UserDefaultsKeys.App.hasRemovedKeyboardToolbarButton) == false
        change(motion().remove) {
            message = nil
            if selection == button {
                selection = nil
            }
            layout = removed
            if isFirstRemoval {
                effects.glow(spaces)
            }
        }
        defaults.set(true, forKey: UserDefaultsKeys.App.hasRemovedKeyboardToolbarButton)
        haptics.light()
        announce(KeyboardToolbarCopy.removed(button.name))
    }

    // MARK: Dragging

    var canDrag: Bool {
        isReplacing == false && isGalleryPresented == false
    }

    func beginDrag() {
        isDragging = true
        haptics.medium()
    }

    /// What letting `button` go at `drop` would do to the layout, or nil when it would not move.
    func layout(dropping button: KeyboardToolbarButton, at drop: KeyboardToolbarDrop) -> KeyboardToolbarLayout? {
        guard case let .startSpace(space) = drop,
              case let .moved(moved) = layout.moving(button, toStartSpace: space) else {
            return nil
        }
        return moved
    }

    /// The drag moved over another place the button could land.
    func dragTargetChanged() {
        haptics.selection()
    }

    func dragMoved(_ button: KeyboardToolbarButton, to drop: KeyboardToolbarDrop) {
        let held = drop == .belowTray ? button : nil
        guard buttonHeldBelowTray != held else { return }
        change {
            buttonHeldBelowTray = held
        }
    }

    func endDrag(_ button: KeyboardToolbarButton, at drop: KeyboardToolbarDrop) {
        isDragging = false
        let layoutBeforeDrop = layout
        if buttonHeldBelowTray != nil {
            change {
                buttonHeldBelowTray = nil
            }
        }
        switch drop {
        case .belowTray:
            if button.isRequired {
                refuse(button, message: .staysOnToolbar(button), shakes: false)
            } else {
                remove(button)
            }
        case .outside:
            refuse(button, message: nil, shakes: true)
        case .startSpace(let space):
            switch layout.moving(button, toStartSpace: space) {
            case .moved(let moved):
                change(motion().move) {
                    message = nil
                    layout = moved
                }
                haptics.light()
                announce(KeyboardToolbarCopy.moved(button.name, to: spaceNumbers(of: button)))
            case .stays:
                break
            case .refused(.twoSpaceButtonNotBeside(let twoSpaceButton)):
                refuse(button, message: .twoSpaceButtonNotBeside(twoSpaceButton), shakes: true)
            case .refused(.notOffered):
                refuse(button, message: nil, shakes: true)
            }
        }
        let pendingRemoteLayout = self.pendingRemoteLayout
        self.pendingRemoteLayout = nil
        if layout == layoutBeforeDrop, let pendingRemoteLayout {
            showRemoteLayout(pendingRemoteLayout)
        }
    }

    // MARK: Gallery

    /// Opens the gallery for the empty `space`, or for the first empty space on screen.
    func openGallery(at space: Int? = nil) {
        change {
            selection = nil
            message = nil
            replacement = nil
            galleryDetails = nil
            highlightedSpace = space ?? layout.emptySpaces.first
        }
        isGalleryPresented = true
    }

    func closeGallery() {
        isGalleryPresented = false
    }

    /// The gallery went away, by its Done button, a drag, or a tap outside it.
    func galleryDidClose() {
        change {
            highlightedSpace = nil
            galleryDetails = nil
        }
    }

    func chooseGalleryFilter(_ filter: KeyboardToolbarGalleryFilter) {
        gallerySearchText = ""
        galleryDetails = nil
        galleryFilter = filter
    }

    func gallerySearchChanged() {
        galleryDetails = nil
    }

    func tapTile(_ button: KeyboardToolbarButton) {
        haptics.selection()
        change {
            galleryDetails = galleryDetails == button ? nil : button
        }
    }

    /// Whether `button` fits the highlighted space, as a new button or moved from where it is.
    func fitsHighlightedSpace(_ button: KeyboardToolbarButton) -> Bool {
        guard let highlightedSpace,
              let start = layout.startSpace(placing: button, at: highlightedSpace) else {
            return false
        }
        return layout.startSpaces[button] != start
    }

    /// Whether `Add to Toolbar` does anything for `button`: it fits the highlighted space, or the
    /// toolbar is full and a one-space button can take another's place.
    func canAdd(_ button: KeyboardToolbarButton) -> Bool {
        highlightedSpace == nil ? layout.spaceCount(of: button) == 1 : fitsHighlightedSpace(button)
    }

    func addFromGallery(_ button: KeyboardToolbarButton) {
        guard layout.contains(button) == false, canAdd(button) else { return }
        guard let highlightedSpace else {
            // A full toolbar: the user chooses which button the new one replaces.
            closeGallery()
            change {
                replacement = button
            }
            announce(KeyboardToolbarCopy.replacePrompt(button.name))
            return
        }
        place(button, at: highlightedSpace, announcement: KeyboardToolbarCopy.added)
    }

    func moveHere(_ button: KeyboardToolbarButton) {
        guard layout.contains(button), let highlightedSpace, fitsHighlightedSpace(button) else { return }
        place(button, at: highlightedSpace, announcement: KeyboardToolbarCopy.moved)
    }

    private func place(
        _ button: KeyboardToolbarButton,
        at space: Int,
        announcement: (String, [Int]) -> String
    ) {
        guard let placed = layout.placing(button, at: space) else { return }
        let nextSpace = placed.emptySpaces.first
        change(motion().move) {
            galleryDetails = nil
            // The button pops into its space rather than sliding there.
            effects.arrivals[button, default: 0] += 1
            layout = placed
            if let spaces = placed.spaces(of: button) {
                effects.glow(spaces)
            }
            highlightedSpace = nextSpace
        }
        haptics.light()
        announce(announcement(button.name, spaceNumbers(of: button)))
        if nextSpace == nil {
            closeGallery()
        }
    }

    // MARK: Replacing

    func cancelReplacing() {
        change {
            replacement = nil
        }
    }

    /// A tap that is not on a button that can be replaced ends the replacement, unless a guided
    /// visit asked for it, which such a tap leaves as it is.
    private func cancelUnguidedReplacing() {
        guard isReplacementGuided == false else { return }
        cancelReplacing()
    }

    /// Puts the waiting button in the place of the one at `space`. A guided visit's button is then
    /// selected, which shows its details.
    private func replaceButton(at space: Int) {
        guard let replacement,
              let replaced = layout.button(at: space),
              let updated = layout.replacingButton(at: space, with: replacement) else {
            cancelUnguidedReplacing()
            return
        }
        let isGuided = isReplacementGuided
        change(motion().move) {
            self.replacement = nil
            effects.arrivals[replacement, default: 0] += 1
            layout = updated
            if isGuided {
                selection = replacement
            }
        }
        haptics.light()
        announce(KeyboardToolbarCopy.replaced(replaced.name, with: replacement.name))
    }

    // MARK: Guided visit

    /// A guided visit asks for the one-space `button` on the toolbar, the person having chosen to
    /// add it before the screen opened. Already there, it is selected. With an empty space, it
    /// goes into the first one and is selected. On a full toolbar, the person chooses which button
    /// it replaces.
    func addGuided(_ button: KeyboardToolbarButton) {
        if layout.contains(button) {
            change {
                replacement = nil
                message = nil
                selection = button
            }
        } else if let space = layout.emptySpaces.first {
            guard let placed = layout.placing(button, at: space) else { return }
            closeGallery()
            change(motion().move) {
                replacement = nil
                message = nil
                // The button pops into its space rather than sliding there.
                effects.arrivals[button, default: 0] += 1
                layout = placed
                if let spaces = placed.spaces(of: button) {
                    effects.glow(spaces)
                }
                selection = button
            }
            haptics.light()
            announce(KeyboardToolbarCopy.added(button.name, to: spaceNumbers(of: button)))
        } else if isReplacementGuided == false || replacement != button {
            closeGallery()
            change {
                selection = nil
                message = nil
                replacement = button
                isReplacementGuided = true
            }
            announce(KeyboardToolbarCopy.guidedReplacePrompt(button.name))
        }
    }

    // MARK: Reset

    func reset() {
        change(motion().reset) {
            selection = nil
            message = nil
            replacement = nil
            layout = startingLayout
        }
        haptics.success()
        announce(KeyboardToolbarCopy.resetAnnouncement)
    }

    // MARK: Screen

    /// The screen appeared: the buttons the current update adds that this device has not shown as
    /// new and that are off the toolbar are marked New for this visit, and every button the update
    /// adds is saved as shown, so the next visit marks none.
    func screenDidAppear() {
        guard buttonsAddedInThisUpdate.isEmpty == false else { return }
        let shown = defaults.string(forKey: UserDefaultsKeys.App.shownNewKeyboardToolbarButtons)
        newButtons = KeyboardToolbarNewButtons.newButtons(
            added: buttonsAddedInThisUpdate,
            shownRawValue: shown,
            layout: layout
        )
        defaults.set(
            KeyboardToolbarNewButtons.rawValue(showing: buttonsAddedInThisUpdate, in: shown),
            forKey: UserDefaultsKeys.App.shownNewKeyboardToolbarButtons
        )
    }

    /// Nudges the leftmost button once to show that buttons move, unless the user is already
    /// interacting with the toolbar.
    func showMoveHint() {
        guard isDragging == false,
              selection == nil,
              isGalleryPresented == false,
              isReplacing == false,
              let leftmost = layout.startSpaces.min(by: { $0.value < $1.value })?.key else {
            return
        }
        effects.nudges[leftmost, default: 0] += 1
    }

    /// The screen went away: the gallery closes and forgets its search and chip, and no button is
    /// marked New any more.
    func screenDidDisappear() {
        closeGallery()
        gallerySearchText = ""
        galleryFilter = .all
        replacement = nil
        newButtons = []
    }

    // MARK: VoiceOver

    /// Where `button` is among the spaces, counted from 1 at the left.
    func spaceNumbers(of button: KeyboardToolbarButton) -> [Int] {
        (layout.spaces(of: button) ?? 0..<0).map { $0 + 1 }
    }

    // MARK: Private

    /// Makes `changes` in one animated step, so the preview and the panel move together, then saves
    /// the layout if it changed. Without a motion of its own, the panel's resize animates it.
    private func change(_ animation: Animation? = nil, _ changes: () -> Void) {
        let previousLayout = layout
        withAnimation(animation ?? motion().panelHeight, changes)
        if layout != previousLayout, settingsStore.keyboardToolbarLayout != layout {
            settingsStore.keyboardToolbarLayout = layout
        }
    }

    /// A button marked New that is now on the toolbar, by any change, is no longer new; the New chip
    /// goes with the last one, leaving the gallery on All.
    private func forgetNewButtonsOnToolbar() {
        let onToolbar = newButtons.filter(layout.contains)
        guard onToolbar.isEmpty == false else { return }
        newButtons.subtract(onToolbar)
        if newButtons.isEmpty, galleryFilter == .new {
            galleryFilter = .all
        }
    }

    private func refuse(_ button: KeyboardToolbarButton, message: KeyboardToolbarMessage?, shakes: Bool) {
        if shakes {
            effects.shakes[button, default: 0] += 1
        }
        haptics.warning()
        if let message {
            show(message)
        }
    }

    private func show(_ message: KeyboardToolbarMessage) {
        change {
            self.message = message
        }
        announce(message.text)
    }

    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }

    /// The store's layout changed. A change this editor did not make came from another device.
    private func storeChanged(to updated: KeyboardToolbarLayout) {
        if isDragging {
            pendingRemoteLayout = updated == layout ? nil : updated
            return
        }
        guard updated != layout else { return }
        showRemoteLayout(updated)
    }

    /// Shows a layout from another device. It ends a replacement under way, except a guided
    /// visit's, which carries on in the new layout: its button is selected if the layout brought
    /// it, goes into an empty space if the layout has one, and otherwise still waits for the
    /// person to choose the button it replaces.
    private func showRemoteLayout(_ updated: KeyboardToolbarLayout) {
        guard updated != layout else { return }
        let guidedButton = isReplacementGuided ? replacement : nil
        withAnimation(motion().remoteChange) {
            if let selection, updated.contains(selection) == false {
                self.selection = nil
            }
            if guidedButton == nil {
                replacement = nil
            }
            layout = updated
            effects.remoteChanges += 1
            if isGalleryPresented, highlightedSpace.map({ updated.button(at: $0) != nil }) ?? true {
                highlightedSpace = updated.emptySpaces.first
            }
        }
        if let guidedButton {
            // The store is still taking this layout, so a button placed now would be overwritten.
            Task { @MainActor [weak self] in
                guard let self, isReplacementGuided, replacement == guidedButton else { return }
                addGuided(guidedButton)
            }
        }
    }
}
