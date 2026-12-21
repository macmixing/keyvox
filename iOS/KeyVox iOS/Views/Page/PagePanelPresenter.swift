import SwiftUI
import UIKit

/// Shows a page's panel, the look panel or a drawer, where `placement` puts it beside the
/// toolbar's buttons in `buttonsRect`, both rects in this view's own space. It grows out of the
/// button in `sourceRect` and shrinks back into it, closes on a touch outside it, which sets
/// `isPresented` back to false, and calls `onDismissed` once it is gone from the screen.
///
/// With `keepsKeyboardUp`, the panel is laid over the page itself, so the keyboard stays up beside
/// it. Otherwise it is presented, and the system puts the keyboard away while it is open, as it
/// does for every presented screen.
struct PagePanelPresenter<Panel: View>: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    /// The button that opens the panel.
    let sourceRect: CGRect
    /// The page toolbar's leading item the panel grows out of instead, by its place among them
    /// (`PageToolbarBarItem`), wherever the system drew it; `sourceRect` while the system shows
    /// no such item.
    var sourceItemIndex: Int? = nil
    /// The toolbar's buttons the panel sits beside.
    let buttonsRect: CGRect
    /// Whether the toolbar's buttons are in a row or a column.
    let buttonAxis: Axis
    let keepsKeyboardUp: Bool
    /// Whether the panel's bottom corners follow the screen's (`PagePanelCorners`).
    let followsScreenCorners: Bool
    let outsideDismissal: PagePanelOverlayView.OutsideDismissal
    let placement: (PagePanelOverlayView.Surroundings) -> CGRect
    let onDismissed: () -> Void
    let panel: Panel

    func makeCoordinator() -> Coordinator {
        Coordinator(isPresented: $isPresented)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = false
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        let coordinator = context.coordinator
        coordinator.isPresented = $isPresented
        coordinator.onDismissed = onDismissed
        coordinator.sourceView = controller.view
        coordinator.sourceRect = sourceRect
        coordinator.sourceItemIndex = sourceItemIndex
        coordinator.buttonsRect = buttonsRect
        coordinator.buttonAxis = buttonAxis
        coordinator.placement = placement
        let content = AnyView(
            panel
                .environment(coordinator.corners)
                .environment(\.self, context.environment)
        )

        if let hostingController = coordinator.hostingController {
            hostingController.rootView = content
            coordinator.updatePlacement()
            if !isPresented {
                coordinator.close()
            }
        } else if isPresented, controller.view.window != nil {
            coordinator.open(
                content,
                from: controller,
                keepsKeyboardUp: keepsKeyboardUp,
                followsScreenCorners: followsScreenCorners,
                outsideDismissal: outsideDismissal
            )
        }
    }

    static func dismantleUIViewController(_ controller: UIViewController, coordinator: Coordinator) {
        coordinator.remove()
    }

    final class Coordinator: NSObject, UIViewControllerTransitioningDelegate {
        var isPresented: Binding<Bool>
        var onDismissed: (() -> Void)?
        weak var sourceView: UIView?
        var sourceRect: CGRect = .zero
        var sourceItemIndex: Int?
        var buttonsRect: CGRect = .zero
        var buttonAxis: Axis = .horizontal
        var placement: (PagePanelOverlayView.Surroundings) -> CGRect = { _ in .zero }
        let corners = PagePanelCorners()
        private(set) var hostingController: PageLookPanelHostingController?
        private var overlay: PagePanelOverlayView?
        private var isClosing = false

        init(isPresented: Binding<Bool>) {
            self.isPresented = isPresented
        }

        func open(
            _ content: AnyView,
            from controller: UIViewController,
            keepsKeyboardUp: Bool,
            followsScreenCorners: Bool,
            outsideDismissal: PagePanelOverlayView.OutsideDismissal
        ) {
            let hostingController = PageLookPanelHostingController(rootView: content)
            hostingController.view.backgroundColor = .clear
            // The placement already keeps the panel clear of the screen's edges, so the panel
            // fills its frame instead of leaving room for the safe area it overlaps.
            hostingController.safeAreaRegions = []
            self.hostingController = hostingController

            let overlay = PagePanelOverlayView(
                content: hostingController,
                corners: corners,
                followsScreenCorners: followsScreenCorners,
                outsideDismissal: outsideDismissal
            )
            overlay.onDismissRequest = { [weak self] in
                self?.isPresented.wrappedValue = false
                self?.close()
            }
            self.overlay = overlay
            updatePlacement()

            if keepsKeyboardUp, let window = controller.view.window {
                // The panel's layer goes on the window, above the page, as a popover's does, so a
                // touch outside the panel reaches none of the page's own gestures, such as the
                // swipe that closes the page.
                overlay.frame = window.bounds
                overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                window.addSubview(overlay)
                grow()
            } else {
                hostingController.onAppearing = { [weak self] in
                    self?.grow()
                }
                hostingController.modalPresentationStyle = .custom
                hostingController.transitioningDelegate = self
                controller.present(hostingController, animated: false)
            }
        }

        func updatePlacement() {
            guard let overlay else { return }
            overlay.sourceView = sourceView
            overlay.buttonsRect = buttonsRect
            overlay.buttonAxis = buttonAxis
            overlay.placement = placement
            overlay.setNeedsLayout()
        }

        func close() {
            guard let overlay, !isClosing else { return }
            isClosing = true

            PageLookPanelTransition.shrink(overlay.panelView, into: anchor(in: overlay.panelView)) { [weak self] in
                self?.remove()
                self?.isClosing = false
                self?.onDismissed?()
            }
        }

        /// Takes the panel off the screen at once.
        func remove() {
            guard let hostingController else { return }
            if hostingController.presentingViewController != nil {
                hostingController.dismiss(animated: false)
            } else {
                overlay?.removeFromSuperview()
            }
            self.hostingController = nil
            overlay = nil
        }

        func presentationController(
            forPresented presented: UIViewController,
            presenting: UIViewController?,
            source: UIViewController
        ) -> UIPresentationController? {
            guard let overlay else { return nil }
            return PagePanelPresentationController(
                presentedViewController: presented,
                presenting: presenting,
                overlay: overlay
            )
        }

        /// Starts the panel's opening once it is placed and before it is first drawn.
        private func grow() {
            guard let overlay else { return }
            overlay.layoutIfNeeded()
            PageLookPanelTransition.grow(overlay.panelView, from: anchor(in: overlay.panelView))
        }

        /// The point the panel grows out of and shrinks into, in its own bounds: the point of the
        /// panel nearest the middle of the button that opens it.
        private func anchor(in panelView: UIView) -> CGPoint {
            let bounds = panelView.bounds
            guard let sourceView else { return CGPoint(x: bounds.midX, y: bounds.midY) }

            let source = sourceView.convert(currentSourceRect(in: sourceView), to: panelView)
            return CGPoint(
                x: min(max(source.midX, bounds.minX), bounds.maxX),
                y: min(max(source.midY, bounds.minY), bounds.maxY)
            )
        }

        /// Where the button the panel grows out of is, in `sourceView`'s space.
        private func currentSourceRect(in sourceView: UIView) -> CGRect {
            guard let sourceItemIndex,
                  let item = PageToolbarBarItem.leading(at: sourceItemIndex, from: sourceView),
                  let frame = item.frame(in: sourceView),
                  !frame.isEmpty
            else { return sourceRect }
            return frame
        }
    }
}
