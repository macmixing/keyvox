import AppKit
import SwiftUI

/// Reports whether the hosting window is on screen. `onAppear` and `onDisappear` do not follow a
/// window that is ordered out or minimized while it keeps its content.
struct WindowVisibilityReader: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> WindowVisibilityView {
        WindowVisibilityView(onChange: onChange)
    }

    func updateNSView(_ nsView: WindowVisibilityView, context: Context) {}
}

final class WindowVisibilityView: NSView {
    private let onChange: (Bool) -> Void
    private var isWindowVisible = false

    init(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        let center = NotificationCenter.default
        let name = NSWindow.didChangeOcclusionStateNotification
        center.removeObserver(self, name: name, object: nil)
        if let window {
            center.addObserver(self, selector: #selector(reportVisibility), name: name, object: window)
        }
        reportVisibility()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    @objc private func reportVisibility() {
        let isVisible = window?.occlusionState.contains(.visible) ?? false
        guard isVisible != isWindowVisible else { return }
        isWindowVisible = isVisible
        onChange(isVisible)
    }
}
