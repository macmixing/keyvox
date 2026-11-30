import CoreGraphics

/// Where the bottom row's keys lie while the keyboard is split, as the system keyboard splits the
/// row on the inner display of an open iPhone Duo in landscape, measured on iOS 27.3 for every kind
/// of field (`iOS/Docs/ENGINEERING.md`).
///
/// The left half holds the page key, the globe, and the emoji key, then a space bar; the right half
/// ends in the return key, after a second space bar and the field's own keys. A web address field
/// has no space bar: its three keys share the space bars' place in thirds, one in the left half and
/// two in the right. The system's row also has a dictation key in the right half, which the
/// keyboard has not, and always the globe, which the keyboard shows only where the system shows
/// none under it: the place of a key the row lacks goes to the space bar of its half, or to the
/// web address key there.
enum KeyboardSplitBottomRowGeometry {
    /// The system's split bottom row, in its points, each key with the gap after it.
    enum Measured {
        /// The page key, the globe, the emoji key, the dictation key, and a field's small keys.
        static let smallKeyPitch: CGFloat = 155.0 / 3
        static let returnKeyPitch: CGFloat = 233.0 / 3
        /// The right half, from its space bar through the return key.
        static let rightHalfPitchSpan: CGFloat = 288
        /// How many small keys the left half has before its space bar.
        static let leadingKeyCount = 3
    }

    /// The split row of `leadingKeyCount` keys before the keys `bottomRow` shows, across a grid
    /// `gridWidth` wide, or nil when the row holds no such keys.
    static func spans(
        leadingKeyCount: Int,
        bottomRow: KeyboardFieldKeys.BottomRow,
        gridWidth: CGFloat
    ) -> KeyboardKeyRowSpans? {
        guard (1...Measured.leadingKeyCount).contains(leadingKeyCount) else { return nil }
        let small = Measured.smallKeyPitch
        let missingLeadingKeys = CGFloat(Measured.leadingKeyCount - leadingKeyCount) * small
        let leadingKeys = Array(repeating: small, count: leadingKeyCount)
        let leftHalf = KeyboardSplitGeometry.Measured.splitPitchSpan - Measured.rightHalfPitchSpan
        let leftSpace = leftHalf - (CGFloat(Measured.leadingKeyCount) * small) + missingLeadingKeys
        let rightHalf = Measured.rightHalfPitchSpan

        // Each half's keys in the system's points, left to right, and which key of the left half
        // shows again at the start of the right half.
        let left: [CGFloat]
        let right: [CGFloat]
        let showsSpaceTwice: Bool
        switch bottomRow {
        case .standard:
            left = leadingKeys + [leftSpace]
            right = [rightHalf - Measured.returnKeyPitch, Measured.returnKeyPitch]
            showsSpaceTwice = true
        case .webSearch:
            left = leadingKeys + [leftSpace]
            right = [rightHalf - small - Measured.returnKeyPitch, small, Measured.returnKeyPitch]
            showsSpaceTwice = true
        case .email:
            left = leadingKeys + [leftSpace]
            right = [rightHalf - (small * 2) - Measured.returnKeyPitch, small, small, Measured.returnKeyPitch]
            showsSpaceTwice = true
        case .socialPost:
            left = leadingKeys + [leftSpace]
            right = [rightHalf - (small * 2), small, small]
            showsSpaceTwice = true
        case .webAddress:
            let third = (KeyboardSplitGeometry.Measured.splitPitchSpan
                - (CGFloat(Measured.leadingKeyCount) * small) - Measured.returnKeyPitch) / 3
            left = leadingKeys + [third + missingLeadingKeys]
            right = [third, third, Measured.returnKeyPitch]
            showsSpaceTwice = false
        }

        let spacing = KeyboardStyle.keySpacing
        let scale = KeyboardSplitGeometry.scale(gridWidth: gridWidth)
        var leftSpans: [KeyboardKeySpan] = []
        var x: CGFloat = 0
        for pitch in left {
            leftSpans.append(KeyboardKeySpan(x: x, width: (pitch * scale) - spacing))
            x += pitch * scale
        }
        var rightSpans: [KeyboardKeySpan] = []
        x = gridWidth + spacing - (right.reduce(0, +) * scale)
        for pitch in right {
            rightSpans.append(KeyboardKeySpan(x: x, width: (pitch * scale) - spacing))
            x += pitch * scale
        }
        guard (leftSpans + rightSpans).allSatisfy({ $0.width > 0 }) else { return nil }

        guard showsSpaceTwice else {
            return KeyboardKeyRowSpans(keys: leftSpans + rightSpans, duplicates: [])
        }
        // The row's one space bar is the left half's; its copy is the right half's.
        return KeyboardKeyRowSpans(
            keys: leftSpans + rightSpans.dropFirst(),
            duplicates: [.init(keyIndex: leftSpans.count - 1, span: rightSpans[0])]
        )
    }
}
