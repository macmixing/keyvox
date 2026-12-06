/// Putting a button into a chosen empty space, taking one off, and replacing one. None of these
/// moves any other button.
nonisolated extension KeyboardToolbarLayout {
    /// The space `button` would start in when put at the empty `space`, or nil when it does not fit.
    /// A one-space button fits any empty space. A two-space button takes that space and the one to
    /// its right when both are free, or else that space and the one to its left; the spaces it
    /// already takes count as free.
    func startSpace(placing button: KeyboardToolbarButton, at space: Int) -> Int? {
        let isFree: (Int) -> Bool = { candidate in
            guard (0..<Self.spaceCount).contains(candidate) else { return false }
            let occupant = self.button(at: candidate)
            return occupant == nil || occupant == button
        }
        guard self.button(at: space) == nil, isFree(space) else { return nil }
        guard spaceCount(of: button) > 1 else { return space }
        if isFree(space + 1) { return space }
        if isFree(space - 1) { return space - 1 }
        return nil
    }

    /// The layout with `button` put at the empty `space`, whether it comes from off the toolbar or
    /// from another space; nil when it does not fit there.
    func placing(_ button: KeyboardToolbarButton, at space: Int) -> KeyboardToolbarLayout? {
        guard let start = startSpace(placing: button, at: space) else { return nil }
        var updated = startSpaces
        updated[button] = start
        return KeyboardToolbarLayout(validStartSpaces: updated, microphoneStyle: microphoneStyle)
    }

    /// The layout without `button`; nil when it is required or already off the toolbar.
    func removing(_ button: KeyboardToolbarButton) -> KeyboardToolbarLayout? {
        guard button.isRequired == false, contains(button) else { return nil }
        var updated = startSpaces
        updated[button] = nil
        return KeyboardToolbarLayout(validStartSpaces: updated, microphoneStyle: microphoneStyle)
    }

    /// The layout with the one-space `button`, which is off the toolbar, put in `space` in place of
    /// the button there, which leaves the toolbar; nil when that button is required or `button`
    /// cannot take its place.
    func replacingButton(at space: Int, with button: KeyboardToolbarButton) -> KeyboardToolbarLayout? {
        guard spaceCount(of: button) == 1, contains(button) == false,
              let replaced = self.button(at: space), replaced.isRequired == false else {
            return nil
        }
        var updated = startSpaces
        updated[replaced] = nil
        updated[button] = space
        return KeyboardToolbarLayout(validStartSpaces: updated, microphoneStyle: microphoneStyle)
    }
}
