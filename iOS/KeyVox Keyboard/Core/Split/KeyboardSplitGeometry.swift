import CoreGraphics

/// Where the keys of a split keyboard lie, as the system keyboard splits on the inner display of
/// an open iPhone Duo in landscape, measured on iOS 27.3 in every letter layout, page, and kind of
/// field (`iOS/Docs/ENGINEERING.md`).
///
/// The halves keep the full keyboard's outer edges, and the keys narrow: a row laid out in units,
/// as a letter layout's rows are in letter keys, keeps its units, and a unit shrinks so that both
/// halves together are as wide as the keyboard less the gap between them. A key left of the row's
/// middle goes to the left half and is placed from the left edge, a key right of it to the right
/// half and is placed from the right edge, and a key centered exactly on the middle shows in both.
/// The keyboard draws the system's split scaled to its own key grid, as it draws the system's full
/// layouts, with its own gap between keys.
enum KeyboardSplitGeometry {
    /// The system's split keyboard, in its points.
    enum Measured {
        /// From the left edge of the first key of a full row to the right edge of its last.
        static let keysSpan: CGFloat = 781
        /// The gap between neighboring keys.
        static let keyGap: CGFloat = 10
        /// The empty middle between the halves, beside keys that show once.
        static let middleGap: CGFloat = 231
        /// A full row's keys with the gap after each: what a row's units share while joined.
        static let joinedPitchSpan = keysSpan + keyGap
        /// Both halves' keys with the gap after each: what a row's units share while split.
        static let splitPitchSpan = keysSpan - middleGap + (keyGap * 2)
        /// The key at each end of the third row of the number and symbol pages, the page key and
        /// delete, in units of that ten-unit row.
        static let symbolRowSideKeyUnits: CGFloat = 1.3
        /// The empty space between that key and the row's characters.
        static let symbolRowSidePaddingUnits: CGFloat = 0.2
        /// Each of that row's characters.
        static let symbolRowCharacterUnits: CGFloat = 1.4
        /// The number pad, from the left edge of its first column to the right edge of its last.
        static let numberPadWidth: CGFloat = 955.0 / 3
    }

    /// How many units the rows of the number and symbol pages, the bottom row, and the toolbar's
    /// slots are wide.
    static let standardRowUnits: CGFloat = 10

    /// How far apart two keys count as the same place across a row, in units, taking in the
    /// rounding of a layout's stored widths.
    private static let unitTolerance: CGFloat = 0.001

    /// One piece of a row, left to right, as wide as some number of units.
    enum Item: Equatable {
        case key(CGFloat)
        /// Empty space, keyless.
        case padding(CGFloat)

        var units: CGFloat {
            switch self {
            case let .key(units), let .padding(units):
                return units
            }
        }
    }

    /// How many of the keyboard's points one of the system's points is, on a grid `gridWidth` wide.
    static func scale(gridWidth: CGFloat) -> CGFloat {
        (gridWidth + KeyboardStyle.keySpacing) / Measured.joinedPitchSpan
    }

    /// How far apart the left edges of neighboring one-unit keys are while split, in a row
    /// `layoutWidth` units wide.
    static func splitPitch(layoutWidth: CGFloat, gridWidth: CGFloat) -> CGFloat {
        Measured.splitPitchSpan * scale(gridWidth: gridWidth) / layoutWidth
    }

    /// The split row of `items`, `layoutWidth` units wide in all, across a grid `gridWidth` wide.
    static func spans(of items: [Item], layoutWidth: CGFloat, gridWidth: CGFloat) -> KeyboardKeyRowSpans {
        let spacing = KeyboardStyle.keySpacing
        let pitch = splitPitch(layoutWidth: layoutWidth, gridWidth: gridWidth)
        let middle = layoutWidth / 2
        var spans = KeyboardKeyRowSpans(keys: [], duplicates: [])
        var start: CGFloat = 0
        for item in items {
            defer { start += item.units }
            guard case let .key(units) = item else { continue }
            let width = (units * pitch) - spacing
            let inLeftHalf = KeyboardKeySpan(x: start * pitch, width: width)
            let inRightHalf = KeyboardKeySpan(
                x: gridWidth + spacing - ((layoutWidth - start) * pitch),
                width: width
            )
            let center = start + (units / 2)
            if abs(center - middle) < unitTolerance {
                spans.duplicates.append(.init(keyIndex: spans.keys.count, span: inRightHalf))
                spans.keys.append(inLeftHalf)
            } else {
                spans.keys.append(center < middle ? inLeftHalf : inRightHalf)
            }
        }
        return spans
    }

    /// A row of `count` one-unit keys, as the first rows of the number and symbol pages are.
    static func evenRowItems(count: Int) -> [Item] {
        Array(repeating: .key(1), count: count)
    }

    /// The third row of the number and symbol pages, in Compact Keys too: the page key, the
    /// row's characters, and delete.
    static func symbolRowItems(characterCount: Int) -> [Item] {
        [.key(Measured.symbolRowSideKeyUnits), .padding(Measured.symbolRowSidePaddingUnits)]
            + Array(repeating: .key(Measured.symbolRowCharacterUnits), count: characterCount)
            + [.padding(Measured.symbolRowSidePaddingUnits), .key(Measured.symbolRowSideKeyUnits)]
    }

    /// The gap between the toolbar's fifth and sixth slots while split: the ten slots follow a
    /// ten-unit row's halves, five and five.
    static func toolbarMiddleGap(gridWidth: CGFloat) -> CGFloat {
        let spacing = KeyboardStyle.keySpacing
        let pitch = splitPitch(layoutWidth: standardRowUnits, gridWidth: gridWidth)
        return gridWidth + spacing - (standardRowUnits * pitch) + spacing
    }

    /// How wide the number pad is while split, when it sits at the grid's right edge, as the
    /// system's does.
    static func numberPadWidth(gridWidth: CGFloat) -> CGFloat {
        min(gridWidth, Measured.numberPadWidth * scale(gridWidth: gridWidth))
    }
}
