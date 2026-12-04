import SwiftUI
import UIKit

/// Presents the Speak reader's look panel as a popover with no arrow, beside `sourceRect` in this
/// view's own space. The system places it, and it grows out of what it opens from and shrinks back
/// into it. It stays a popover on an iPhone and closes on a tap outside it, which sets
/// `isPresented` back to false.
struct SpeakReaderLookPanelPresenter<Panel: View>: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let sourceRect: CGRect
    /// Whether the buttons beside what the panel opens from are in a row or in a column. The
    /// panel opens across it: under or over a row, and to a side of a column.
    let buttonAxis: Axis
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
        let content = AnyView(panel.environment(\.self, context.environment))

        if let hostingController = coordinator.hostingController {
            hostingController.rootView = content
            hostingController.popoverPresentationController?.sourceRect = sourceRect
            hostingController.popoverPresentationController?.permittedArrowDirections = arrowDirections
            if !isPresented {
                coordinator.close()
            }
        } else if isPresented, controller.view.window != nil {
            coordinator.open(content, beside: sourceRect, arrowDirections: arrowDirections, in: controller)
        }
    }

    /// The sides of what it opens from that the system may place the panel on, named as the
    /// system names them, by where the arrow would point.
    private var arrowDirections: UIPopoverArrowDirection {
        buttonAxis == .horizontal ? [.up, .down] : [.left, .right]
    }

    static func dismantleUIViewController(_ controller: UIViewController, coordinator: Coordinator) {
        coordinator.hostingController?.dismiss(animated: false)
    }

    final class Coordinator: NSObject, UIPopoverPresentationControllerDelegate {
        var isPresented: Binding<Bool>
        private(set) var hostingController: SpeakReaderLookPanelHostingController?
        private var isClosing = false

        init(isPresented: Binding<Bool>) {
            self.isPresented = isPresented
        }

        func open(
            _ content: AnyView,
            beside sourceRect: CGRect,
            arrowDirections: UIPopoverArrowDirection,
            in controller: UIViewController
        ) {
            let hostingController = SpeakReaderLookPanelHostingController(rootView: content)
            hostingController.sizingOptions = .preferredContentSize
            hostingController.preferredContentSize = hostingController.sizeThatFits(in: controller.view.bounds.size)
            hostingController.view.backgroundColor = .clear
            hostingController.modalPresentationStyle = .popover
            guard let popover = hostingController.popoverPresentationController else { return }

            popover.sourceView = controller.view
            popover.sourceRect = sourceRect
            popover.permittedArrowDirections = arrowDirections
            popover.popoverBackgroundViewClass = SpeakReaderLookPanelBackgroundView.self
            popover.delegate = self
            hostingController.onAppearing = { [weak self] in
                self?.grow()
            }
            self.hostingController = hostingController

            controller.present(hostingController, animated: false)
        }

        /// Starts the panel's own opening once the system has placed the popover and before it
        /// is first drawn. The system draws a heavier shadow of its own in the popover view, which
        /// is hidden; the panel and what is drawn behind it stay.
        private func grow() {
            guard let hostingController, let popoverView = popoverView(of: hostingController) else { return }

            popoverView.superview?.layoutIfNeeded()
            for subview in popoverView.subviews
            where !(subview is SpeakReaderLookPanelBackgroundView) && !hostingController.view.isDescendant(of: subview) {
                subview.isHidden = true
            }
            SpeakReaderLookPanelTransition.grow(popoverView, from: anchor(in: popoverView))
        }

        func close() {
            guard let hostingController, !isClosing else { return }
            isClosing = true

            let dismiss = { [weak self] in
                hostingController.dismiss(animated: false)
                self?.hostingController = nil
                self?.isClosing = false
            }
            if let popoverView = popoverView(of: hostingController) {
                SpeakReaderLookPanelTransition.shrink(
                    popoverView,
                    into: anchor(in: popoverView),
                    completion: dismiss
                )
            } else {
                dismiss()
            }
        }

        func adaptivePresentationStyle(
            for controller: UIPresentationController,
            traitCollection: UITraitCollection
        ) -> UIModalPresentationStyle {
            .none
        }

        /// A tap outside the panel closes it with the panel's own animation, not the system's.
        func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool {
            isPresented.wrappedValue = false
            close()
            return false
        }

        /// The view the system holds the whole popover in: the panel and what is drawn behind it.
        private func popoverView(of hostingController: UIViewController) -> UIView? {
            guard let containerView = hostingController.popoverPresentationController?.containerView else {
                return nil
            }

            var view: UIView = hostingController.view
            while let superview = view.superview, superview !== containerView {
                view = superview
            }
            return view.superview === containerView ? view : nil
        }

        /// The point the panel grows out of and shrinks into, in the popover view's own bounds:
        /// the point of the popover nearest the middle of what it opens from.
        private func anchor(in popoverView: UIView) -> CGPoint {
            let bounds = popoverView.bounds
            guard let popover = hostingController?.popoverPresentationController,
                  let sourceView = popover.sourceView else {
                return CGPoint(x: bounds.midX, y: bounds.midY)
            }

            let source = sourceView.convert(popover.sourceRect, to: popoverView)
            return CGPoint(
                x: min(max(source.midX, bounds.minX), bounds.maxX),
                y: min(max(source.midY, bounds.minY), bounds.maxY)
            )
        }
    }
}
