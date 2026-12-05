import CoreGraphics

/// How the button gallery's grid is laid out for a width: how many equal columns it has, and its
/// tiles packed into rows in order, a tile as many columns wide as its button takes spaces.
struct KeyboardToolbarGalleryRows: Equatable {
    static let columnSpacing: CGFloat = 8
    static let rowSpacing: CGFloat = 14
    /// The narrowest a tile gets where more than the fewest columns fit.
    static let minimumTileWidth: CGFloat = 72

    let columnCount: Int
    let columnWidth: CGFloat
    let rows: [[KeyboardToolbarButton]]

    /// - Parameters:
    ///   - minimumTileWidth: The narrowest a tile may be, which grows with accessibility text sizes.
    ///   - fewestColumns: The fewest columns the grid ever has.
    init(buttons: [KeyboardToolbarButton], width: CGFloat, minimumTileWidth: CGFloat, fewestColumns: Int) {
        let fitting = Int((width + Self.columnSpacing) / (minimumTileWidth + Self.columnSpacing))
        let columnCount = max(fitting, fewestColumns)
        self.columnCount = columnCount
        columnWidth = max((width - Self.columnSpacing * CGFloat(columnCount - 1)) / CGFloat(columnCount), 0)

        var rows: [[KeyboardToolbarButton]] = []
        var used = columnCount
        for button in buttons {
            let span = min(button.spaceCount(microphoneStyle: .largeCircle), columnCount)
            if used + span > columnCount {
                rows.append([])
                used = 0
            }
            rows[rows.count - 1].append(button)
            used += span
        }
        self.rows = rows
    }

    func width(of button: KeyboardToolbarButton) -> CGFloat {
        let span = CGFloat(min(button.spaceCount(microphoneStyle: .largeCircle), columnCount))
        return columnWidth * span + Self.columnSpacing * (span - 1)
    }
}
