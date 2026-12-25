import Foundation

/// Gets a Vibe change ready while the Vibes button is still being held, once the touch has lasted
/// longer than a tap.
@MainActor
final class KeyboardVibesHoldPreparation {
    /// Past the length of most taps, while leaving the model the rest of the long press to load.
    private static let delay: TimeInterval = 0.2

    private let scheduleAction: KeyboardActionScheduler
    private let prepare: () -> Void
    private var scheduledPreparation: KeyboardScheduledAction?

    init(
        scheduleAction: @escaping KeyboardActionScheduler,
        prepare: @escaping () -> Void
    ) {
        self.scheduleAction = scheduleAction
        self.prepare = prepare
    }

    func touchBegan() {
        touchEnded()
        scheduledPreparation = scheduleAction(Self.delay) { [weak self] in
            self?.scheduledPreparation = nil
            self?.prepare()
        }
    }

    func touchEnded() {
        scheduledPreparation?.cancel()
        scheduledPreparation = nil
    }
}
