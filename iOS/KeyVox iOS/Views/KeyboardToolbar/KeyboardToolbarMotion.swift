import SwiftUI

/// The animations of the Toolbar screen. With Reduce Motion every spring, shake, pop, glow, and
/// pulse becomes a short cross-fade.
struct KeyboardToolbarMotion {
    let reduceMotion: Bool

    static let reducedDuration: TimeInterval = 0.15
    private var reduced: Animation { .easeInOut(duration: Self.reducedDuration) }

    /// A button moving to another space.
    var move: Animation {
        reduceMotion ? reduced : .spring(response: 0.3, dampingFraction: 0.78)
    }

    /// Every button going back to the default layout.
    var reset: Animation {
        reduceMotion ? reduced : .spring(response: 0.4, dampingFraction: 0.8)
    }

    /// A button leaving the toolbar.
    var remove: Animation {
        reduceMotion ? reduced : .easeIn(duration: 0.2)
    }

    /// A change that arrived from the user's other device.
    var remoteChange: Animation { .easeInOut(duration: 0.25) }

    /// The panel growing or shrinking to fit what it shows, as its new content fades in.
    var panelHeight: Animation {
        reduceMotion ? reduced : .easeInOut(duration: 0.3)
    }

    /// How a button arrives on the toolbar and leaves it.
    var buttonTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .scale(scale: 0.6).combined(with: .opacity),
                removal: .scale(scale: 0.5).combined(with: .opacity)
            )
    }
}
