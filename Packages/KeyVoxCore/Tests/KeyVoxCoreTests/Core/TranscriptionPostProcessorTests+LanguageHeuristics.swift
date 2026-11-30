import Foundation
import XCTest
@testable import KeyVoxCore

@MainActor
extension TranscriptionPostProcessorTests {
    func testPostProcessorDoesNotRewriteMismatchedSpelledUppercaseSequences() async {
        let processor = TranscriptionPostProcessor()
        let entries = [
            DictionaryEntry(phrase: "ChatGPT"),
            DictionaryInitialEntries.keyVox,
        ]
        let inputs = [
            "But as that got better, this got worse.",
            "But as chat GOT better, this got worse.",
            "But as THAT, GOT better, this got worse.",
        ]

        for input in inputs {
            let output = processor.process(
                input,
                dictionaryEntries: entries,
                renderMode: .multiline
            )
            XCTAssertEqual(output, input)
        }

        let phoneticUppercaseOutput = processor.process(
            "But as chat GBT got better, this got worse.",
            dictionaryEntries: entries,
            renderMode: .multiline
        )
        XCTAssertEqual(phoneticUppercaseOutput, "But as ChatGPT got better, this got worse.")
    }

    func testRewritesMergedDictionaryTokenToCanonicalTwoTokenPhrase() async {
        let processor = TranscriptionPostProcessor()
        let entries = [DictionaryEntry(phrase: "Mister PinupCA")]

        let output = processor.process(
            "MrBeast went to McDonald's to get some McNuggets with MrPinupCA.",
            dictionaryEntries: entries,
            renderMode: .multiline
        )

        XCTAssertEqual(output, "MrBeast went to McDonald's to get some McNuggets with Mister PinupCA.")
    }

    func testPreservesLeadingMrBeastClauseWithDictionaryBrand() async {
        let processor = TranscriptionPostProcessor()
        let entries = [DictionaryEntry(phrase: "Mister PinupCA")]

        let output = processor.process(
            "MrBeast went to McDonald's to get some McNuggets with Mister PinupCA.",
            dictionaryEntries: entries,
            renderMode: .multiline
        )

        XCTAssertEqual(output, "MrBeast went to McDonald's to get some McNuggets with Mister PinupCA.")
    }

    func testDoesNotLowercaseLeadingInitialismTokenThatIsNotWebsite() async {
        let processor = TranscriptionPostProcessor()
        let entries = [DictionaryEntry(phrase: "Mister PinupCA")]

        let output = processor.process(
            "B.D.MrBeast went to McDonald's to get some McNuggets with Mr. PinupCA.",
            dictionaryEntries: entries,
            renderMode: .multiline
        )

        XCTAssertEqual(output, "B.D.MrBeast went to McDonald's to get some McNuggets with Mister PinupCA.")
    }

