import XCTest
@testable import KeyVoxStyleRewrite

@MainActor
final class SkippedPassageRestorerTests: LinguisticAnalyzerTestCase {
    private let skipped = "um the north trail floods every spring, so hikers should carry spare boots, maps, and rope."
    private let rewrittenSkipped = "The north trail floods every spring, so hikers should carry spare boots, maps, and rope."

    func testCompleteRewriteNeedsNoSecondCall() async throws {
        let dictated = "Um welcome to camp. \(rewrittenSkipped) Dinner starts at six."
        let rewritten = "Welcome to camp. \(rewrittenSkipped) Dinner starts at six."
        let responder = StyleRewriteTestRecordingResponder { _ in rewritten }

        let output = try await rewrite(dictated, with: responder)

        XCTAssertEqual(output, rewritten)
        XCTAssertEqual(responder.requestedTexts, [dictated])
    }

    func testEveryStyleRewritesOnlyTheSkippedPassageAgain() async throws {
        let dictated = "Welcome to camp.\n\n\(skipped)\n\nDinner starts at six."
        let expected: [StyleRewriteStyle: String] = [
            .casual: "Welcome to camp.\n\n\(rewrittenSkipped)\n\nDinner starts at six.",
            .polished: "Welcome to camp.\n\n\(rewrittenSkipped)\n\nDinner starts at six.",
            .chill: ChillHeuristicFormatter().format(
                "Welcome to camp.\n\n\(rewrittenSkipped)\n\nDinner starts at six."
            ),
        ]

        for style in StyleRewriteStyle.allCases where style.usesModelRewrite {
            let responder = StyleRewriteTestRecordingResponder { text in
                text == dictated ? "Welcome to camp. Dinner starts at six." : self.rewrittenSkipped
            }
            let request = try XCTUnwrap(StyleRewriteDictationConfiguration.request(for: style, baseText: dictated))
            let result = await StyleRewriteTextTransformer(chunkResponderProvider: { _ in responder })
                .transform(request)

            XCTAssertEqual(result.finalText, expected[style])
            XCTAssertTrue(result.applied)
            XCTAssertEqual(responder.requestedTexts, [dictated, skipped])
        }
    }

    func testDictatedWordsReturnWhenTheSecondCallFailsOrSkipsAgain() async throws {
        let dictated = "Welcome to camp. \(rewrittenSkipped) Dinner starts at six."
        let secondCalls: [(String) throws -> String] = [
            { _ in throw StyleRewriteBackendError.generationFailed("test") },
            { _ in "" },
            { _ in "The north trail." },
        ]

        for secondCall in secondCalls {
            let responder = StyleRewriteTestRecordingResponder { text in
                text == dictated ? "Welcome to camp. Dinner starts at six." : try secondCall(text)
            }
            let output = try await rewrite(dictated, with: responder)
            XCTAssertEqual(output, dictated)
            XCTAssertEqual(responder.requestedTexts.count, 2)
        }
    }

    func testSpokenNumberIsOnlyMissingTogetherWithOtherWords() async throws {
        let spoken = "four one one one two three four five six seven eight nine zero double one two three"
        let alone = "My card number is \(spoken). Dinner starts at six."
        let aloneRewritten = "My card number is 4111 2345 6789 0112 3. Dinner starts at six."
        let aloneResponder = StyleRewriteTestRecordingResponder { _ in aloneRewritten }
        let aloneOutput = try await rewrite(alone, with: aloneResponder)
        XCTAssertEqual(aloneOutput, aloneRewritten)
        XCTAssertEqual(aloneResponder.requestedTexts.count, 1)

        let order = "Tell Marta her new garden table ships Monday, and the tracking code is"
        let dictated = "Welcome to camp. \(order) \(spoken). Dinner starts at six."
        let responder = StyleRewriteTestRecordingResponder { text in
            text == dictated ? "Welcome to camp. Dinner starts at six." : "\(order) 4111 2345 6789 0112 3."
        }
        let output = try await rewrite(dictated, with: responder)
        XCTAssertEqual(output, "Welcome to camp. \(order) 4111 2345 6789 0112 3. Dinner starts at six.")
    }

    func testPassageInsideASentenceJoinsWithoutANewSentence() async throws {
        let passage = "bring two ladders, green paint, seven brushes, and Marta's old toolbox upstairs because"
        let dictated = "Before lunch, please \(passage) everyone starts work at noon."
        let responder = StyleRewriteTestRecordingResponder { text in
            text == dictated
                ? "Before lunch, please everyone starts work at noon."
                : "Bring two ladders, green paint, seven brushes, and Marta's old toolbox upstairs because."
        }

        let output = try await rewrite(dictated, with: responder)

        XCTAssertEqual(output, dictated)
    }

