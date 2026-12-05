import Combine
import SwiftUI

/// Owns the state of the Toolbar screen: the layout it shows, what is selected, the message in its
/// panel, the gallery and its highlighted space, and replacing on a full toolbar. Every change is
/// saved to the settings store the moment it happens, with its haptic and VoiceOver announcement.
@MainActor
final class KeyboardToolbarEditor: ObservableObject {
    @Published private(set) var layout: KeyboardToolbarLayout
    @Published private(set) var selection: KeyboardToolbarButton?
    @Published private(set) var message: KeyboardToolbarMessage?
    /// The button waiting to take another's place on a full toolbar.
    @Published private(set) var replacement: KeyboardToolbarButton?
    @Published var isGalleryPresented = false
    /// The empty space the gallery's next button goes to.
    @Published private(set) var highlightedSpace: Int?
    @Published var gallerySearchText = ""
    /// The gallery's chosen group chip, or nil for All.
    @Published private(set) var galleryGroup: KeyboardToolbarButtonGroup?
    /// The tile whose details are open in the gallery.
    @Published private(set) var galleryDetails: KeyboardToolbarButton?
    /// The button being held below the tray, where letting go would remove it.
    @Published private(set) var buttonHeldBelowTray: KeyboardToolbarButton?
    @Published private(set) var effects = KeyboardToolbarEffects()
    /// Whether a button is being dragged; a layout from another device waits until it is dropped.
    private(set) var isDragging = false

    private let settingsStore: AppSettingsStore
    private let defaults: UserDefaults
    private let haptics: any AppHapticsEmitting
    private let motion: () -> KeyboardToolbarMotion
    private var pendingRemoteLayout: KeyboardToolbarLayout?
    private var cancellables = Set<AnyCancellable>()

    init(
        settingsStore: AppSettingsStore,
        defaults: UserDefaults,
        haptics: any AppHapticsEmitting,
        motion: @escaping () -> KeyboardToolbarMotion
    ) {
        self.settingsStore = settingsStore
        self.defaults = defaults
        self.haptics = haptics
        self.motion = motion
        layout = settingsStore.keyboardToolbarLayout

        settingsStore.$keyboardToolbarLayout
            .sink { [weak self] layout in self?.storeChanged(to: layout) }
            .store(in: &cancellables)
    }

    var isReplacing: Bool { replacement != nil }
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
            cancelReplacing()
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
            cancelReplacing()
        } else {
            change {
                selection = nil
                message = nil
            }
        }
    }

    // MARK: Moving and removing

    /// Whether `button` can move one space, `step` being 1 to the right or -1 to the left.
    func canMove(_ button: KeyboardToolbarButton, by step: Int) -> Bool {
        layout.stepping(button, by: step) != nil
    }

    /// Moves `button` one space, `step` being 1 to the right or -1 to the left. Nothing shows behind
    /// it on the way: the buttons it sends to other spaces, and the empty-space outlines it passes,
    /// are held out of sight until it has arrived, and then the sent buttons pop into their spaces.
    func move(_ button: KeyboardToolbarButton, by step: Int) {
        guard let moved = layout.stepping(button, by: step),
              let from = layout.spaces(of: button),
              let to = moved.spaces(of: button) else { return }
        let sent = moved.startSpaces.keys.filter { $0 != button && moved.startSpaces[$0] != layout.startSpaces[$0] }
        let moveNumber = effects.arrowMoves + 1
        change(motion().move, {
            message = nil
            effects.arrowMoves = moveNumber
            effects.heldButtons.formUnion(sent)
            effects.heldSpaces.formUnion(min(from.lowerBound, to.lowerBound)..<max(from.upperBound, to.upperBound))
            layout = moved
        }, completion: { [weak self] in
            self?.releaseHeld(afterMove: moveNumber)
        })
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
        if let pendingRemoteLayout {
            self.pendingRemoteLayout = nil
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

    func chooseGalleryGroup(_ group: KeyboardToolbarButtonGroup?) {
        gallerySearchText = ""
        galleryDetails = nil
        galleryGroup = group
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
        highlightedSpace == nil ? button.spaceCount == 1 : fitsHighlightedSpace(button)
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

    private func replaceButton(at space: Int) {
        guard let replacement,
              let replaced = layout.button(at: space),
              let updated = layout.replacingButton(at: space, with: replacement) else {
            cancelReplacing()
            return
        }
        change(motion().move) {
            self.replacement = nil
            effects.arrivals[replacement, default: 0] += 1
            layout = updated
        }
        haptics.light()
        announce(KeyboardToolbarCopy.replaced(replaced.name, with: replacement.name))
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

    /// The screen went away: the gallery closes and forgets its search and chip.
    func screenDidDisappear() {
        closeGallery()
        gallerySearchText = ""
        galleryGroup = nil
        replacement = nil
    }

    // MARK: VoiceOver

    /// Where `button` is among the spaces, counted from 1 at the left.
    func spaceNumbers(of button: KeyboardToolbarButton) -> [Int] {
        (layout.spaces(of: button) ?? 0..<0).map { $0 + 1 }
    }

    // MARK: Private

    /// Makes `changes` in one animated step, so the preview and the panel move together, then saves
    /// the layout if it changed. Without a motion of its own, the panel's resize animates it.
    /// `completion` runs once the animation has fully ended.
    private func change(_ animation: Animation? = nil, _ changes: () -> Void, completion: (() -> Void)? = nil) {
        if let completion {
            withAnimation(animation ?? motion().panelHeight, completionCriteria: .removed, changes, completion: completion)
        } else {
            withAnimation(animation ?? motion().panelHeight, changes)
        }
        if settingsStore.keyboardToolbarLayout != layout {
            settingsStore.keyboardToolbarLayout = layout
        }
    }

    /// The arrow move `moveNumber` has ended. Unless another has started since, the buttons it sent
    /// elsewhere pop into their spaces, the outlines it held show again, and a glow it hid is gone.
    private func releaseHeld(afterMove moveNumber: Int) {
        guard effects.arrowMoves == moveNumber else { return }
        withAnimation(motion().move) {
            for button in effects.heldButtons where layout.contains(button) {
                effects.arrivals[button, default: 0] += 1
            }
            if let glow = effects.glow, effects.heldSpaces.isDisjoint(with: glow.spaces) == false {
                effects.glow = nil
            }
            effects.heldButtons = []
            effects.heldSpaces = []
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
        guard updated != layout else { return }
        if isDragging {
            pendingRemoteLayout = updated
        } else {
            showRemoteLayout(updated)
        }
    }

    private func showRemoteLayout(_ updated: KeyboardToolbarLayout) {
        guard updated != layout else { return }
        withAnimation(motion().remoteChange) {
            if let selection, updated.contains(selection) == false {
                self.selection = nil
            }
            replacement = nil
            layout = updated
            effects.remoteChanges += 1
            if isGalleryPresented, highlightedSpace.map({ updated.button(at: $0) != nil }) ?? true {
                highlightedSpace = updated.emptySpaces.first
            }
        }
    }
}
