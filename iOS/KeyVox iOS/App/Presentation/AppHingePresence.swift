import Combine
import UIKit

/// Whether KeyVox runs on a device with a hinge, as the system reports it for the app's window.
/// It reads false until the system reports a hinge, and on systems that cannot report one.
@MainActor
final class AppHingePresence: ObservableObject {
    @Published private(set) var hasHinge = false

    /// The window whose hinge updates are observed; it belongs to its scene.
    private weak var observedWindow: UIWindow?
    private var hingeInteraction: (any UIInteraction)?
    private var keyWindowObserver: NSObjectProtocol?

    init() {
        guard #available(iOS 27.1, *) else { return }
        keyWindowObserver = NotificationCenter.default.addObserver(
            forName: UIWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let window = notification.object as? UIWindow else { return }
            MainActor.assumeIsolated {
                self?.observe(window)
            }
        }
        if let window = AppForegroundWindow.current {
            observe(window)
        }
    }

    /// Observes the hinge through `window`, unless a window still in its scene is already observed,
    /// so the reported state never drops while the interaction would move between windows.
    private func observe(_ window: UIWindow) {
        guard #available(iOS 27.1, *), observedWindow?.windowScene == nil else { return }
        let interaction = hingeInteraction ?? makeHingeInteraction()
        interaction.view?.removeInteraction(interaction)
        window.addInteraction(interaction)
        hingeInteraction = interaction
        observedWindow = window
    }

    @available(iOS 27.1, *)
    private func makeHingeInteraction() -> UIHingeInteraction {
        UIHingeInteraction { [weak self] _, update in
            self?.hasHinge = update.hinge != nil
        }
    }

    deinit {
        if let keyWindowObserver {
            NotificationCenter.default.removeObserver(keyWindowObserver)
        }
    }
}