    func testPassageAtTheStartOrEndJoinsAsItsOwnSentence() async throws {
        for (dictated, short) in [
            ("\(rewrittenSkipped) Dinner starts at six.", "Dinner starts at six."),
            ("Dinner starts at six. \(rewrittenSkipped)", "Dinner starts at six."),
        ] {
            let responder = StyleRewriteTestRecordingResponder { text in
                text == dictated ? short : self.rewrittenSkipped
            }
            let output = try await rewrite(dictated, with: responder)
            XCTAssertEqual(output, dictated)
        }
    }

    func testSentenceEndAddedByTheRewriteStaysBeforeThePassage() async throws {
        let dictated = "I think the bridge is safe we measured each cable twice, replaced nine rusty bolts, and tested every light."
        let passage = "we measured each cable twice, replaced nine rusty bolts, and tested every light."
        let responder = StyleRewriteTestRecordingResponder { text in
            text == dictated ? "I think the bridge is safe." : text
        }

        let output = try await rewrite(dictated, with: responder)

        XCTAssertEqual(responder.requestedTexts.last, passage)
        XCTAssertEqual(
            output,
            "I think the bridge is safe. We measured each cable twice, replaced nine rusty bolts, and tested every light."
        )
    }

    func testPassageNeverStartsInsideAnAmount() async throws {
        let rest = "before tax. Please ask the garage to send the invoice by email and tell them we need the van back Monday."
        for (dictated, short, expected) in [
            (
                "The repair came to one hundred and forty dollars and fifty cents \(rest)",
                "The repair came to $140 and $50.",
                "The repair came to $140.50 \(rest)"
            ),
            (
                "The repair came to $121.88 \(rest)",
                "The repair came to $121, and $21.88.",
                "The repair came to $121.88 \(rest)"
            ),
        ] {
            let output = await repaired(dictated, modelReply: short)
            XCTAssertEqual(output, expected)
        }
    }

    func testMarksInFrontOfTheNextKeptWordStay() async throws {
        for (dictatedNext, keptNext) in [
            ("10 bucks was the tip.", " $10 was the tip."),
            ("The dinner starts at six.", "\n- The dinner starts at six."),
            ("Two, the dinner starts at six.", "\n2. The dinner starts at six."),
        ] {
            let output = await repaired(
                "Welcome to camp. \(rewrittenSkipped) \(dictatedNext)",
                modelReply: "Welcome to camp.\(keptNext)"
            )
            XCTAssertEqual(output, "Welcome to camp. \(rewrittenSkipped)\(keptNext)")
        }
    }

    func testDateNextToAPassageKeepsItsDay() async throws {
        let passage = "Please ask the garage to send the invoice by email and tell them we need the van back Monday."
        for (dictatedBefore, dictatedAfter, before, after) in [
            ("The party is on the fifth of May.", "See you there.", "The party is on May 5.", "See you there."),
            ("The party is on the fifth of May.", "See you there.", "The party is on May 5th.", "See you there."),
            ("The party is great.", "The fifth of May works.", "The party is great.", "May 5 works."),
        ] {
            let output = await repaired(
                "\(dictatedBefore) \(passage) \(dictatedAfter)",
                modelReply: "\(before) \(after)"
            )
            XCTAssertEqual(output, "\(before) \(passage) \(after)")
        }
    }

    func testPassageKeepsItsFirstWordsWhenTheNextSentenceWasRewrittenToo() async throws {
        let passage = "Please ask the garage to send the invoice by email and tell them we need the van back Monday."
        let output = await repaired(
            "The party is great. \(passage) The twenty people came.",
            modelReply: "The party is great. The 20 people came."
        )
        XCTAssertEqual(output, "The party is great. \(passage) The 20 people came.")
    }

    /// The final text when the second attempt changes nothing.
    private func repaired(_ dictated: String, modelReply: String) async -> String {
        let responder = StyleRewriteTestRecordingResponder { $0 == dictated ? modelReply : $0 }
        guard let request = StyleRewriteDictationConfiguration.request(for: .casual, baseText: dictated) else { return "" }
        return await StyleRewriteTextTransformer(chunkResponderProvider: { _ in responder }).transform(request).finalText
    }

    private func rewrite(_ dictated: String, with responder: any TextTransformChunkResponding) async throws -> String {
        let request = try XCTUnwrap(StyleRewriteDictationConfiguration.request(for: .casual, baseText: dictated))
        return await TextTransformChunkRunner(planner: TextTransformChunkPlanner(), responder: responder)
            .transform(request)
            .finalText
    }
}
