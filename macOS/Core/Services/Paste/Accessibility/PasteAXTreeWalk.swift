import ApplicationServices

/// Walks an accessibility tree breadth first and visits every element once.
struct PasteAXTreeWalk {
    enum Step {
        case descend
        case skipChildren
        case stop
    }

    let maxDepth: Int
    let maxNodes: Int

    func visit(
        from roots: [AXUIElement],
        children: (AXUIElement) -> [AXUIElement],
        _ body: (AXUIElement) -> Step
    ) {
        var queue = roots.map { (element: $0, depth: 0) }
        // Keeps the elements themselves: a released element's address can be given to a different one.
        var visited = Set<AXUIElement>()
        var index = 0

        while index < queue.count, visited.count < maxNodes {
            let (element, depth) = queue[index]
            index += 1
            guard visited.insert(element).inserted else { continue }

            switch body(element) {
            case .stop:
                return
            case .skipChildren:
                continue
            case .descend:
                guard depth < maxDepth else { continue }
                queue.append(contentsOf: children(element).map { ($0, depth + 1) })
            }
        }
    }
}