    func testStillLowercasesKnownWebsiteDomainsInSentence() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Please visit WWW.KeyVox.APP for updates.",
            dictionaryEntries: [],
            renderMode: .multiline
        )

        XCTAssertEqual(output, "Please visit www.keyvox.app for updates.")
    }

    func testLowercasesBareWebsiteWithLongTopLevelDomain() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Please visit KEYVOX.PHOTOGRAPHY for updates.",
            dictionaryEntries: [],
            renderMode: .multiline
        )

        XCTAssertEqual(output, "Please visit keyvox.photography for updates.")
    }

    func testCollapsesSingleCharacterSpamRun() async {
        let processor = TranscriptionPostProcessor()
        let spam = String(repeating: "j", count: 140)

        let output = processor.process(
            spam,
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "J")
    }
    func testCollapsesUnicodeCircleCharacterSpamRun() async {
        let processor = TranscriptionPostProcessor()
        let spam = String(repeating: "◯", count: 120)

        let output = processor.process(
            spam,
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "◯")
    }
    func testRandomizedCharacterSpamRunsAreCollapsed() async {
        let processor = TranscriptionPostProcessor()
        var rng = SeededGenerator(state: 0xC0FFEE123456789)
        let characters = Array("abcdefghijklmnopqrstuvwxyz0123456789@#$_-+=*")
            + ["◯", "○", "◎", "●", "◉", "◌"]

        for _ in 0..<60 {
            let character = characters[Int.random(in: 0..<characters.count, using: &rng)]
            let runLength = Int.random(in: 16...220, using: &rng)
            let spam = String(repeating: String(character), count: runLength)

            let output = processor.process(
                "prefix \(spam) suffix",
                dictionaryEntries: [],
                renderMode: .singleLineInline
            )

            XCTAssertFalse(
                containsCharacterSpamRun(output),
                "Expected spam run to be collapsed for character='\(character)' length=\(runLength). Output=\(output)"
            )
            let normalizedOutput = output.lowercased()
            XCTAssertTrue(normalizedOutput.contains("prefix"))
            XCTAssertTrue(normalizedOutput.contains("suffix"))
        }
    }
    func testCollapsesExcessiveLaughterSpamRuns() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "haha haha haha haha haha haha haha haha haha haha ha",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Haha haha haha haha")
    }
    func testPreservesShortLaughterRunsWithoutSpamCollapse() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "haha haha haha",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Haha haha haha")
    }
    func testExpandsHahaHaTripletShorthand() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "haha ha",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Ha ha ha")
    }
    func testNormalizesHaHaToHaha() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Ha ha that was funny",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Haha that was funny.")
    }
    func testRemovesHyphensFromLaughter() async {
        let processor = TranscriptionPostProcessor()

        XCTAssertEqual(
            processor.process("Ha-ha that was funny", dictionaryEntries: [], renderMode: .singleLineInline),
            processor.process("Ha ha that was funny", dictionaryEntries: [], renderMode: .singleLineInline)
        )
        XCTAssertEqual(
            processor.process("ha-ha-ha", dictionaryEntries: [], renderMode: .singleLineInline),
            processor.process("ha ha ha", dictionaryEntries: [], renderMode: .singleLineInline)
        )
        XCTAssertEqual(
            processor.process("ha-ha-ha-ha", dictionaryEntries: [], renderMode: .singleLineInline),
            processor.process("ha ha ha ha", dictionaryEntries: [], renderMode: .singleLineInline)
        )
        XCTAssertEqual(
            processor.process("haha-haha", dictionaryEntries: [], renderMode: .singleLineInline),
            processor.process("haha haha", dictionaryEntries: [], renderMode: .singleLineInline)
        )
    }
    func testKeepsHyphenatedWordsThatOnlyContainLaughterLetters() async {
        let normalizer = LaughterNormalizer()

        XCTAssertEqual(normalizer.normalize(in: "aha-ha"), "aha-ha")
        XCTAssertEqual(normalizer.normalize(in: "ha-hat"), "ha-hat")
        XCTAssertEqual(normalizer.normalize(in: "mwa-ha-ha"), "mwa-ha-ha")
        XCTAssertEqual(normalizer.normalize(in: "ha-ha-hat"), "ha-ha-hat")
    }
    func testKeepsHyphenatedLaughterInsideAddresses() async {
        let normalizer = LaughterNormalizer()

        XCTAssertEqual(normalizer.normalize(in: "visit ha-ha.com today"), "visit ha-ha.com today")
        XCTAssertEqual(normalizer.normalize(in: "email ha-ha@example.com now"), "email ha-ha@example.com now")
        XCTAssertEqual(normalizer.normalize(in: "go to www.ha-ha.org"), "go to www.ha-ha.org")
    }
    func testRemovesHyphensFromLaughterNextToPunctuation() async {
        let normalizer = LaughterNormalizer()

        XCTAssertEqual(normalizer.normalize(in: "That was funny, ha-ha."), "That was funny, haha.")
        XCTAssertEqual(normalizer.normalize(in: "\"Ha-ha,\" she said"), "\"haha,\" she said")
    }
    func testLowercasesUppercaseReactionTokens() async {
        let normalizer = LaughterNormalizer()

        XCTAssertEqual(
            normalizer.normalize(in: "LOL LMAO LMFAO OMG WTF"),
            "lol lmao lmfao omg wtf"
        )
        XCTAssertEqual(
            normalizer.normalize(in: "I said LOL to that joke"),
            "I said lol to that joke"
        )
        XCTAssertEqual(
            normalizer.normalize(in: "LOL! That's funny."),
            "lol! That's funny."
        )
        XCTAssertEqual(
            normalizer.normalize(in: "WTF happened here? OMG this is crazy."),
            "wtf happened here? omg this is crazy."
        )
    }
    func testKeepsBetweenColonPhraseLiteral() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Let's pick between colon McDonalds or Burger King",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Let's pick between colon McDonalds or Burger King.")
    }
    func testKeepsBetweenColinPhraseLiteral() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Let's pick between Colin McDonalds or Burger King",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Let's pick between Colin McDonalds or Burger King.")
    }
    func testNormalizesCommaDelimitedColonPhraseToPunctuation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "I'm going to the store, colon, to buy some groceries.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "I'm going to the store: To buy some groceries.")
    }
    func testNormalizesCommaDelimitedLowercaseColinPhraseToPunctuation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Example, colin, exhibit A",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Example: Exhibit A")
    }
    func testRemovesTerminalPeriodForShortStandaloneColonAssociation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Example, colon, exhibit A.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Example: Exhibit A")
    }
    func testNormalizesCommaDelimitedCapitalizedColinPhraseToPunctuation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "I'm going to the store, Colin, to buy some groceries.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "I'm going to the store: To buy some groceries.")
    }
    func testNormalizesCommaDelimitedColinBeforeListToPunctuation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Here's what we need, Colin, apples and pears.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Here's what we need: Apples and pears")
    }
    func testKeepsCommaDelimitedDictionaryNameLiteral() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "I met, Collin, yesterday at lunch.",
            dictionaryEntries: [DictionaryEntry(phrase: "Collin")],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "I met, Collin, yesterday at lunch.")
    }
    func testKeepsHyphenatedColonWordLiteral() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Use a semi-colon here",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Use a semi-colon here.")
    }
    func testKeepsColonWordEndingDeterminerPhraseAtSentenceEnd() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Write the word colon. Then stop.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Write the word colon. Then stop.")
    }
    func testKeepsColonWordInsideDictionaryName() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "I met Kristen Colon yesterday",
            dictionaryEntries: [DictionaryEntry(phrase: "Kristen Colon")],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "I met Kristen Colon yesterday.")
    }
    func testKeepsListedColonPhraseLiteral() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "The scan showed the sigmoid colon was healthy",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "The scan showed the sigmoid colon was healthy.")
    }

    func testNormalizesColinSentenceBetweenSentencesToPunctuation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "I have some news for the team. Colin. We won the regional game on Friday night.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "I have some news for the team: We won the regional game on Friday night.")
    }

    func testNormalizesColinSentenceBeforeParagraphBreakAndKeepsTheBreak() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Here is the plan for the week. Colin.\n\nWe start the painting on Monday.",
            dictionaryEntries: [],
            renderMode: .multiline
        )

        XCTAssertEqual(output, "Here is the plan for the week:\n\nWe start the painting on Monday.")
    }

    func testNormalizesColinSentenceAtDictationEndToPunctuation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "These are the things we need for the trip. Colin.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "These are the things we need for the trip:")
    }

    func testNormalizesColinAfterClauseFollowingGreetingToPunctuation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Hey, here is everything I packed for the trip, Colin.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Hey, here is everything I packed for the trip:")
    }

    func testNormalizesCommaDelimitedColinAtDictationEndToPunctuation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Here is everything I packed for the trip, Colin.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Here is everything I packed for the trip:")
    }

    func testKeepsColinAddressedAfterGreetingFarewellOrThanksLiteral() async {
        let processor = TranscriptionPostProcessor()

        for input in [
            "Thank you so much for the help, Colin.",
            "Okay, goodbye, Colin.",
            "Hey, Colin.",
            "See you tomorrow, Colin.",
            "Good morning, Colin, the meeting moved to noon.",
        ] {
            let output = processor.process(input, dictionaryEntries: [], renderMode: .singleLineInline)

            XCTAssertEqual(output, input)
        }
    }

    func testNormalizesColinOpeningSentenceAfterSentenceToPunctuation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Here is what I learned on the trip. Colin, the river was higher than we expected.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Here is what I learned on the trip: The river was higher than we expected.")
    }

    func testKeepsColinOpeningSentenceAfterGreetingLiteral() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Good morning. Colin, the meeting moved to noon.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Good morning. Colin, the meeting moved to noon.")
    }

    func testNormalizesColinWhereverTheTranscriberPunctuatesAroundIt() async {
        let processor = TranscriptionPostProcessor()
        let before = "Here is the plan for the weekend"
        let after = "we leave early on Saturday"
        let joined = "Here is the plan for the weekend: We leave early on Saturday."

        let cases: [(input: String, expected: String)] = [
            ("\(before). Colin, \(after).", joined),
            ("\(before). Colin. \(after).", joined),
            ("\(before), Colin. \(after).", joined),
            ("\(before)! Colin, \(after).", joined),
            ("\(before)? Colin, \(after).", joined),
            ("\(before).\nColin, \(after).", "Here is the plan for the weekend:\nWe leave early on Saturday."),
            ("\(before).\n\nColin.\n\n\(after).", "Here is the plan for the weekend:\n\nWe leave early on Saturday."),
            ("\(before), Colin!", "Here is the plan for the weekend:"),
            ("\(before), Colin?", "Here is the plan for the weekend:"),
            ("\(before), Colin;", "Here is the plan for the weekend:"),
        ]
        for (input, expected) in cases {
            let output = processor.process(input, dictionaryEntries: [], renderMode: .multiline)

            XCTAssertEqual(output, expected, input)
        }
    }

    func testNormalizesWrittenColonInClauseOpenedByGreetingWord() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Thanks for coming colon here is the plan for today.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Thanks for coming: Here is the plan for today.")
    }

    func testKeepsWrittenColonOpeningSentenceAsItsSubject() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "The doctor called. Colon screening starts next week.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "The doctor called. Colon screening starts next week.")
    }

    func testKeepsColinNextToSpokenPunctuationMarkLiteral() async {
        let processor = TranscriptionPostProcessor()

        let cases: [(input: String, expected: String)] = [
            ("I met Colin comma and we talked about the trip", "I met Colin, and we talked about the trip."),
            ("We finished the project period Colin will present it tomorrow", "We finished the project. Colin will present it tomorrow."),
        ]
        for (input, expected) in cases {
            let output = processor.process(input, dictionaryEntries: [], renderMode: .singleLineInline)

            XCTAssertEqual(output, expected, input)
        }
    }

    func testNormalizesSpokenColonEndingPhraseOpenedByDeterminer() async {
        let processor = TranscriptionPostProcessor()

        let cases: [(input: String, expected: String)] = [
            ("These are the main reasons colon", "These are the main reasons:"),
            ("The second rule colon wash your hands before eating", "The second rule: Wash your hands before eating"),
        ]
        for (input, expected) in cases {
            let output = processor.process(input, dictionaryEntries: [], renderMode: .singleLineInline)

            XCTAssertEqual(output, expected, input)
        }
    }

    func testNormalizesSpokenColonAfterExamplePhrase() async {
        let processor = TranscriptionPostProcessor()

        let cases: [(input: String, expected: String)] = [
            ("As a developer, you may have thoughts like colon.", "As a developer, you may have thoughts like:"),
            ("I wanted to share this, like colon.", "I wanted to share this, like:"),
            ("The recipe needs spices like colon cumin and paprika", "The recipe needs spices like: Cumin and paprika"),
            ("Bring snacks such as colon grapes and crackers", "Bring snacks such as: Grapes and crackers"),
        ]
        for (input, expected) in cases {
            let output = processor.process(input, dictionaryEntries: [], renderMode: .singleLineInline)

            XCTAssertEqual(output, expected, input)
        }
    }

    func testKeepsColinNameAfterExamplePhrase() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "I need more friends like Colin and Maya",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "I need more friends like Colin and Maya.")
    }

    func testKeepsColonWordJoinedToSentenceAfterExamplePhrase() async {
        let processor = TranscriptionPostProcessor()

        for input in [
            "Organs such as colon and liver can be affected",
            "Type a word like colon in the box",
        ] {
            let output = processor.process(input, dictionaryEntries: [], renderMode: .singleLineInline)

            XCTAssertEqual(output, input + ".", input)
        }
    }

    func testKeepsListedMedicalColonPhrasesLiteral() async {
        let processor = TranscriptionPostProcessor()

        for input in [
            "She was treated for irritable colon last spring",
            "The doctor said I should get colon screening next year",
        ] {
            let output = processor.process(input, dictionaryEntries: [], renderMode: .singleLineInline)

            XCTAssertEqual(output, input + ".", input)
        }
    }

    func testKeepsLongerNameNearColonSpellingLiteral() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "We drove Colton to practice after school",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "We drove Colton to practice after school.")
    }

    func testKeepsColinSentenceAtDictationStartLiteral() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Colin. We need to talk about the budget.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Colin. We need to talk about the budget.")
    }
    func testColonNormalizationStaysCompatibleWithWebsiteNormalization() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Please visit www.KeyVox.app, colon, support docs",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Please visit www.keyvox.app: Support docs")
    }
    func testColonNormalizationStaysCompatibleWithDictionaryBrandWords() async {
        let processor = TranscriptionPostProcessor()
        let entries = [DictionaryEntry(phrase: "Cueboard")]

        let output = processor.process(
            "Brand update, colon, cue board roadmap",
            dictionaryEntries: entries,
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Brand update: Cueboard roadmap")
    }
    func testColonNormalizationStaysCompatibleWithListFormatting() async {
        let processor = TranscriptionPostProcessor()
        let entries = [DictionaryEntry(phrase: "Cueboard")]

        let output = processor.process(
            "Project notes, colon, one cue board design two website launch",
            dictionaryEntries: entries,
            renderMode: .multiline
        )

        XCTAssertTrue(output.hasPrefix("Project notes:"))
        XCTAssertTrue(output.contains("1. Cueboard design"))
        XCTAssertTrue(output.contains("2. Website launch"))
    }
    func testKeepsStandaloneColonWordWithoutContext() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "The word colon appears here",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "The word colon appears here.")
    }
    func testNormalizesTerminalCommaDelimitedColinToPunctuation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Next task, Colin.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Next task:")
    }
    func testNormalizesBareColonAssociationLabel() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Event Colon Wedding reception",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Event: Wedding reception")
    }
    func testNormalizesCapitalizedColinAssociationLabel() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Announcement Colin, new baby.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Announcement: New baby")
    }
    func testKeepsLiteralColonPunctuationAssociation() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Big announcement: New baby",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Big announcement: New baby")
    }
    func testNormalizesCapitalizedColonAssociationWithoutCommas() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Jumping Jacks Colon an amusement park",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Jumping Jacks: An amusement park")
    }
    func testNormalizesCapitalizedColinAssociationWithTrailingComma() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Jumping Jacks Colin, an amusement park.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Jumping Jacks: An amusement park")
    }
    func testNormalizesCapitalizedColonAssociationWithTrailingPeriod() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Wild Ride Colon. Nature's Adventures.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Wild Ride: Nature's Adventures")
    }
    func testKeepsLiteralColonAssociationTitle() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Disneyland: A new adventure",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Disneyland: A new adventure")
    }
    func testNormalizesCommaDelimitedCapitalizedColinAssociationLabel() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Fantastic Saturdays, Colin, another day.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Fantastic Saturdays: Another day")
    }
    func testDoesNotRewriteSingleWordGreetingColin() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "Hi, Colin.",
            dictionaryEntries: [],
            renderMode: .singleLineInline
        )

        XCTAssertEqual(output, "Hi, Colin.")
    }
    func testNormalizesHoleInOneIdiom() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "I was golfing last week and I got a hole in one because there were opponents ahead of me",
            dictionaryEntries: [],
            renderMode: .multiline
        )

        XCTAssertEqual(output, "I was golfing last week and I got a hole-in-one because there were opponents ahead of me.")
    }
    func testHoleInOneWithTwoInProseDoesNotTriggerListFormatting() async {
        let processor = TranscriptionPostProcessor()

        let output = processor.process(
            "I was golfing last week and I got a hole in one because there were two opponents ahead of me",
            dictionaryEntries: [],
            renderMode: .multiline
        )

        XCTAssertEqual(output, "I was golfing last week and I got a hole-in-one because there were two opponents ahead of me.")
        XCTAssertFalse(output.contains("\n1. "))
        XCTAssertFalse(output.contains("\n2. "))
    }

    private func containsCharacterSpamRun(_ text: String) -> Bool {
        let regex = try! NSRegularExpression(pattern: #"([^\s])\1{15,}"#, options: [])
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state = state &* 2862933555777941757 &+ 3037000493
        return state
    }
}
