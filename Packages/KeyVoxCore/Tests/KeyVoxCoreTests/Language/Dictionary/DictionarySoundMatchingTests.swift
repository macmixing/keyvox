import KeyVoxLinguistics
import XCTest
@testable import KeyVoxCore

/// Words that are neither an entry nor spelled like one, but sound like one.
@MainActor
final class DictionarySoundMatchingTests: LinguisticAnalyzerTestCase {
    func testUnknownWordBecomesTheEntryItSoundsLike() {
        XCTAssertEqual(
            corrected("We rented a cabin on winapasaki for the summer.", entries: ["Winnipesaukee", "Mnemosyne"]),
            "We rented a cabin on Winnipesaukee for the summer."
        )
    }

    func testSeveralWordsBecomeTheEntryTheySoundLike() {
        XCTAssertEqual(
            corrected("They named the boat nemo sinny after a story.", entries: ["Winnipesaukee", "Mnemosyne"]),
            "They named the boat Mnemosyne after a story."
        )
    }

    func testWordsInCapitalsAreMatchedByTheirSound() {
        XCTAssertEqual(
            corrected("THEY NAMED THE BOAT NEMO SINNY AFTER A STORY.", entries: ["Mnemosyne"]),
            "THEY NAMED THE BOAT Mnemosyne AFTER A STORY."
        )
    }

    func testNameBecomesAnotherSpellingOfItselfOnlyWhenBothAreNames() {
        let text = "I met Reese at the store and we had lunch."
        XCTAssertEqual(corrected(text, entries: ["Rhys"]), "I met Rhys at the store and we had lunch.")
        XCTAssertEqual(corrected(text, entries: ["rhys"]), text)
    }

    func testNameWrittenWithTheWordsBesideItStays() {
        for text in [
            "I met Reese Cooper at the store.", "I met Cooper Reese at the store.", "They live near St. Reese now.",
            "They live in Reese, Ohio now.", "They live in Reese, North Dakota now.", "Tom Reese was at the store.",
            "It was late. Ray Reese I think had left.", "Duke Reese was at the store.",
        ] {
            XCTAssertEqual(corrected(text, entries: ["Rhys"]), text)
        }
    }

    func testNameBesideAnotherSentencePartBecomesItsOtherSpelling() {
        for (text, expected) in [
            ("Tell Reese about the store.", "Tell Rhys about the store."),
            ("We invited Reese, Cooper, and Anna to lunch.", "We invited Rhys, Cooper, and Anna to lunch."),
            ("Thank you Reese, Cooper will call you.", "Thank you Rhys, Cooper will call you."),
        ] {
            XCTAssertEqual(corrected(text, entries: ["Rhys"]), expected)
        }
    }

    func testFullNameStaysBesideAShortEntry() {
        for (entry, text) in [
            ("Madison", "We saw Matt Dessen at the show."), ("Madison", "We saw Maddie Tsan at the show."),
            ("Jonathan", "We saw Joan Affen at the show."),
        ] {
            XCTAssertEqual(corrected(text, entries: [entry]), text)
        }
    }

    func testLowercaseEntryHeardAsTwoNamesNobodyHasIsCorrected() {
        for (entry, heard) in [("movazzle", "Movit Sazzle"), ("sivummel", "Sivit Hummel")] {
            XCTAssertEqual(
                corrected("The blue creature saw \(heard) near the river.", entries: [entry]),
                "The blue creature saw \(entry) near the river."
            )
        }
    }

    func testEntryHeardAsTwoWordsWithACapitalIsCorrected() {
        for (entry, heard) in [("Cloudmint", "Cloud meant"), ("Silverleaf", "Silver leave")] {
            XCTAssertEqual(
                corrected("We moved it to \(heard) last week.", entries: [entry]), "We moved it to \(entry) last week."
            )
        }
    }

