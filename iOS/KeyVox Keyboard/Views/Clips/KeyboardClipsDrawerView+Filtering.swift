import KeyVoxClips
import UIKit

extension KeyboardClipsDrawerView {
    struct Filters: Equatable {
        var mode: KeyboardClipsDrawerFilterView.Mode?
        var picks = ClipFilter()
        /// Whether only Scratch shows, in place of any pick.
        var scratch = false

        /// Whether the list shows less than everything.
        var isActive: Bool { scratch || picks.isActive }
    }

    /// Whether only Scratch shows, or nil for a drawer without a Scratch tile.
    var scratchFilter: Bool? {
        source.hasScratch ? filters.scratch : nil
    }

    /// Source changes keep their own animation, even if a pick disappears with a clip.
    func reconcileFilters() {
        filterOptions = source.filterOptions
        filters.picks = filterOptions.reconciled(filters.picks)
        if filterOptions.isEmpty {
            filters = Filters()
            pendingFilters = nil
        }
        updateFilterBar()
    }

    func handleFilterAction(_ action: KeyboardClipsDrawerFilterView.Action) {
        var next = pendingFilters ?? filters
        guard let mode = next.mode else { return }
        switch action {
        case let .color(color):
            next.picks.toggle(color)
            next.scratch = false
        case let .shape(shape):
            next.picks.toggle(shape)
            next.scratch = false
        case .scratch:
            next.scratch.toggle()
            if next.scratch { next.picks = ClipFilter() }
        case .switchMode: next.mode = mode == .colors ? .shapes : .colors
        case .close: next = Filters()
        }
        pendingFilters = next
        applyPendingFilters()
    }

    func applyPendingFilters() {
        guard var next = pendingFilters, lift == nil, grownTile == nil, coveringTile == nil,
              !filterFlip.isRunning else { return }
        pendingFilters = nil
        next.picks = filterOptions.reconciled(next.picks)
        guard filters != next else { return }

        endTapFlash()
        closeSwipe(animated: false)
        layoutIfNeeded()
        let previous = filters
        filters = next
        updateFilterBar()
        let closes = previous.mode != nil && filters.mode == nil
        if previous.picks != filters.picks || previous.scratch != filters.scratch {
            flipResults(clearing: !filters.isActive)
            if closes { fadeFilterBarOut() }
        } else if closes {
            tuckFilterBar()
        } else {
            layoutIfNeeded()
        }
    }

    func updateFilterBar() {
        let wasOpen = filterBar?.superview === self
        let isOpen = filters.mode != nil
        if !filterOptions.isEmpty {
            let bar = filterBar ?? KeyboardClipsDrawerFilterView()
            if filterBar == nil {
                bar.onAction = { [weak self] action in self?.handleFilterAction(action) }
                filterBar = bar
            }
            let parent: UIView = isOpen ? self : scrollView
            if bar.superview !== parent {
                bar.layer.removeAllAnimations()
                bar.alpha = 1
                parent.addSubview(bar)
                bar.isHidden = !isOpen
                bar.isUserInteractionEnabled = isOpen
                bar.accessibilityElementsHidden = !isOpen
            }
            // A closing bar leaves showing what it showed; `stowFilterBar` resets it.
            if isOpen || !wasOpen {
                bar.show(filters.mode ?? .colors, filter: filters.picks, scratch: scratchFilter, choices: filterOptions)
            }
        } else {
            filterBar?.removeFromSuperview()
            filterBar = nil
        }
        if wasOpen != isOpen {
            for tile in allTiles {
                if let id = tile.model.clipID {
                    tile.accessibilityCustomActions = accessibilityActions(for: tile.model, clipID: id)
                }
            }
        }
        setNeedsLayout()
    }
}
