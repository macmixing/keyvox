import SwiftUI
import UIKit

/// Marks a page's toolbar for `PageToolbarIconTint`: the navigation stack the marker is in, whose
/// toolbar buttons take its traits wherever the system draws them on the page. The More menu the
/// system lays on the window for that toolbar sits outside the stack, so it is not marked.
struct PageToolbarIconTintMarker: UIViewRepresentable {
    func makeUIView(context: Context) -> MarkerView {
        let view = MarkerView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: MarkerView, context: Context) {}

    final class MarkerView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            var responder: UIResponder? = self
            while let current = responder {
                if let controller = current as? UIViewController {
                    let stack = controller.navigationController ?? controller
                    stack.traitOverrides[PageToolbarIconTint.ToolbarTrait.self] = true
                    return
                }
                responder = current.next
            }
        }
    }
}
