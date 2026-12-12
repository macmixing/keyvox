import KeyVoxClips
import UIKit

extension KeyboardClipsDrawerView {
    var filterLayout: KeyboardClipsDrawerFilterLayout {
        KeyboardClipsDrawerFilterLayout(
            bounds: bounds,
            tileHeight: tileHeight,
            spacing: tileSpacing,
            scale: sizeScale,
            isOpen: filters.mode != nil
        )
    }

    func layoutFilterBar() -> CGRect {
        let metrics = filterLayout
        // A bar on its way out keeps its own course until it is stowed.
        if let bar = filterBar, bar.superview !== fadeView {
            bar.frame = CGRect(
                x: metrics.isOpen ? horizontalInset : 0,
                y: metrics.isOpen ? 0 : metrics.rowOrigin(duringPullAt: scrollView.contentOffset.y),
                width: max(bounds.width - 2 * horizontalInset, 0), height: metrics.height
            )
        }
        filterBar?.configure(scale: sizeScale, controlsOnRight: toolbarLayout.microphoneIsOnRight)
        return metrics.viewport
    }

    /// The list's mask clips the row as it scrolls into view. Only a finger can
    /// start a preview, but let the same row ride the bounce back after release.
    func followFilterPull() {
        guard filters.mode == nil, let bar = filterBar, bar.superview === scrollView else { return }
        let offset = scrollView.contentOffset.y
        guard offset < 0 else {
            bar.isHidden = true
            return
        }
        guard scrollView.isDragging || !bar.isHidden else { return }
        bar.frame.origin.y = filterLayout.rowOrigin(duringPullAt: offset)
        bar.isHidden = false
    }

    /// Only a release from the list's own drag can pin the bar. The scroll view starts its
    /// bounce from where the finger left the list, whatever is set before the bounce begins,
    /// so pinning waits for the bounce and replaces it.
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { pinFilterBarAfterRelease() }
    }

    func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) {
        pinFilterBarAfterRelease()
    }

    private func pinFilterBarAfterRelease() {
        let offset = scrollView.contentOffset.y
        let metrics = filterLayout
        guard metrics.reveals(onReleaseAt: offset) else { return }
        _ = revealFilters(listOffset: metrics.offsetAfterPinning(from: offset))
    }

    /// Pins the bar. The list keeps its place under it at `listOffset`, then closes that gap.
    func revealFilters(listOffset: CGFloat = 0) -> Bool {
        guard filters.mode == nil, !filterOptions.isEmpty, !filterFlip.isRunning,
              lift == nil, grownTile == nil else { return false }
        pendingFilters = Filters(mode: .colors)
        applyPendingFilters()
        guard filters.mode != nil else { return true }
        slideListToStart(from: listOffset)
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .layoutChanged, argument: filterBar?.accessibilityElements?.first)
        }
        return true
    }

    /// Closing with nothing picked: the bar leaves through the top of the list while the
    /// tiles rise into its room.
    func tuckFilterBar() {
        let offset = scrollView.contentOffset.y
        guard let bar = detachClosingBar() else {
            layoutIfNeeded()
            scrollView.contentOffset = .zero
            return
        }
        let height = bar.bounds.height
        slideListToStart(
            from: offset - height,
            alongside: { bar.frame.origin.y = -height },
            completion: { [weak self] in self?.stowFilterBar() }
        )
    }

    /// Closing with a pick: the bar fades where it is and is gone before the first
    /// result turns in over its place.
    func fadeFilterBarOut() {
        guard let bar = detachClosingBar() else { return }
        UIView.animate(
            withDuration: KeyboardKeyFlipWave.flipOutDuration,
            animations: { bar.alpha = 0 },
            completion: { [weak self] _ in self?.stowFilterBar() }
        )
    }

    /// Keeps the closing bar where it was pinned, outside the list, so the list can move
    /// without carrying it.
    private func detachClosingBar() -> KeyboardClipsDrawerFilterView? {
        guard let bar = filterBar else { return nil }
        layoutIfNeeded()
        let pinned = CGRect(origin: CGPoint(x: horizontalInset, y: 0), size: bar.bounds.size)
        fadeView.addSubview(bar)
        bar.frame = pinned
        bar.isHidden = false
        return bar
    }

    /// Returns a bar that has left to its hidden place above the first tile.
    private func stowFilterBar() {
        guard let bar = filterBar else { return }
        bar.alpha = 1
        if filters.mode == nil {
            bar.show(.colors, filter: filters.picks, scratch: scratchFilter, choices: filterOptions)
        }
        guard bar.superview === fadeView else { return }
        scrollView.addSubview(bar)
        bar.isHidden = true
        setNeedsLayout()
    }

    /// One eased move of the list to its start, in place of any scrolling under way.
    private func slideListToStart(
        from offset: CGFloat,
        alongside changes: @escaping () -> Void = {},
        completion: @escaping () -> Void = {}
    ) {
        scrollView.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
        let slide = {
            self.scrollView.contentOffset = .zero
            changes()
        }
        guard !UIAccessibility.isReduceMotionEnabled else {
            slide()
            completion()
            return
        }
        UIView.animate(
            withDuration: Self.changeDuration, delay: 0, options: .curveEaseInOut,
            animations: slide, completion: { _ in completion() }
        )
    }
}
