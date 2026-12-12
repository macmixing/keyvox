/// The distinct looks in the whole collection, independent of the displayed results.
public struct ClipFilterOptions: Sendable {
    private let looks: Set<ClipLook>

    public init(_ looks: some Sequence<ClipLook>) {
        self.looks = Set(looks)
    }

    public var isEmpty: Bool { looks.isEmpty }

    /// Each picker depends only on the opposite selection, so another option can replace its own.
    public func colors(for filter: ClipFilter) -> [ClipColor] {
        ClipColor.allCases.filter { ClipFilter(color: $0, shape: filter.shape).hasMatch(in: looks) }
    }

    public func shapes(for filter: ClipFilter) -> [ClipShape] {
        ClipShape.allCases.filter { ClipFilter(color: filter.color, shape: $0).hasMatch(in: looks) }
    }

    /// Drop vanished selections independently. If both survive but no longer coincide,
    /// neither takes priority.
    public func reconciled(_ filter: ClipFilter) -> ClipFilter {
        guard filter.isActive, !filter.hasMatch(in: looks) else { return filter }
        let color = ClipFilter(color: filter.color)
        let shape = ClipFilter(shape: filter.shape)
        let keepsColor = color.isActive && color.hasMatch(in: looks)
        let keepsShape = shape.isActive && shape.hasMatch(in: looks)
        guard keepsColor != keepsShape else { return ClipFilter() }
        return keepsColor ? color : shape
    }
}

private extension ClipFilter {
    func hasMatch(in looks: Set<ClipLook>) -> Bool {
        looks.contains(where: matches)
    }
}
