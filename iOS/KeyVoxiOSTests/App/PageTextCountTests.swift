import Testing
@testable import KeyVox_iOS

struct PageTextCountTests {
    @Test func countsEmptyAndWhitespaceOnlyText() {
        #expect(PageTextCount("").words == 0)
        #expect(PageTextCount("").characters == 0)
        #expect(PageTextCount(" \t\n").words == 0)
        #expect(PageTextCount(" \t\n").characters == 3)
    }

    @Test func countsWordsAcrossPunctuationAndLineBreaks() {
        #expect(PageTextCount("One, two.\nThree!").words == 3)
    }

    @Test func countsGraphemeClustersAsCharacters() {
        let count = PageTextCount("e\u{301} 👨‍👩‍👧‍👦")
        #expect(count.characters == 3)
    }
}