    func testNameAfterAWordThatIsNoNameBecomesItsOtherSpelling() {
        for (text, expected) in [
            ("I met Dr. Reese at the store.", "I met Dr. Rhys at the store."),
            ("I met Uncle Reese at the store.", "I met Uncle Rhys at the store."),
            ("On Monday Reese was at the store.", "On Monday Rhys was at the store."),
            ("I met Dr. Reese Cooper at the store.", "I met Dr. Reese Cooper at the store."),
        ] {
            XCTAssertEqual(corrected(text, entries: ["Rhys"]), expected)
        }
    }

    func testLongWordStaysApartFromOthersOfItsFamily() {
        for heard in ["selvoramide", "dextalvoramide", "talvoratine", "Calvoramide"] {
            let text = "She takes \(heard) every morning."
            XCTAssertEqual(corrected(text, entries: ["talvoramide"]), text)
        }
        XCTAssertEqual(
            corrected("She takes talvaramed every morning.", entries: ["talvoramide"]),
            "She takes talvoramide every morning."
        )
    }

    func testMisspelledLongNameBecomesTheEntry() {
        for (entry, heard) in [
            ("Evangelina", "Evanjelina"), ("Bartholomea", "Bartolomea"), ("Winnipesaukee", "Winnipesaukie"),
            ("Theodosia", "Theodozia"),
        ] {
            XCTAssertEqual(
                corrected("They heard about \(heard) last week.", entries: [entry]),
                "They heard about \(entry) last week."
            )
        }
    }

    func testNameAndTheOrdinaryWordBesideItStayTwoWords() {
        for (entry, text) in [
            ("Potterby", "We saw the potter Bea at the store."), ("Marietta", "They will marry Etta next year."),
            ("Georgette", "They saw George jet off."),
        ] {
            XCTAssertEqual(corrected(text, entries: [entry]), text)
        }
    }

    func testArticleStaysWithTheNounBehindIt() {
        XCTAssertEqual(
            corrected("I gave Feliss a call today.", entries: ["Phelissa"]),
            "I gave Phelissa a call today."
        )
        let text = "I gave Paul a call today."
        XCTAssertEqual(corrected(text, entries: ["Paula"]), text)
    }

    func testAbbreviationWithoutVowelsIsNoName() {
        for (entry, text) in [
            ("Kettle", "Press Ctrl and then the letter."), ("Semtex", "We need the SMTX file today."),
        ] {
            XCTAssertEqual(corrected(text, entries: [entry]), text)
        }
    }

    func testWordThatOnlySharesALongPartWithTheEntryStays() {
        let text = "We drove past Brightwallow on the way."
        XCTAssertEqual(corrected(text, entries: ["Brightwater"]), text)
    }

    func testWellKnownNamesAreNotHeardAsAnother() {
        for (entry, text) in [
            ("Marianne", "We met Mary Anna at the store."), ("Alexander", "We saw Alex under the tree."),
        ] {
            XCTAssertEqual(corrected(text, entries: [entry]), text)
        }
    }

    func testPossessiveKeepsItsEnding() {
        XCTAssertEqual(
            corrected("We like nemosinny's story the most.", entries: ["Mnemosyne"]),
            "We like Mnemosyne's story the most."
        )
        for (entry, text) in [
            ("Mnemosyne", "We like Mnemosyne's story the most."), ("Torven", "That is Torva's car over there."),
            ("Trumpets", "We put the drumbod's case on the table."),
        ] {
            XCTAssertEqual(corrected(text, entries: [entry]), text)
        }
    }

    func testWordBetweenTwoEntriesStaysAsHeard() {
        let text = "I asked zofeea to come along with us."
        XCTAssertEqual(corrected(text, entries: ["Zsofia"]), "I asked Zsofia to come along with us.")
        XCTAssertEqual(corrected(text, entries: ["Zsofia", "Zophia"]), text)
    }

    func testEverydayWordsThatOnlyResembleAnEntryStay() {
        let text = "We need more time to win a place on the team."
        XCTAssertEqual(corrected(text, entries: ["Winnipesaukee", "Winaplex", "Mortimer", "Nemo"]), text)
    }

    func testWordsApartStayApart() {
        for text in ["They named the boat nemo. Sinny told us a story.", "They named the boat nemo, sinny as it was."] {
            XCTAssertEqual(corrected(text, entries: ["Mnemosyne"]), text)
        }
    }

