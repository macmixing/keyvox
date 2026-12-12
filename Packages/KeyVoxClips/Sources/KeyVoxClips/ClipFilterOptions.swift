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

    /// A pick that is the other pick's only choice stays, since dropping it shows the same
    /// clips, unless the other pick is its only choice too; then both clear.
    public func toggled(_ color: ClipColor, in filter: ClipFilter) -> ClipFilter {
        if filter.color == color, filter.shape != nil, colors(for: filter) == [color] {
            return shapes(for: filter).count == 1 ? ClipFilter() : filter
        }
        var next = filter
        next.toggle(color)
        return next.color == nil ? next : completed(next)
    }

    public func toggled(_ shape: ClipShape, in filter: ClipFilter) -> ClipFilter {
        if filter.shape == shape, filter.color != nil, shapes(for: filter) == [shape] {
            return colors(for: filter).count == 1 ? ClipFilter() : filter
        }
        var next = filter
        next.toggle(shape)
        return next.shape == nil ? next : completed(next)
    }

    /// Fill in the empty selection when the other one leaves it a single choice.
    private func completed(_ filter: ClipFilter) -> ClipFilter {
        var filter = filter
        if filter.shape == nil, filter.color != nil {
            let choices = shapes(for: filter)
            if choices.count == 1 { filter.shape = choices[0] }
        } else if filter.color == nil, filter.shape != nil {
            let choices = colors(for: filter)
            if choices.count == 1 { filter.color = choices[0] }
        }
        return filter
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
