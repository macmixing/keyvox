import CoreGraphics

/// Two fingers splitting or joining the keyboard: which they did, and how each finger was dragged
/// across the keys, so the keys can follow the fingers.
nonisolated struct KeyboardSplitGesture: Equatable {
    enum Kind: Equatable {
        /// The fingers moved apart: split.
        case spread
        /// The fingers moved together: join.
        case pinch
    }

    /// One finger's drag, in key-grid points.
    struct Drag: Equatable {
        /// Where the finger was when the two began the gesture.
        let start: CGPoint
        /// How far it had moved when the gesture was made.
        let movement: CGVector
    }

    let kind: Kind
    /// The drag of the finger on the left half of the keys, and of the finger on the right half.
    let left: Drag
    let right: Drag

    /// The gesture as seen from a space `offset` away from the key grid's.
    func offset(by offset: CGPoint) -> KeyboardSplitGesture {
        func moved(_ drag: Drag) -> Drag {
            Drag(start: CGPoint(x: drag.start.x + offset.x, y: drag.start.y + offset.y), movement: drag.movement)
        }
        return KeyboardSplitGesture(kind: kind, left: moved(left), right: moved(right))
    }
}
