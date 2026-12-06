/// Where a button on the toolbar may move, by dragging or one step at a time. A button moves into
/// the target spaces and slides any buttons in the way toward the spaces it left, keeping their
/// order and moving no other button further than the moving button's width. When the target spaces
/// end partway across a two-space button on the far side, the move is refused with that button;
/// dragging holds whichever side of it the button is already shown on, and stepping jumps across it.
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
        /// The target only partly covers this two-space button on the far side.
        case twoSpaceButtonNotBeside(KeyboardToolbarButton)
    }

    /// What moving `button` so that it starts at `target` does.
    func moving(_ button: KeyboardToolbarButton, toStartSpace target: Int) -> MoveOutcome {
        let buttonWidth = spaceCount(of: button)
        guard let current = startSpaces[button],
              target >= 0, target + buttonWidth <= Self.spaceCount else {
            return .refused(.notOffered)
        }
        guard target != current else { return .stays }

        let taken = target..<(target + buttonWidth)
        let occupants = Set(taken.compactMap { self.button(at: $0) }).subtracting([button])
        var updated = startSpaces
        updated[button] = target

        if target > current {
            // Moving right: slide buttons in the way left toward the spaces `button` left.
            if let partlyCovered = occupants.first(where: { occupant in
                spaces(of: occupant).map { $0.upperBound > taken.upperBound } == true
            }) {
                return .refused(.twoSpaceButtonNotBeside(partlyCovered))
            }

            let candidates = startSpaces
                .filter { $0.key != button && $0.value < taken.upperBound }
                .sorted { $0.value > $1.value }

            var rightEdge = target
            for (other, start) in candidates {
                let otherWidth = spaceCount(of: other)
                let end = start + otherWidth
                if end > rightEdge {
                    let shifted = rightEdge - otherWidth
                    updated[other] = shifted
                    rightEdge = shifted
                } else {
                    break
                }
            }
        } else {
            // Moving left: slide buttons in the way right toward the spaces `button` left.
            if let partlyCovered = occupants.first(where: { occupant in
                spaces(of: occupant).map { $0.lowerBound < taken.lowerBound } == true
            }) {
                return .refused(.twoSpaceButtonNotBeside(partlyCovered))
            }

            let candidates = startSpaces
                .filter { $0.key != button && $0.value + spaceCount(of: $0.key) > taken.lowerBound }
                .sorted { $0.value < $1.value }

            var leftEdge = taken.upperBound
            for (other, start) in candidates {
                if start < leftEdge {
                    updated[other] = leftEdge
                    leftEdge += spaceCount(of: other)
                } else {
                    break
                }
            }
        }

        guard let moved = KeyboardToolbarLayout(startSpaces: updated, microphoneStyle: microphoneStyle) else {
            return .refused(.notOffered)
        }
        return .moved(moved)
    }

    /// The start space to preview or commit while dragging `button` over `target` from a preview
    /// that currently shows `button` at `shownStartSpace`. When `target` lands partway across a
    /// two-space button, keeps `button` on whichever side of that button it is already shown on so
    /// the row never snaps back or jitters as the finger crosses a two-space button.
    func dragStartSpace(
        moving button: KeyboardToolbarButton,
        toStartSpace target: Int,
        currentlyAt shownStartSpace: Int
    ) -> Int? {
        let buttonWidth = spaceCount(of: button)
        guard let current = startSpaces[button],
              target >= 0, target + buttonWidth <= Self.spaceCount else {
            return nil
        }
        switch moving(button, toStartSpace: target) {
        case .moved, .stays:
            return target
        case .refused(.twoSpaceButtonNotBeside(let blocker)):
            guard let blockerSpaces = spaces(of: blocker) else { return nil }
            let leftSide: Int
            let rightSide: Int
            if target > current {
                leftSide = blockerSpaces.lowerBound - buttonWidth
                rightSide = blockerSpaces.upperBound - buttonWidth
            } else {
                leftSide = blockerSpaces.lowerBound
                rightSide = blockerSpaces.upperBound
            }
            return shownStartSpace <= leftSide ? leftSide : rightSide
        case .refused(.notOffered):
            return nil
        }
    }

    /// The layout after `button` moves one space, `spaces` being 1 to the right or -1 to the left;
    /// nil when it cannot go further that way.
    func stepping(_ button: KeyboardToolbarButton, by spaces: Int) -> KeyboardToolbarLayout? {
        guard let current = startSpaces[button], spaces == 1 || spaces == -1 else {
            return nil
        }
        switch moving(button, toStartSpace: current + spaces) {
        case .moved(let layout):
            return layout
        case .refused(.twoSpaceButtonNotBeside(let blocker)):
            guard let blockerSpaces = self.spaces(of: blocker) else { return nil }
            let across = spaces > 0
                ? blockerSpaces.upperBound - spaceCount(of: button)
                : blockerSpaces.lowerBound
            guard case let .moved(layout) = moving(button, toStartSpace: across) else {
                return nil
            }
            return layout
        case .stays, .refused(.notOffered):
            return nil
        }
    }
}
