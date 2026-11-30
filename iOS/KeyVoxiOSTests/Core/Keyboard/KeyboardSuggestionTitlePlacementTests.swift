import CoreGraphics
import Testing
@testable import KeyVox_iOS

/// A word that fits its suggestion slot gets no placement, so the slot keeps centering it; a word
/// too long for the room between the slot's insets ends at the trailing inset and fades in from the
/// slot's leading edge.
struct KeyboardSuggestionTitlePlacementTests {
    private let sideInset: CGFloat = 6
    private let slotWidth: CGFloat = 100
    private let fadeLength: CGFloat = 12

    private func placement(wordWidth: CGFloat) -> KeyboardSuggestionTitlePlacement? {
        KeyboardSuggestionTitlePlacement(
            wordWidth: wordWidth,
            slotWidth: slotWidth,
            sideInset: sideInset,
            fadeLength: fadeLength
        )
    }

    @Test func aWordThatFitsKeepsTheSlotsOwnLayout() {
        #expect(placement(wordWidth: slotWidth / 2) == nil)
        #expect(placement(wordWidth: slotWidth - sideInset * 2) == nil)
    }

    @Test func aWordTooLongEndsAtTheTrailingInset() throws {
        let wordWidth = slotWidth * 1.5
        let word = try #require(placement(wordWidth: wordWidth))
        #expect(abs(word.originX + wordWidth - (slotWidth - sideInset)) < 0.000_001)
        #expect(word.originX < 0)
    }

    @Test func aWordTooLongFadesInFromTheSlotsLeadingEdge() throws {
        let word = try #require(placement(wordWidth: slotWidth * 1.5))
        // In the word's own coordinates, the slot's leading edge lies where the word's start sits
        // past it.
        #expect(abs(word.originX + word.fadeStartX) < 0.000_001)
        #expect(abs(word.fadeEndX - word.fadeStartX - fadeLength) < 0.000_001)
    }

    @Test func aWordReachingOnlyIntoTheLeadingInsetStillEndsAtTheTrailingInset() throws {
        let wordWidth = slotWidth - sideInset * 2 + 1
        let word = try #require(placement(wordWidth: wordWidth))
        #expect(word.originX > 0)
        #expect(abs(word.originX + wordWidth - (slotWidth - sideInset)) < 0.000_001)
        // The fade still begins at the slot's leading edge, before the word starts.
        #expect(word.fadeStartX < 0)
    }

    @Test func aWordJustTooLongStartsWhereAWordThatFitsWould() throws {
        let available = slotWidth - sideInset * 2
        let word = try #require(placement(wordWidth: available + 0.001))
        #expect(abs(word.originX - sideInset) < 0.01)
    }
}
