import CoreGraphics

/// One row of a page that may split: where its keys lie while the keyboard is joined, the same as
/// on a page that never splits, and where they lie while it is split (`KeyboardSplitGeometry`).
enum KeyboardSplitRowPlan {
    /// A letter row of the letter page, of a layout `layoutWidth` letter keys wide.
    case letters(KeyboardLetterRows.Row, layoutWidth: CGFloat)
    /// A row of `count` equal keys across the grid.
    case even(count: Int)
    /// The third row of the number and symbol pages, in Compact Keys too.
    case symbols(keyCount: Int)
    /// The bottom row: `leadingKeyCount` keys, then the keys the field asks for.
    case bottom(leadingKeyCount: Int, keys: KeyboardFieldKeys.BottomRow)

    /// The plan of a row of `keys`, the row at `rowIndex` of a page's `rowCount` rows.
    static func resolve(
        keys: [KeyboardKeyModel],
        rowIndex: Int,
        rowCount: Int,
        symbolPage: KeyboardSymbolPage,
        keysMode: KeyboardKeysMode,
        bottomRow: KeyboardFieldKeys.BottomRow,
        letterRows: KeyboardLetterRows
    ) -> KeyboardSplitRowPlan {
        if symbolPage == .letters, keysMode == .full, letterRows.rows.indices.contains(rowIndex) {
            return .letters(letterRows.rows[rowIndex], layoutWidth: letterRows.width)
        }
        if keys.contains(where: { $0.kind == .delete }) {
            return .symbols(keyCount: keys.count)
        }
        if rowIndex == rowCount - 1 {
            let fieldKeyCount = KeyboardLayoutGeometry.BottomRowLayout.trailingKeyCount(of: bottomRow)
            return .bottom(leadingKeyCount: keys.count - fieldKeyCount, keys: bottomRow)
        }
        return .even(count: keys.count)
    }

    /// Where the row's keys lie across a grid `gridWidth` wide, or nil when the grid is too narrow
    /// to hold them.
    func spans(isSplit: Bool, gridWidth: CGFloat, isLandscape: Bool) -> KeyboardKeyRowSpans? {
        guard let split = splitSpans(gridWidth: gridWidth),
              split.keys.allSatisfy({ $0.width > 0 }) else { return nil }
        if isSplit {
            return split
        }
        guard let joined = joinedSpans(gridWidth: gridWidth, isLandscape: isLandscape),
              joined.count == split.keys.count else { return nil }
        // A key's second copy lies on the key itself until the keyboard splits.
        return KeyboardKeyRowSpans(
            keys: joined,
            duplicates: split.duplicates.map { .init(keyIndex: $0.keyIndex, span: joined[$0.keyIndex]) }
        )
    }

    /// Which of the row's keys show in both halves while split.
    var duplicatedKeyIndices: [Int] {
        splitSpans(gridWidth: Self.referenceGridWidth)?.duplicates.map(\.keyIndex) ?? []
    }

    /// A grid wide enough for any row: which keys sit on the cut does not depend on the grid's
    /// width, as long as it holds the row.
    private static let referenceGridWidth: CGFloat = 1000

    private func splitSpans(gridWidth: CGFloat) -> KeyboardKeyRowSpans? {
        switch self {
        case let .letters(row, layoutWidth):
            return KeyboardSplitGeometry.spans(of: row.splitItems, layoutWidth: layoutWidth, gridWidth: gridWidth)
        case let .even(count):
            return KeyboardSplitGeometry.spans(
                of: KeyboardSplitGeometry.evenRowItems(count: count),
                layoutWidth: CGFloat(count),
                gridWidth: gridWidth
            )
        case let .symbols(keyCount):
            return KeyboardSplitGeometry.spans(
                of: KeyboardSplitGeometry.symbolRowItems(characterCount: keyCount - 2),
                layoutWidth: KeyboardSplitGeometry.standardRowUnits,
                gridWidth: gridWidth
            )
        case let .bottom(leadingKeyCount, keys):
            return KeyboardSplitBottomRowGeometry.spans(
                leadingKeyCount: leadingKeyCount,
                bottomRow: keys,
                gridWidth: gridWidth
            )
        }
    }

    private func joinedSpans(gridWidth: CGFloat, isLandscape: Bool) -> [KeyboardKeySpan]? {
        let spacing = KeyboardStyle.keySpacing
        switch self {
        case let .letters(row, layoutWidth):
            guard let metrics = KeyboardLayoutGeometry.LetterRowLayout.metrics(
                of: row,
                layoutWidth: layoutWidth,
                rowWidth: gridWidth
            ) else { return nil }
            return KeyboardKeyRowSpans.sideBySide(
                widths: metrics.widths,
                leadingInset: metrics.leadingInset,
                extraSpacing: metrics.extraSpacing
            )
        case let .even(count):
            let width = (gridWidth - (spacing * CGFloat(count - 1))) / CGFloat(count)
            guard width > 0 else { return nil }
            return KeyboardKeyRowSpans.sideBySide(widths: Array(repeating: width, count: count))
        case .symbols:
            return KeyboardLayoutGeometry.ThirdRowLayout.widths(rowWidth: gridWidth)
                .map { KeyboardKeyRowSpans.sideBySide(widths: $0) }
        case let .bottom(leadingKeyCount, keys):
            return KeyboardLayoutGeometry.BottomRowLayout.widths(
                rowWidth: gridWidth,
                keyCount: leadingKeyCount + KeyboardLayoutGeometry.BottomRowLayout.trailingKeyCount(of: keys),
                bottomRow: keys,
                isLandscape: isLandscape
            ).map { KeyboardKeyRowSpans.sideBySide(widths: $0) }
        }
    }
}
