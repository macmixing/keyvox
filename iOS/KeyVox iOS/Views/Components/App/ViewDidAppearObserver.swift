import SwiftUI
import UIKit

/// Calls `action` each time its screen finishes appearing, after any push animation ends.
struct ViewDidAppearObserver: UIViewControllerRepresentable {
    let action: () -> Void

    func makeUIViewController(context: Context) -> ObserverController {
        ObserverController(action: action)
    }

    func updateUIViewController(_ controller: ObserverController, context: Context) {
        controller.action = action
    }

    final class ObserverController: UIViewController {
        var action: () -> Void

        init(action: @escaping () -> Void) {
            self.action = action
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            action()
        }
    }
}
