/// Where a button on the toolbar may move, by dragging or one step at a time. A button goes to any
/// spaces that are empty or hold buttons it covers whole, and those buttons go to the spaces it
/// left, in the same order. A button that would cover only part of a two-space button trades
/// places with it only as its neighbor, the two changing sides. Nothing else ever moves.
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
        /// The button would cover part of this two-space button, which is not beside it.
        case twoSpaceButtonNotBeside(KeyboardToolbarButton)
    }

    /// What moving `button` so that it starts at `target` does.
    func moving(_ button: KeyboardToolbarButton, toStartSpace target: Int) -> MoveOutcome {
        guard let current = startSpaces[button],
              target >= 0, target + button.spaceCount <= Self.spaceCount else {
            return .refused(.notOffered)
        }
        guard target != current else { return .stays }
        let left = current..<(current + button.spaceCount)
        let taken = target..<(target + button.spaceCount)
        let occupants = Set(taken.compactMap { self.button(at: $0) }).subtracting([button])
        var updated = startSpaces
        updated[button] = target

        if let partlyCovered = occupants.first(where: { occupant in
            spaces(of: occupant).map { $0.allSatisfy(taken.contains) } != true
        }) {
            guard occupants.count == 1, let neighbor = spaces(of: partlyCovered) else {
                return .refused(.twoSpaceButtonNotBeside(partlyCovered))
            }
            if neighbor.lowerBound == left.upperBound {
                updated[partlyCovered] = current
                updated[button] = current + partlyCovered.spaceCount
            } else if neighbor.upperBound == left.lowerBound {
                updated[button] = neighbor.lowerBound
                updated[partlyCovered] = neighbor.lowerBound + button.spaceCount
            } else {
                return .refused(.twoSpaceButtonNotBeside(partlyCovered))
            }
            return .moved(KeyboardToolbarLayout(validStartSpaces: updated))
        }

        let newlyTaken = taken.filter { left.contains($0) == false }
        let vacated = left.filter { taken.contains($0) == false }
        for occupant in occupants {
            guard let start = startSpaces[occupant], let index = newlyTaken.firstIndex(of: start) else {
                return .refused(.notOffered)
            }
            updated[occupant] = vacated[index]
        }
        guard let moved = KeyboardToolbarLayout(startSpaces: updated) else { return .refused(.notOffered) }
        return .moved(moved)
    }

    /// The layout after `button` moves one space, `spaces` being 1 to the right or -1 to the left;
    /// nil when it cannot go further that way.
    func stepping(_ button: KeyboardToolbarButton, by spaces: Int) -> KeyboardToolbarLayout? {
        guard let current = startSpaces[button],
              case let .moved(layout) = moving(button, toStartSpace: current + spaces) else {
            return nil
        }
        return layout
    }
}
