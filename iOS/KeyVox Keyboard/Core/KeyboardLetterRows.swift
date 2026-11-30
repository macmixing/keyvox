import KeyVoxPredictiveKeyboard
import UIKit

/// The letter page's letter rows, drawn from the typing language's letter layout
/// (`TypingLanguage.letterLayout`), with every width in letter keys: the layout's keys at Apple's
/// widths and its padding left empty, at the row's edges or between its keys, except that in a
/// layout whose shift and delete fill the padding beside them (`shiftAndDeleteFillPadding`) they
/// take it in and reach the row's letters.
struct KeyboardLetterRows {
    struct Row {
        /// The row's keys, left to right, each `widthUnits` letter keys wide.
        let keys: [KeyboardKeyModel]
        /// Empty space before the first key.
        let leadingInset: CGFloat
        /// Empty space after the last key.
        let trailingInset: CGFloat
        /// Empty space after each key, beyond the usual gap between keys.
        let extraSpacing: [CGFloat]
        /// The row as the layout has it, each key at its own width and its padding left empty,
        /// which is how the split keyboard draws it, even in a layout whose shift and delete fill
        /// the padding beside them while the keyboard is joined. Its keys are `keys`, in order.
        let splitItems: [KeyboardSplitGeometry.Item]

        /// Whether the row is `layoutWidth` one-letter-wide keys with nothing around or between
        /// them, so equal keys across the row lay it out.
        func fillsEvenly(layoutWidth: CGFloat) -> Bool {
            CGFloat(keys.count) == layoutWidth
                && keys.allSatisfy { $0.widthUnits == 1 }
                && leadingInset == 0
                && trailingInset == 0
                && extraSpacing.allSatisfy { $0 == 0 }
        }
    }

    /// The rows of the layout the keyboard types in now (`KeyboardTypingLanguage.current`). Use from
    /// the main thread.
    static var current: KeyboardLetterRows {
        let layout = KeyboardTypingLanguage.current.letterLayout
        if let latest, latest.layoutIdentifier == layout.identifier {
            return latest
        }
        let rows = KeyboardLetterRows(layout: layout)
        latest = rows
        return rows
    }

    private static var latest: KeyboardLetterRows?

    let rows: [Row]
    /// How wide every row is.
    let width: CGFloat
    /// The name of the layout the rows are drawn from.
    let layoutIdentifier: String

    init(layout: LetterKeyLayout) {
        rows = layout.rows.map { Self.row($0, shiftAndDeleteFillPadding: layout.shiftAndDeleteFillPadding) }
        width = CGFloat(layout.width)
        layoutIdentifier = layout.identifier
    }

    private static func row(_ row: LetterKeyRow, shiftAndDeleteFillPadding: Bool) -> Row {
        var keys: [KeyboardKeyModel] = []
        var extraSpacing: [CGFloat] = []
        var leadingInset: CGFloat = 0
        var trailingInset: CGFloat = 0
        var paddingBeforeSideKey: CGFloat = 0
        for (index, item) in row.items.enumerated() {
            let width = CGFloat(item.width)
            let kind: KeyboardKeyKind
            switch item {
            case let .character(text):
                kind = .character(text)
            case .shift:
                kind = .shift
            case .delete:
                kind = .delete
            case .padding:
                let next = row.items.dropFirst(index + 1).first
                if shiftAndDeleteFillPadding, let last = keys.last, last.isSideKey {
                    keys[keys.count - 1] = KeyboardSymbolLayout.key(last.kind, width: last.widthUnits + width)
                } else if shiftAndDeleteFillPadding, let next, isSideKey(next) {
                    paddingBeforeSideKey += width
                } else if keys.isEmpty {
                    leadingInset += width
                } else if next == nil {
                    trailingInset += width
                } else {
                    extraSpacing[extraSpacing.count - 1] += width
                }
                continue
            }
            keys.append(KeyboardSymbolLayout.key(kind, width: paddingBeforeSideKey + width))
            extraSpacing.append(0)
            paddingBeforeSideKey = 0
        }
        return Row(
            keys: keys,
            leadingInset: leadingInset,
            trailingInset: trailingInset,
            extraSpacing: extraSpacing,
            splitItems: row.items.map { item in
                if case .padding = item {
                    return .padding(CGFloat(item.width))
                }
                return .key(CGFloat(item.width))
            }
        )
    }

    private static func isSideKey(_ item: LetterKeyRow.Item) -> Bool {
        switch item {
        case .shift, .delete:
            return true
        case .character, .padding:
            return false
        }
    }
}

private extension KeyboardKeyModel {
    /// Whether the key is shift or delete, which take in the padding beside them in a layout whose
    /// shift and delete fill it.
    var isSideKey: Bool {
        kind == .shift || kind == .delete
    }
}
