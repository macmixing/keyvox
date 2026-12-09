/// Where a clip lifted out of a list of evenly spaced clips would land if it were let go, and how
/// far every clip sits from its own place while the lifted one is dragged.
public struct ClipReorderLanding: Equatable, Hashable, Sendable {
    /// How many clips the list holds.
    public let count: Int
    /// The lifted clip's place in the list.
    public let liftedIndex: Int
    /// The distance from one clip to the next.
    public let step: Double
    /// How far the lifted clip has been dragged from its place, toward the end of the list when
    /// positive.
    public let offset: Double

    public init(count: Int, liftedIndex: Int, step: Double, offset: Double) {
        self.count = count
        self.liftedIndex = liftedIndex
        self.step = step
        self.offset = offset
    }

    /// The place the lifted clip would land in: its own place moved by the whole steps it was
    /// dragged, kept inside the list.
    public var destination: Int {
        guard step > 0 else { return liftedIndex }
        return min(max(liftedIndex + Int((offset / step).rounded()), 0), max(count - 1, 0))
    }

    /// How far the clip at `index` sits from its own place: the lifted clip by how far it was
    /// dragged, and each clip between its place and where it would land one step aside, making
    /// room for it.
    public func offset(at index: Int) -> Double {
        if index == liftedIndex {
            return offset
        }
        let destination = destination
        if liftedIndex < index, index <= destination {
            return -step
        }
        if destination <= index, index < liftedIndex {
            return step
        }
        return 0
    }
}
