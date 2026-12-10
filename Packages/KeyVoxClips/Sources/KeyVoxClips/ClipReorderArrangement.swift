/// The order a run of clips shows in while one of them is dragged: the dragged clip at the place it
/// would land, and the others in their order around it, each moved one place along to make room.
public struct ClipReorderArrangement: Equatable, Hashable, Sendable {
    /// How many clips the run holds.
    public let count: Int
    /// The dragged clip's place in the run.
    public let liftedIndex: Int
    /// The place the dragged clip would land in, kept inside the run.
    public let destination: Int

    public init(count: Int, liftedIndex: Int, destination: Int) {
        self.count = count
        self.liftedIndex = liftedIndex
        self.destination = min(max(destination, 0), max(count - 1, 0))
    }

    /// The place the clip at `index` shows in.
    public func place(of index: Int) -> Int {
        guard index != liftedIndex else { return destination }
        let amongOthers = index > liftedIndex ? index - 1 : index
        return amongOthers >= destination ? amongOthers + 1 : amongOthers
    }
}
