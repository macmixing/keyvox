import UIKit

/// Carries the options a picker keeps from where they showed to their new places when its
/// choices change, fading in the ones that arrive and out the ones that leave. Positions are
/// kept on screen, so a row that scrolls as it is rebuilt does not jump the options it keeps.
struct KeyboardClipsDrawerFilterSlide {
    static let duration: TimeInterval = 0.2

    private let starts: [ObjectIdentifier: CGFloat]
    private let departing: [UIView]

    /// Read before the row is rebuilt, while the views still sit where they show.
    init(keeping kept: [UIView], departing: [UIView], in track: UIScrollView) {
        let offset = track.contentOffset.x
        func screenX(_ view: UIView) -> CGFloat {
            (view.layer.presentation()?.position.x ?? view.center.x) - offset
        }
        starts = Dictionary(uniqueKeysWithValues: kept.map { (ObjectIdentifier($0), screenX($0)) })
        departing.forEach { $0.isUserInteractionEnabled = false }
        self.departing = departing.map { view in
            view.center.x = screenX(view)
            return view
        }
    }

    /// Run once the rebuilt row has its frames and scroll position.
    func run(options: [UIView], in track: UIScrollView) {
        let offset = track.contentOffset.x
        let targets = options.map(\.center)
        for view in options {
            view.layer.removeAllAnimations()
            if let start = starts[ObjectIdentifier(view)] {
                view.center.x = start + offset
                view.alpha = 1
            } else {
                view.alpha = 0
            }
        }
        departing.forEach { $0.center.x += offset }
        UIView.animate(
            withDuration: Self.duration,
            delay: 0,
            options: [.curveEaseOut, .allowUserInteraction]
        ) {
            for (view, target) in zip(options, targets) {
                view.center = target
                view.alpha = 1
            }
            departing.forEach { $0.alpha = 0 }
        } completion: { _ in
            departing.forEach { $0.removeFromSuperview() }
        }
    }

    /// Drop a slide that never ran.
    func cancel() {
        departing.forEach { $0.removeFromSuperview() }
    }
}
