/// Where the clips of one run in a Clips drawer sit: in one column, each clip on a row of its own,
/// or in two, where a run that leads full width (`leadsFullWidth`) has its first clip on a row of
/// its own and every other clip in pairs, from the leading column to the trailing one and then
/// down. A run can also end on a row of its own (`trailingIndex`), after the others. The order of the clips is the one order the run has; the slots only show it.
public struct ClipGridSlots: Equatable, Hashable, Sendable {
    /// Where one clip sits: its row in the run, its column counted from the leading side, and
    /// whether it fills its row alone.
    public struct Slot: Equatable, Hashable, Sendable {
        public let row: Int
        public let column: Int
        public let fillsRow: Bool

        public init(row: Int, column: Int, fillsRow: Bool) {
            self.row = row
            self.column = column
            self.fillsRow = fillsRow
        }
    }

    /// 1 or 2.
    public let columns: Int
    public let leadsFullWidth: Bool
    /// The run's last place when it sits on a row of its own after the others, as wide as the
    /// run; nil when it sits in its slot like any other.
    public let trailingIndex: Int?

    public init(columns: Int, leadsFullWidth: Bool, trailingIndex: Int? = nil) {
        self.columns = min(max(columns, 1), 2)
        self.leadsFullWidth = leadsFullWidth
        self.trailingIndex = trailingIndex
    }

    /// Where the clip at `index` in the run sits.
    public func slot(at index: Int) -> Slot {
        guard let trailingIndex, index == trailingIndex else { return pairedSlot(at: index) }
        return Slot(row: index > 0 ? pairedSlot(at: index - 1).row + 1 : 0, column: 0, fillsRow: true)
    }

    private func pairedSlot(at index: Int) -> Slot {
        guard columns == 2 else {
            return Slot(row: index, column: 0, fillsRow: true)
        }
        guard leadsFullWidth else {
            return Slot(row: index / 2, column: index % 2, fillsRow: false)
        }
        guard index > 0 else {
            return Slot(row: 0, column: 0, fillsRow: true)
        }
        return Slot(row: 1 + (index - 1) / 2, column: (index - 1) % 2, fillsRow: false)
    }

    /// How many rows `count` clips take; a last row with one clip in two columns keeps its other
    /// half empty.
    public func rowCount(for count: Int) -> Int {
        guard count > 0 else { return 0 }
        return slot(at: count - 1).row + 1
    }

    /// The place in a run of `count` clips whose slot is at `row` and `column`, counted from the
    /// leading side: the nearest place inside the run for a slot past either end of it, or for the
    /// empty half of a last row. A trailing last place's row and the empty half above it are both
    /// that place.
    public func index(row: Int, column: Int, count: Int) -> Int {
        guard count > 0, row >= 0 else { return 0 }
        let column = min(max(column, 0), columns - 1)
        let index: Int
        if columns == 1 {
            index = row
        } else if leadsFullWidth {
            index = row == 0 ? 0 : 1 + (row - 1) * 2 + column
        } else {
            index = row * 2 + column
        }
        return min(max(index, 0), count - 1)
    }
}
