import KeyVoxPronunciation
import XCTest
@testable import KeyVoxCore

@MainActor
final class DictionarySymbolMatchingTests: LinguisticAnalyzerTestCase {
    func testNeverRepeatsSymbolsThatAreAlreadyWritten() async {
        for phrase in ["C++", "C#", "Yahoo!", ".NET", "Acme Inc.", "Ph.D.", "Dunkin'", "AT&T"] {
            for surroundings in ["%", "Try % now", "(%)", "“%”", "%, then", "Is it %?", "Now %'s turn", "% %"] {
                let correct = surroundings.replacingOccurrences(of: "%", with: phrase)
                let lowercase = surroundings.replacingOccurrences(of: "%", with: phrase.lowercased())

                XCTAssertEqual(apply([phrase], to: correct), correct)
                XCTAssertEqual(apply([phrase], to: lowercase), correct)
            }
        }
    }

    func testRecognizesAnEntrysSymbolsInTheirOtherForms() async {
        let cases = [
            ("\"Big Mike\" Turner", "Ask “big mike” turner first.", "Ask \"Big Mike\" Turner first."),
            ("...And Justice", "Play …and justice now.", "Play ...And Justice now."),
            ("Hold On…", "Play hold on... now.", "Play Hold On… now."),
            ("Turbo V11²", "The turbo v11² is here.", "The Turbo V11² is here."),
        ]
        for (phrase, text, expected) in cases {
            XCTAssertEqual(apply([phrase], to: text), expected)
            XCTAssertEqual(apply([phrase], to: expected), expected)
        }
    }

    func testKeepsEntriesWithATypographicApostropheThatAreAlreadyWritten() async {
        for phrase in ["O’Brien", "Wendy’s", "L’Oréal", "Uncle Ben’s", "D’Artagnan’s Tale"] {
            for surroundings in ["%", "Near % today", "(%)", "Is it %?", "% and %"] {
                let correct = surroundings.replacingOccurrences(of: "%", with: phrase)
                XCTAssertEqual(apply([phrase], to: correct), correct)
            }
        }
    }

    func testDoesNotAddSymbolsToOrdinaryWordsAndLetters() async {
        let cases = [
            ("C++", "I got a C in chemistry."),
            ("C#", "The song is in C minor."),
            ("F#", "He said the f word."),
            (".NET", "The net result is zero."),
            ("Go!", "We go home now."),
            ("Disney+", "We drove to Disney."),
            ("AT&T", "The car is at t junction."),
            ("AT&T", "We meet at tea time."),
            ("AT&T", "At tea time we meet."),
            ("A/B", "There was a bee."),
            ("A-10", "It is a 10 minute walk."),
            ("To-Do", "I have to do it."),
        ]
        for (phrase, text) in cases {
            XCTAssertEqual(apply([phrase], to: text), text, phrase)
        }
    }

    func testAddsSilentSymbolsToWordsThatMeanTheEntry() async {
        let cases = [
            ("Yahoo!", "We searched on Yahoo again.", "We searched on Yahoo! again."),
            ("Flickr!", "We found it on flicker.", "We found it on Flickr!."),
            ("Acme Inc.", "She joined acme inc last spring.", "She joined Acme Inc. last spring."),
            ("Coca-Cola", "Two coca cola please.", "Two Coca-Cola please."),
            ("T-Shirt", "Wash the t shirt.", "Wash the T-Shirt."),
            ("In-N-Out", "Lunch at in n out today.", "Lunch at In-N-Out today."),
        ]
        for (phrase, text, expected) in cases {
            XCTAssertEqual(apply([phrase], to: text), expected)
        }
    }

    func testMatchesLettersAndDigitsSaidOneByOne() async {
        let cases = [
            ("U-2", "They saw the u 2 land.", "They saw the U-2 land."),
            ("U-2", "They saw the u two land.", "They saw the U-2 land."),
            ("I/O", "Check the i o port.", "Check the I/O port."),
            ("A/B", "We ran a b test.", "We ran A/B test."),
            ("AT&T", "She called a t t again.", "She called AT&T again."),
            ("Who?", "He saw the w h o live.", "He saw the Who? live."),
        ]
        for (phrase, text, expected) in cases {
            XCTAssertEqual(apply([phrase], to: text), expected)
        }
    }

    func testKeepsLettersAndDigitsThatDoNotSpellTheEntry() async {
        let cases = [
            ("A/B", "Say a b c slowly."),
            ("A/B", "Choose a, b or both."),
            ("A/C", "She got a C in chemistry."),
            ("A-4", "He signed a 4 year deal."),
            ("A-4", "He signed a four-year deal."),
            ("S/A", "It’s a good idea."),
        ]
        for (phrase, text) in cases {
            XCTAssertEqual(apply([phrase], to: text), text)
        }
    }

