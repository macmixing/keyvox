/// Where a button on the toolbar may move, by dragging or one step at a time. A one-space button
/// goes to any empty space, or trades places with another one-space button. The two-space button
/// goes to any two side-by-side spaces, and what was there goes to the space or spaces it left, in
/// the same order. A one-space button and the two-space button trade only as neighbors, changing
/// sides. Nothing else ever moves.
nonisolated extension KeyboardToolbarLayout {
    enum MoveOutcome: Equatable {
        /// The button moves, giving this layout.
        case moved(KeyboardToolbarLayout)
        /// The target is where the button already is.
        case stays
        case refused(MoveRefusal)
    }

    enum MoveRefusal: Equatable {
        /// The target is not among the toolbar's spaces, or the button is not on the toolbar.
        case notOffered
        /// A one-space button was moved onto the two-space button, which is not beside it.
        case twoSpaceButtonNotBeside(KeyboardToolbarButton)
    }

    /// What moving `button` so that it starts at `target` does.
    func moving(_ button: KeyboardToolbarButton, toStartSpace target: Int) -> MoveOutcome {
        guard let current = startSpaces[button],
              target >= 0, target + button.spaceCount <= Self.spaceCount else {
            return .refused(.notOffered)
        }
        guard target != current else { return .stays }
        var updated = startSpaces

        if button.spaceCount > 1 {
            let left = Set(current..<(current + button.spaceCount))
            let taken = Set(target..<(target + button.spaceCount))
            let vacated = left.subtracting(taken).sorted()
            for (index, space) in taken.subtracting(left).sorted().enumerated() {
                if let displaced = self.button(at: space) {
                    updated[displaced] = vacated[index]
                }
            }
            updated[button] = target
            return .moved(KeyboardToolbarLayout(validStartSpaces: updated))
        }

        guard let occupant = self.button(at: target) else {
            updated[button] = target
            return .moved(KeyboardToolbarLayout(validStartSpaces: updated))
        }
        guard occupant.spaceCount > 1 else {
            updated[button] = target
            updated[occupant] = current
            return .moved(KeyboardToolbarLayout(validStartSpaces: updated))
        }
        guard let occupantSpaces = spaces(of: occupant) else { return .refused(.notOffered) }
        if occupantSpaces.lowerBound == current + 1 {
            updated[occupant] = current
            updated[button] = current + occupant.spaceCount
        } else if occupantSpaces.upperBound == current {
            updated[button] = occupantSpaces.lowerBound
            updated[occupant] = occupantSpaces.lowerBound + 1
        } else {
            return .refused(.twoSpaceButtonNotBeside(occupant))
        }
        return .moved(KeyboardToolbarLayout(validStartSpaces: updated))
    }

    /// The layout after `button` moves one space, `spaces` being 1 toward the microphone or -1
    /// away from it; nil when it cannot go further that way.
    func stepping(_ button: KeyboardToolbarButton, by spaces: Int) -> KeyboardToolbarLayout? {
        guard let current = startSpaces[button],
              case let .moved(layout) = moving(button, toStartSpace: current + spaces) else {
            return nil
        }
        return layout
    }
}
