/// How a toolbar layout reads on screen for a hand setting. The toolbar is a row of equal columns,
/// numbered left to right. The microphone takes the columns at the right edge, or at the left edge
/// in the left-handed layout, where every button keeps its distance from the microphone, so the
/// whole toolbar is the mirror image. Shared by the KeyVox app and the keyboard extension.
nonisolated struct KeyboardToolbarScreenOrder: Equatable, Sendable {
    enum Direction: Sendable {
        case left
        case right
    }

    let isLeftHanded: Bool

    /// The columns the microphone takes.
    var microphoneColumns: Range<Int> {
        isLeftHanded
            ? 0..<KeyboardToolbarLayout.microphoneSpaceCount
            : KeyboardToolbarLayout.spaceCount..<KeyboardToolbarLayout.columnCount
    }

    /// The column a space shows in.
    func column(ofSpace space: Int) -> Int {
        isLeftHanded ? KeyboardToolbarLayout.columnCount - 1 - space : space
    }

    /// The space a column shows, or nil for the microphone's columns and anything outside the row.
    func space(atColumn column: Int) -> Int? {
        let space = isLeftHanded ? KeyboardToolbarLayout.columnCount - 1 - column : column
        return (0..<KeyboardToolbarLayout.spaceCount).contains(space) ? space : nil
    }

    /// The columns a button that starts at `startSpace` and is `spaceCount` spaces wide shows in.
    func columns(ofStartSpace startSpace: Int, spaceCount: Int) -> Range<Int> {
        let first = isLeftHanded
            ? column(ofSpace: startSpace + spaceCount - 1)
            : column(ofSpace: startSpace)
        return first..<(first + spaceCount)
    }

    /// The space a button whose leftmost column is `column` starts in.
    func startSpace(ofLeadingColumn column: Int, spaceCount: Int) -> Int {
        isLeftHanded
            ? KeyboardToolbarLayout.columnCount - column - spaceCount
            : column
    }

    /// The columns `button` shows in, or nil while it is off the toolbar.
    func columns(of button: KeyboardToolbarButton, in layout: KeyboardToolbarLayout) -> Range<Int>? {
        layout.startSpaces[button].map { columns(ofStartSpace: $0, spaceCount: button.spaceCount) }
    }

    /// Where a space comes among the buttons' spaces read left to right, starting at 1.
    func number(ofSpace space: Int) -> Int {
        isLeftHanded ? KeyboardToolbarLayout.spaceCount - space : space + 1
    }

    /// How many spaces toward the microphone one step in `direction` on screen is.
    func spaceStep(_ direction: Direction) -> Int {
        (direction == .right) == isLeftHanded ? -1 : 1
    }

    /// The empty space furthest left on screen, or nil when the toolbar is full.
    func firstEmptySpace(in layout: KeyboardToolbarLayout) -> Int? {
        layout.emptySpaces.min { column(ofSpace: $0) < column(ofSpace: $1) }
    }
}
