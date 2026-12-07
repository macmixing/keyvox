import SwiftUI
import UIKit

/// Shows the system share sheet for a file once `fileURL` is set, and sets it back to nil when
/// the sheet closes. The sheet opens over whatever is on screen and points at this view, which is
/// what an iPad shows it beside. A file that arrives while this view is off screen is dropped.
struct ShareSheetPresenter: UIViewControllerRepresentable {
    @Binding var fileURL: URL?

    func makeCoordinator() -> Coordinator {
        Coordinator(fileURL: $fileURL)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = false
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        let coordinator = context.coordinator
        coordinator.fileURL = $fileURL

        if let fileURL {
            coordinator.open(fileURL, from: controller.view)
        }
    }

    final class Coordinator {
        var fileURL: Binding<URL?>
        private var isOpen = false

        init(fileURL: Binding<URL?>) {
            self.fileURL = fileURL
        }

        func open(_ sharedFileURL: URL, from sourceView: UIView) {
            guard !isOpen else { return }
            guard let presenter = topPresentedViewController(in: sourceView.window) else {
                let fileURL = fileURL
                DispatchQueue.main.async {
                    fileURL.wrappedValue = nil
                }
                return
            }
            isOpen = true

            let activityViewController = UIActivityViewController(
                activityItems: [sharedFileURL],
                applicationActivities: nil
            )
            activityViewController.popoverPresentationController?.sourceView = sourceView
            activityViewController.popoverPresentationController?.sourceRect = sourceView.bounds
            activityViewController.completionWithItemsHandler = { [weak self] _, _, _, _ in
                self?.isOpen = false
                self?.fileURL.wrappedValue = nil
            }

            presenter.present(activityViewController, animated: true)
        }

        /// The controller on top of everything the window shows, which is the one that can
        /// present; nil while the view is in no window.
        private func topPresentedViewController(in window: UIWindow?) -> UIViewController? {
            var topViewController = window?.rootViewController
            while let presentedViewController = topViewController?.presentedViewController {
                topViewController = presentedViewController
            }
            return topViewController
        }
    }
}
