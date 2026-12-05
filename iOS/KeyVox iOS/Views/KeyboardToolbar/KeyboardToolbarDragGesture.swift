import SwiftUI
import UIKit

/// The slide that lifts a button on the Toolbar screen's preview. It starts only when the finger's
/// first movement is more sideways than up or down, so a touch that starts on a button and moves up
/// or down scrolls the page instead. Once started it follows the finger anywhere, and the page's
/// scrolling waits for it to fail, so the page never scrolls under a lifted button.
struct KeyboardToolbarDragGesture: UIGestureRecognizerRepresentable {
    let coordinateSpace: NamedCoordinateSpace
    /// The finger's place, each time it moves once the slide has started.
    let onChanged: (CGPoint) -> Void
    /// Where the finger lifted, or where it was when the system ended the slide.
    let onEnded: (CGPoint) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let location = context.converter.location(in: coordinateSpace)
        switch recognizer.state {
        case .began, .changed:
            onChanged(location)
        case .ended, .cancelled:
            onEnded(location)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let movement = pan.translation(in: pan.view)
            return abs(movement.x) > abs(movement.y)
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            otherGestureRecognizer.view is UIScrollView
        }
    }
}
