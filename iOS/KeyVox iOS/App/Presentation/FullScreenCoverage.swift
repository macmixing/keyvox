import SwiftUI
import UIKit

extension View {
    /// Reports when this full-screen cover hides the screen under it: from the end of its opening animation
    /// to the start of its closing one. SwiftUI leaves the covered screen in place and does not tell it.
    func reportsCoverage(to isCovering: Binding<Bool>) -> some View {
        background {
            FullScreenCoverageReporter(isCovering: isCovering)
                .accessibilityHidden(true)
        }
    }
}

private struct FullScreenCoverageReporter: UIViewControllerRepresentable {
    @Binding var isCovering: Bool

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.view.isUserInteractionEnabled = false
        controller.onCoverageChange = { isCovering = $0 }
        return controller
    }

    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        var onCoverageChange: ((Bool) -> Void)?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            onCoverageChange?(true)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            onCoverageChange?(false)
        }
    }
}
