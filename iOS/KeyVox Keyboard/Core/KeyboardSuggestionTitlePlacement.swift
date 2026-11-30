import CoreGraphics

/// Where a suggestion's word too long for its slot of the suggestion bar sits, as on Apple's
/// keyboard: its end against the slot's trailing inset, so the end stays readable, and its
/// beginning running past the slot's leading edge with no ellipsis, fading out toward that edge.
/// A word that fits gets no placement; the slot centers it between its insets as it always has.
/// Words are laid out left to right, as every bundled typing language writes.
struct KeyboardSuggestionTitlePlacement: Equatable {
    /// The word's leading edge, from the slot's leading edge.
    let originX: CGFloat
    /// Where the word is fully faded out and where it reaches full strength, in the word's own
    /// coordinates, from its leading edge.
    let fadeStartX: CGFloat
    let fadeEndX: CGFloat

    /// Nil when the word fits between the slot's side insets.
    /// - Parameters:
    ///   - wordWidth: The word's width.
    ///   - slotWidth: The slot's width.
    ///   - sideInset: The room the slot keeps on each side of a word that fits.
    ///   - fadeLength: How far in from the slot's leading edge the word reaches full strength.
    init?(wordWidth: CGFloat, slotWidth: CGFloat, sideInset: CGFloat, fadeLength: CGFloat) {
        guard wordWidth > slotWidth - sideInset * 2 else { return nil }
        originX = slotWidth - sideInset - wordWidth
        fadeStartX = -originX
        fadeEndX = fadeStartX + fadeLength
    }
}
