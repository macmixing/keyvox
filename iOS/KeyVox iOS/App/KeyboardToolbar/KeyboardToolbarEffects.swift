/// The one-off motions the Toolbar screen's preview plays, each counted so the preview plays it
/// again every time its count rises.
struct KeyboardToolbarEffects: Equatable {
    struct Glow: Equatable {
        /// The spaces that glow, counted from the edge away from the microphone.
        let spaces: Range<Int>
        let count: Int
    }

    /// How many times each button has arrived in a space with a pop: added, moved here, or put in
    /// another button's place.
    var arrivals: [KeyboardToolbarButton: Int] = [:]
    /// The latest glow on a space or button.
    var glow: Glow?
    /// How many times each button has shaken after a refused drop.
    var shakes: [KeyboardToolbarButton: Int] = [:]
    /// How many times the microphone has squeezed after being touched or dropped on.
    var microphoneSqueezes = 0
    /// How many layouts have arrived from the user's other device.
    var remoteChanges = 0

    mutating func glow(_ spaces: Range<Int>) {
        glow = Glow(spaces: spaces, count: (glow?.count ?? 0) + 1)
    }
}
