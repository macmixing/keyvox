import ApplicationServices
import XCTest
@testable import KeyVox

@MainActor
final class PasteAXTreeWalkTests: XCTestCase {
    func testEveryElementIsVisitedWhileEarlierOnesAreReleased() {
        let count: pid_t = 2_000
        var visited: [pid_t] = []

        // Each element exists only while the walk holds it, like the ones another app hands out.
        PasteAXTreeWalk(maxDepth: .max, maxNodes: .max).visit(
            from: [element(1)],
            children: { parent in
                let id = self.id(of: parent)
                return id < count ? [self.element(id + 1)] : []
            }
        ) { element in
            visited.append(self.id(of: element))
            return .descend
        }

        XCTAssertEqual(visited, Array(1...count))
    }

    func testElementReachedTwiceIsVisitedOnce() {
        var visited: [pid_t] = []

        PasteAXTreeWalk(maxDepth: 5, maxNodes: 100).visit(
            from: [element(1), element(1)],
            children: { _ in [self.element(1), self.element(2)] }
        ) { element in
            visited.append(self.id(of: element))
            return .descend
        }

        XCTAssertEqual(visited, [1, 2])
    }

    func testWalkHonorsStepsAndLimits() {
        XCTAssertEqual(visitedIDs(maxDepth: 2, maxNodes: 100) { _ in .descend }, [1, 2, 3])
        XCTAssertEqual(visitedIDs(maxDepth: 9, maxNodes: 4) { _ in .descend }, [1, 2, 3, 4])
        XCTAssertEqual(visitedIDs(maxDepth: 9, maxNodes: 100) { $0 == 2 ? .skipChildren : .descend }, [1, 2])
        XCTAssertEqual(visitedIDs(maxDepth: 9, maxNodes: 100) { $0 == 3 ? .stop : .descend }, [1, 2, 3])
    }

    private func visitedIDs(
        maxDepth: Int,
        maxNodes: Int,
        step: (pid_t) -> PasteAXTreeWalk.Step
    ) -> [pid_t] {
        var visited: [pid_t] = []
        PasteAXTreeWalk(maxDepth: maxDepth, maxNodes: maxNodes).visit(
            from: [element(1)],
            children: { [self.element(self.id(of: $0) + 1)] }
        ) { element in
            let id = self.id(of: element)
            visited.append(id)
            return step(id)
        }
        return visited
    }

    private func element(_ id: pid_t) -> AXUIElement {
        AXUIElementCreateApplication(id)
    }

    private func id(of element: AXUIElement) -> pid_t {
        var id: pid_t = 0
        AXUIElementGetPid(element, &id)
        return id
    }
}
