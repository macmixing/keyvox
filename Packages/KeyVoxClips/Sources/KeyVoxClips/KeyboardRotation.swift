import Foundation

public struct KeyboardRotation: Equatable, Hashable, Sendable {
    public let starredOrder: StarredClipOrder

    public init(starredOrder: StarredClipOrder = StarredClipOrder()) {
        self.starredOrder = starredOrder
    }

    public init(starredClipIDs: [UUID]) {
        self.starredOrder = StarredClipOrder(clipIDs: starredClipIDs)
    }

    public var items: [KeyboardRotationItem] {
        starredOrder.clipIDs.map(KeyboardRotationItem.clip) + [.scratch]
    }

    public func next(after current: KeyboardRotationItem) -> KeyboardRotationItem {
        let rotationItems = items
        guard let currentIndex = rotationItems.firstIndex(of: current) else {
            return .scratch
        }
        let nextIndex = (currentIndex + 1) % rotationItems.count
        return rotationItems[nextIndex]
    }

    public func resolveSelection(
        _ selection: KeyboardRotationItem,
        previousOrder: StarredClipOrder? = nil
    ) -> KeyboardRotationItem {
        switch selection {
        case .scratch:
            return .scratch
        case .clip(let clipID):
            if starredOrder.isStarred(clipID) {
                return .clip(clipID)
            }
            guard let previousOrder,
                  let formerIndex = previousOrder.index(of: clipID),
                  formerIndex < starredOrder.clipIDs.count else {
                return .scratch
            }
            return .clip(starredOrder.clipIDs[formerIndex])
        }
    }
}