    func testCorrectsSoundAlikesOfShortEntriesWithSymbols() async {
        let cases = [
            ("Dr. Ko", "Ask Dr. Coe about it.", "Ask Dr. Ko about it."),
            ("Hi-Fi", "We bought a high fi yesterday.", "We bought a Hi-Fi yesterday."),
            ("Yo-Yo", "He found yo yo there.", "He found Yo-Yo there."),
            ("24/7", "We are open twenty four seven.", "We are open 24/7."),
        ]
        for (phrase, text, expected) in cases {
            XCTAssertEqual(apply([phrase], to: text), expected)
        }
    }

    func testTakesClosingPunctuationWrittenAfterASpace() async {
        XCTAssertEqual(apply(["Kazoo!"], to: "Say kazoo ! now"), "Say Kazoo! now")
        XCTAssertEqual(apply(["Acme Inc."], to: "An acme inc .org page"), "An Acme Inc. .org page")
    }

    func testKeepsTheWordAfterAnEntryThatEndsInOneLetter() async {
        XCTAssertEqual(apply(["AT&T"], to: "I left AT&T today."), "I left AT&T today.")
        XCTAssertEqual(apply(["R&D"], to: "Send the r&d data."), "Send the R&D data.")
        XCTAssertEqual(apply(["AT&T"], to: "We met at a date."), "We met at a date.")
        for text in ["I saw L’Occitane and left.", "I saw l’occitane and left."] {
            XCTAssertEqual(apply(["L’Occitane"], to: text), "I saw L’Occitane and left.")
        }
    }

    func testDoesNotTakeThePartOfALongerNameForAnEntryWithALeadingSymbol() async {
        for text in ["Open example.net now.", "She knows ASP.NET well."] {
            XCTAssertEqual(apply([".NET"], to: text), text)
        }
    }

    func testTellsEntriesApartThatDifferOnlyInSymbols() async {
        XCTAssertEqual(apply(["C++", "C#"], to: "Both c# and c++ beat plain C."), "Both C# and C++ beat plain C.")
    }

    func testKeepsThePossessiveEndingAfterEveryEntryLength() async {
        let phrases = [
            "KeyVox", "NASA", "R&D", "Stable Diffusion", "Jean-Luc Picard", "Google Cloud Platform",
            "Snow White and the Seven Dwarfs",
        ]
        for phrase in phrases {
            for ending in ["'s", "’s"] {
                XCTAssertEqual(
                    apply([phrase], to: "I like \(phrase.lowercased())\(ending) story."),
                    "I like \(phrase)\(ending) story."
                )
            }
        }
    }

    func testDoesNotRepeatThePossessiveEndingOfAnEntry() async {
        for text in ["I like trader joe's snacks.", "I like trader jo's snacks."] {
            XCTAssertEqual(apply(["Trader Joe's"], to: text), "I like Trader Joe's snacks.")
        }
    }

    func testMatchesStraightAndTypographicApostrophes() async {
        for entryApostrophe in ["'", "’"] {
            for textApostrophe in ["'", "’"] {
                XCTAssertEqual(
                    apply(["O\(entryApostrophe)Brien"], to: "I met o\(textApostrophe)brien there."),
                    "I met O\(entryApostrophe)Brien there."
                )
            }
        }
        XCTAssertEqual(apply(["O'Brien"], to: "Oh Brian, stop."), "Oh Brian, stop.")
        XCTAssertEqual(apply(["Wendy’s"], to: "Wendy was here."), "Wendy was here.")
        XCTAssertEqual(apply(["OpenAI"], to: "l’équipe d’openai"), "l’équipe d’OpenAI")
    }

    func testReplacesTheSpokenLetterBeforeAnApostropheWithTheEntry() async {
        for apostrophe in ["'", "’"] {
            let phrase = "O\(apostrophe)Malley Farms"
            XCTAssertEqual(apply([phrase], to: "We love O Maley Farms."), "We love \(phrase).")
        }
    }

    func testMatchesTheWordOfAnEntryThatBeginsWithATypographicApostrophe() async {
        XCTAssertEqual(apply(["’80s"], to: "Songs of the 80s."), "Songs of the ’80s.")
        XCTAssertEqual(apply(["’Twas"], to: "Say twas again."), "Say ’Twas again.")
    }

    func testMatchesPlainSpellingsOfLettersWithoutADecomposition() async {
        let cases = [
            ("Weiß", "Weiss"), ("Cœur", "Coeur"), ("Søren", "Soren"), ("Łukasz", "Lukasz"), ("Æsir", "Aesir"), ("Þór", "Thor"),
        ]
        for (phrase, plain) in cases {
            XCTAssertEqual(apply([phrase], to: "I saw \(plain) there."), "I saw \(phrase) there.")
            XCTAssertEqual(apply([phrase], to: "I saw \(phrase) there."), "I saw \(phrase) there.")
        }
        XCTAssertEqual(apply(["Weiß"], to: "Wei is there."), "Wei is there.")
    }

    private func apply(_ phrases: [String], to text: String) -> String {
        let matcher = DictionaryMatcher()
        matcher.rebuildIndex(entries: phrases.map { DictionaryEntry(phrase: $0) })
        return matcher.apply(to: text).text
    }
}
