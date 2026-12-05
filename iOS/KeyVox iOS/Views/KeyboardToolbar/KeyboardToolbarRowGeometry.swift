import CoreGraphics

/// Where the toolbar's equal columns sit across a row of a given width.
struct KeyboardToolbarRowGeometry: Equatable {
    let width: CGFloat
    let height: CGFloat
    let spacing: CGFloat
    var columnCount = KeyboardToolbarLayout.columnCount

    var columnWidth: CGFloat {
        max((width - spacing * CGFloat(columnCount - 1)) / CGFloat(columnCount), 0)
    }

    /// The distance from one column's left edge to the next.
    private var pitch: CGFloat { columnWidth + spacing }

    func frame(ofColumns columns: Range<Int>) -> CGRect {
        CGRect(
            x: CGFloat(columns.lowerBound) * pitch,
            y: 0,
            width: CGFloat(columns.count) * columnWidth + CGFloat(columns.count - 1) * spacing,
            height: height
        )
    }

    /// The column under `x`, the gap after a column counting as part of it; nil beside the row.
    func column(atX x: CGFloat) -> Int? {
        guard x >= 0, x <= width, pitch > 0 else { return nil }
        return min(Int(x / pitch), columnCount - 1)
    }

    /// The leftmost of `span` side-by-side columns centered under `x`; nil beside the row.
    func leadingColumn(ofSpan span: Int, centeredAtX x: CGFloat) -> Int? {
        guard x >= 0, x <= width, pitch > 0 else { return nil }
        let leading = Int(((x - CGFloat(span) * pitch / 2) / pitch).rounded())
        return min(max(leading, 0), columnCount - span)
    }
}
