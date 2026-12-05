/// The one-off motions the Toolbar screen's preview plays, each counted so the preview plays it
/// again every time its count rises.
struct KeyboardToolbarEffects: Equatable {
    struct Glow: Equatable {
        /// The spaces that glow.
        let spaces: Range<Int>
        let count: Int
    }

    /// How many times each button has arrived in a space with a pop: added, moved here, put in
    /// another button's place, or sent to another space by a button moved with the arrows.
    var arrivals: [KeyboardToolbarButton: Int] = [:]
    /// How many times a button has moved with the arrows.
    var arrowMoves = 0
    /// While a button moves with the arrows, the buttons it sends to other spaces, which show
    /// nowhere until it arrives, and then pop into their new spaces.
    var heldButtons: Set<KeyboardToolbarButton> = []
    /// While a button moves with the arrows, the spaces from where it started to where it lands,
    /// whose empty-space outlines show nowhere until it arrives.
    var heldSpaces: Set<Int> = []
    /// The latest glow on a space or button.
    var glow: Glow?
    /// How many times each button has shaken after a refused drop.
    var shakes: [KeyboardToolbarButton: Int] = [:]
    /// How many layouts have arrived from the user's other device.
    var remoteChanges = 0

    mutating func glow(_ spaces: Range<Int>) {
        glow = Glow(spaces: spaces, count: (glow?.count ?? 0) + 1)
    }
}