    func testArticleBesideAKnownWordStays() {
        let text = "We put a cactus in the corner."
        XCTAssertEqual(corrected(text, entries: ["Akaktus"]), text)
        XCTAssertEqual(
            corrected("We put akactus in the corner.", entries: ["Akaktus"]),
            "We put Akaktus in the corner."
        )
    }

    func testOrdinaryWordsWithoutPhonemesStay() {
        for (entry, text) in [
            ("Skeptikle", "He is a bit sceptical about it."),
            ("Phishin", "We were fishin' at the lake."),
        ] {
            XCTAssertEqual(corrected(text, entries: [entry]), text)
        }
    }

    func testTwoJoinedWordsBecomeTheEntryTheySoundLike() {
        for word in ["floorware", "Floorware"] {
            XCTAssertEqual(
                corrected("We keep the \(word) in the kitchen.", entries: ["Phlorewhere"]),
                "We keep the Phlorewhere in the kitchen."
            )
        }
    }

    func testLowercaseWordIsNoOrdinaryWordHeardWrong() {
        let text = "We put the drumbod on the table."
        XCTAssertEqual(corrected(text, entries: ["Trumpet"]), text)
        XCTAssertEqual(
            corrected("We put the Drumbod on the table.", entries: ["Trumpet"]),
            "We put the Trumpet on the table."
        )
    }

    func testPluralNeedsToSoundCloserThanTheEntry() {
        let text = "We saw two winapisos at the store."
        XCTAssertEqual(corrected(text, entries: ["Winnipesaukee"]), text)
    }

    func testAnotherNameThanAWellKnownOneStays() {
        let text = "We saw Potro at the store."
        XCTAssertEqual(corrected(text, entries: ["Pablo"]), text)
    }

    func testAbbreviationIsNotReadAsOneOfItsWords() {
        let text = "I will call when Dr. Miller is back in the office."
        XCTAssertEqual(corrected(text, entries: ["Wendrive"]), text)
    }

    func testAbbreviationStaysApartFromAnother() {
        let text = "The date of the meeting is still TBD for now."
        for entry in ["DBT", "dbt"] {
            XCTAssertEqual(corrected(text, entries: [entry]), text)
        }
    }

    func testAbbreviationStaysApartFromAnEntryWithOtherConsonants() {
        let text = "We talked about the GRAXON meeting this morning."
        XCTAssertEqual(corrected(text, entries: ["Klaxon"]), text)
        XCTAssertEqual(
            corrected("We rented a cabin on WINAPASAKI for the summer.", entries: ["Winnipesaukee"]),
            "We rented a cabin on Winnipesaukee for the summer."
        )
    }

    func testHalfOfAHyphenatedWordIsNoEntryOfItsOwnUnlessItIsUnknown() {
        let text = "She keeps a three-potter bee on the table."
        XCTAssertEqual(corrected(text, entries: ["Potterby"]), text)
        XCTAssertEqual(
            corrected("We like the winapasaki-based story the most.", entries: ["Winnipesaukee"]),
            "We like the Winnipesaukee-based story the most."
        )
    }

    func testEverydayWordsNeedTheSoundOfTheEntry() {
        let text = "They sent or any of them stay at home."
        XCTAssertEqual(corrected(text, entries: ["Santorini"]), text)
        XCTAssertEqual(
            corrected("We went to the barn a bee was in.", entries: ["Barnaby"]),
            "We went to the Barnaby was in."
        )
    }

    func testEverydayWordsOfALongerEntryMayDifferInOne() {
        let entries = ["Open Your Window"]
        XCTAssertEqual(
            corrected("We watched the open or window video again.", entries: entries),
            "We watched the Open Your Window video again."
        )
        for text in ["We were open for a window of time.", "Is it open? Or window shopping only?"] {
            XCTAssertEqual(corrected(text, entries: entries), text)
        }
    }

    func testNameEndingInSIsNoPlural() {
        let text = "We had lunch with Connors at the store."
        XCTAssertEqual(corrected(text, entries: ["Conor"]), text)
        XCTAssertEqual(
            corrected("We had lunch with Connor's dad at the store.", entries: ["Conor"]),
            "We had lunch with Conor's dad at the store."
        )
    }

