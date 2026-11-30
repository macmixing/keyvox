import CoreGraphics

/// Where one key lies across its row, in key-grid points from the row's left edge.
struct KeyboardKeySpan: Equatable {
    var x: CGFloat
    var width: CGFloat

    var maxX: CGFloat { x + width }
}

/// Where every key of one row lies across the key grid.
struct KeyboardKeyRowSpans: Equatable {
    /// A key's second copy, as the split keyboard shows a key that sits on the cut between its
    /// halves in both of them.
    struct Duplicate: Equatable {
        /// Which of the row's keys this is a copy of.
        let keyIndex: Int
        var span: KeyboardKeySpan
    }

    /// One span per key, in the row's order, left to right.
    var keys: [KeyboardKeySpan]
    /// The second copies, each in the right half; while the keyboard is joined each lies exactly
    /// on the key it copies.
    var duplicates: [Duplicate]

    /// Keys of `widths` side by side, the usual gap apart, after `leadingInset`, with
    /// `extraSpacing` more after each key.
    static func sideBySide(
        widths: [CGFloat],
        leadingInset: CGFloat = 0,
        extraSpacing: [CGFloat] = []
    ) -> [KeyboardKeySpan] {
        var x = leadingInset
        return widths.enumerated().map { index, width in
            defer {
                x += width + KeyboardStyle.keySpacing
                    + (extraSpacing.indices.contains(index) ? extraSpacing[index] : 0)
            }
            return KeyboardKeySpan(x: x, width: width)
        }
    }
}
