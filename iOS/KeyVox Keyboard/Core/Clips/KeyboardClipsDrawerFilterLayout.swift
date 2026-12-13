import CoreGraphics

/// The bar reserves space inside the drawer. During a pull, the scroll view's own
/// bounce supplies that space until the user releases it.
struct KeyboardClipsDrawerFilterLayout {
    let bounds: CGRect
    let tileHeight: CGFloat
    let spacing: CGFloat
    let scale: CGFloat
    let isOpen: Bool

    private var grownHeight: CGFloat { 2 * tileHeight + spacing }

    /// Keep the two lines of a grown tile clear of both faded edges.
    var fadeLength: CGFloat {
        let room = max((viewport.height - grownHeight) / 2, KeyboardClipsDrawerLayout.edgeInset)
        return min(room, KeyboardClipsDrawerLayout.fadeLength)
    }

    var height: CGFloat {
        let available = bounds.height - grownHeight - 2 * KeyboardClipsDrawerLayout.edgeInset
        return min(32 * scale, max(available, 0))
    }

    /// In list coordinates the row sits just above the first tile. Once fully exposed
    /// it follows the viewport's top edge through any extra stretch.
    func rowOrigin(duringPullAt offset: CGFloat) -> CGFloat {
        min(-height, offset)
    }

    var viewport: CGRect {
        let reserved = isOpen ? height : 0
        return CGRect(x: bounds.minX, y: bounds.minY + reserved, width: bounds.width, height: bounds.height - reserved)
    }

    /// A release keeps the row once the pull has brought all of it into view.
    func reveals(onReleaseAt offset: CGFloat) -> Bool {
        height > 0 && offset <= -height
    }

    /// The pinned row takes over part of the pull. The list closes the
    /// remaining stretch without jumping the first tile.
    func offsetAfterPinning(from offset: CGFloat) -> CGFloat {
        min(offset + height, 0)
    }

    /// Options are numbered from the toggle outwards, independent of reading direction.
    struct Row: Equatable {
        let size: CGSize
        let scale: CGFloat
        let count: Int
        let controlsOnRight: Bool
        /// Whether a Scratch control sits between the close control and the toggle.
        let hasScratch: Bool

        private var controlWidth: CGFloat { KeyboardStyle.buttonSize * scale }
        private var controlCount: CGFloat { hasScratch ? 3 : 2 }
        var optionsWidth: CGFloat { max(size.width - controlCount * controlWidth, 0) }
        var fade: CGFloat { min(18 * scale, optionsWidth / 2) }

        var cell: CGFloat {
            let step = 36 * scale
            guard step > 0, CGFloat(count) * step > optionsWidth else { return step }
            let partial: CGFloat = 0.75
            let whole = max(floor(optionsWidth / step - partial), 0)
            return optionsWidth / (whole + partial)
        }

        var contentWidth: CGFloat { max(optionsWidth, CGFloat(count) * cell) }
        var initialOffset: CGFloat { controlsOnRight ? contentWidth - optionsWidth : 0 }

        /// Scrolls from the initial offset only as far as it takes to bring the option
        /// fully inside the faded edges.
        func offset(showing index: Int?) -> CGFloat {
            guard let index else { return initialOffset }
            let frame = option(at: index)
            let shown = min(max(initialOffset, frame.maxX + fade - optionsWidth), frame.minX - fade)
            return min(max(shown, 0), contentWidth - optionsWidth)
        }

        var close: CGRect { frame(fromEdge: 0, width: controlWidth) }
        var scratch: CGRect? { hasScratch ? frame(fromEdge: controlWidth, width: controlWidth) : nil }
        var toggle: CGRect { frame(fromEdge: (controlCount - 1) * controlWidth, width: controlWidth) }
        var options: CGRect { frame(fromEdge: controlCount * controlWidth, width: optionsWidth) }

        func option(at index: Int) -> CGRect {
            let start = CGFloat(index) * cell
            return CGRect(x: controlsOnRight ? contentWidth - start - cell : start,
                          y: 0, width: cell, height: size.height)
        }

        private func frame(fromEdge start: CGFloat, width: CGFloat) -> CGRect {
            CGRect(x: controlsOnRight ? size.width - start - width : start,
                   y: 0, width: width, height: size.height)
        }
    }
}