    func testKnownWordsWithAnotherConsonantStay() {
        let text = "We walked in the valley field in the morning."
        XCTAssertEqual(corrected(text, entries: ["Sally Field"]), text)
    }

    func testAddressesAndPathsStay() {
        for address in ["winapasaki@example.com", "www.winapasaki.com", "docs/winapasaki", "winapasaki.md"] {
            let text = "Please look at \(address) before you go."
            XCTAssertEqual(corrected(text, entries: ["Winnipesaukee"]), text)
        }
        XCTAssertEqual(
            corrected("We went to winapasaki.", entries: ["Winnipesaukee"]),
            "We went to Winnipesaukee."
        )
    }

    func testEntrysSymbolsAreNeitherRepeatedNorInvented() {
        let cases = [
            ("Winnipesaukee!", "We went to winapasaki! It was good.", "We went to Winnipesaukee! It was good."),
            ("Winnipesaukee!", "We went to winapasaki for the day.", "We went to Winnipesaukee! for the day."),
            ("Winnipesaukee!", "We like all the winapasakis we saw.", "We like all the winapasakis we saw."),
            ("Marigot!", "We saw two maregotts at the lake.", "We saw two maregotts at the lake."),
            ("Winnipesaukee+", "We went to winapasaki for the day.", "We went to winapasaki for the day."),
        ]
        for (entry, text, expected) in cases {
            XCTAssertEqual(corrected(text, entries: [entry]), expected)
        }
    }

    func testLettersWithoutADecompositionAreSaidLikeTheirPlainSpelling() {
        XCTAssertEqual(
            corrected("I met lukas at the store.", entries: ["Łukasz"]),
            "I met Łukasz at the store."
        )
    }

    func testPluralAfterAHissIsWrittenAsEnglishWritesIt() {
        XCTAssertEqual(
            corrected("There are two feelixes at the school.", entries: ["Felix"]),
            "There are two Felixes at the school."
        )
    }

    func testEntriesThatSoundTheSameAreChosenBySpellingInAnyOrder() {
        let text = "I asked Aydan to come along with us."
        for entries in [["Ayden", "Aden"], ["Aden", "Ayden"]] {
            XCTAssertEqual(corrected(text, entries: entries), "I asked Ayden to come along with us.")
        }
    }

    func testEntrySaidAloneNeedsEnglishSpeech() {
        XCTAssertEqual(corrected("Winapasaki.", entries: ["Winnipesaukee"], language: "en-US"), "Winnipesaukee.")
        XCTAssertEqual(corrected("Winapasaki.", entries: ["Winnipesaukee"]), "Winapasaki.")
        XCTAssertEqual(corrected("Winapasaki.", entries: ["Winnipesaukee"], language: "de"), "Winapasaki.")
    }

    func testWordBesideAnEntryInAShortTextStays() {
        XCTAssertEqual(corrected("Hi Katelyn.", entries: ["Caitlyn"], language: "en"), "Hi Caitlyn.")
        XCTAssertEqual(corrected("Hi Katelyn.", entries: ["Caitlyn"]), "Hi Caitlyn.")
        XCTAssertEqual(corrected("Hi Katelyn.", entries: ["Caitlyn"], language: "de"), "Hi Katelyn.")
        XCTAssertEqual(corrected("Hey Martello.", entries: ["Martell"], language: "en"), "Hey Martello.")
    }

    func testTextInAnotherLanguageStays() {
        let text = "We rented a cabin on winapasaki for the summer."
        XCTAssertEqual(corrected(text, entries: ["Winnipesaukee"], language: "fr"), text)
    }

    private func corrected(_ text: String, entries: [String], language: String? = nil) -> String {
        let matcher = DictionaryMatcher()
        matcher.rebuildIndex(entries: entries.map { DictionaryEntry(phrase: $0) })
        return TextLinguistics.$processingLanguageCode.withValue(language) { matcher.apply(to: text).text }
    }
}
