/// Where the toolbar's buttons sit over the ten slots above the keys, for the user's toolbar layout:
/// each one-space button's slot, the two slots the Vibes button spans, the microphone's style and
/// slots, and the Settings slot. A button off the toolbar has no slot.
struct KeyboardToolbarSlotPlan: Equatable {
    /// The slot of each one-space accessory button on the toolbar (never Vibes or Microphone).
    let singleKeySlots: [KeyboardToolbarButton: KeyboardTopRowAccessorySlot]
    /// The first and last slots the Vibes button spans, or nil while it is off the toolbar.
    let vibesLeadingSlot: KeyboardTopRowAccessorySlot?
    let vibesTrailingSlot: KeyboardTopRowAccessorySlot?
    /// The first and last slots the microphone spans (equal for one-space styles).
    let microphoneLeadingSlot: KeyboardTopRowAccessorySlot
    let microphoneTrailingSlot: KeyboardTopRowAccessorySlot
    /// The microphone button's shape and size.
    let microphoneStyle: KeyboardToolbarMicrophoneStyle
    /// The slot the Settings button and the Cancel button that takes its place share.
    let settingsSlot: KeyboardTopRowAccessorySlot

    init(layout: KeyboardToolbarLayout) {
        let slots: (KeyboardToolbarButton) -> ClosedRange<KeyboardTopRowAccessorySlot>? = { button in
            guard let spaces = layout.spaces(of: button),
                  let first = KeyboardTopRowAccessorySlot(rawValue: spaces.lowerBound),
                  let last = KeyboardTopRowAccessorySlot(rawValue: spaces.upperBound - 1) else {
                return nil
            }
            return first...last
        }
        var singleKeySlots: [KeyboardToolbarButton: KeyboardTopRowAccessorySlot] = [:]
        for button in KeyboardToolbarButton.allCases where button != .vibes && button != .microphone {
            singleKeySlots[button] = slots(button)?.lowerBound
        }
        self.singleKeySlots = singleKeySlots
        let vibesSlots = slots(.vibes)
        vibesLeadingSlot = vibesSlots?.lowerBound
        vibesTrailingSlot = vibesSlots?.upperBound
        let microphoneSlots = slots(.microphone)
        microphoneStyle = layout.microphoneStyle
        microphoneLeadingSlot = microphoneSlots?.lowerBound ?? .nine
        microphoneTrailingSlot = microphoneSlots?.upperBound
            ?? (layout.microphoneStyle.spaceCount == 1 ? microphoneLeadingSlot : .zero)
        settingsSlot = singleKeySlots[.settings] ?? .one
    }
}

extension KeyboardTopRowAccessorySlot: Comparable {
    static let lastBeforeSplit = Self.five

    static func < (lhs: KeyboardTopRowAccessorySlot, rhs: KeyboardTopRowAccessorySlot) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
