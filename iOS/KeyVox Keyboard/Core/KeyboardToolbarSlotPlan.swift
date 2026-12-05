/// Where the toolbar's buttons sit over the ten slots above the keys, for the user's toolbar layout
/// and hand setting: each one-space button's slot, the two slots the Vibes button spans, and the
/// slot the microphone starts in. A button off the toolbar has no slot.
struct KeyboardToolbarSlotPlan: Equatable {
    /// The slot of each one-space button on the toolbar.
    let singleKeySlots: [KeyboardToolbarButton: KeyboardTopRowAccessorySlot]
    /// The first and last slots the Vibes button spans, or nil while it is off the toolbar.
    let vibesLeadingSlot: KeyboardTopRowAccessorySlot?
    let vibesTrailingSlot: KeyboardTopRowAccessorySlot?
    /// The first of the microphone's two slots.
    let microphoneLeadingSlot: KeyboardTopRowAccessorySlot
    /// The slot the Settings button and the Cancel button that takes its place share.
    let settingsSlot: KeyboardTopRowAccessorySlot

    init(layout: KeyboardToolbarLayout, isLeftHanded: Bool) {
        let order = KeyboardToolbarScreenOrder(isLeftHanded: isLeftHanded)
        let slots: (KeyboardToolbarButton) -> ClosedRange<KeyboardTopRowAccessorySlot>? = { button in
            guard let columns = order.columns(of: button, in: layout),
                  let first = KeyboardTopRowAccessorySlot(rawValue: columns.lowerBound),
                  let last = KeyboardTopRowAccessorySlot(rawValue: columns.upperBound - 1) else {
                return nil
            }
            return first...last
        }
        var singleKeySlots: [KeyboardToolbarButton: KeyboardTopRowAccessorySlot] = [:]
        for button in KeyboardToolbarButton.allCases where button.spaceCount == 1 {
            singleKeySlots[button] = slots(button)?.lowerBound
        }
        self.singleKeySlots = singleKeySlots
        let vibesSlots = slots(.vibes)
        vibesLeadingSlot = vibesSlots?.lowerBound
        vibesTrailingSlot = vibesSlots?.upperBound
        microphoneLeadingSlot = KeyboardTopRowAccessorySlot(rawValue: order.microphoneColumns.lowerBound) ?? .nine
        settingsSlot = singleKeySlots[.settings] ?? .one
    }
}

extension KeyboardTopRowAccessorySlot: Comparable {
    static func < (lhs: KeyboardTopRowAccessorySlot, rhs: KeyboardTopRowAccessorySlot) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
