import XCTest
@testable import KeyVoxCore

@MainActor
final class DictationSeamRedecodeSessionTests: XCTestCase {
    private static let second = 16_000

    func testEachLongPauseIsDecodedEarlyThenWithTheFullWindowWhichTranscriptionFindsByItsBoundary() async throws {
        let audio = Self.speech(4) + Self.silence(2) + Self.speech(4) + Self.silence(2) + Self.speech(4)
        let redecoder = RecordingRedecoder()
        let session = try XCTUnwrap(DictationSeamRedecodeSession(redecoder: redecoder))

        await Self.stream(audio, into: session)
        let redecodes = await session.finish()

        let split = AudioParagraphChunker().split(audio)
        XCTAssertEqual(split.silenceRuns.count, 2)
        XCTAssertEqual(redecodes.redecodes.map(\.pause), split.silenceRuns)
        XCTAssertEqual(redecoder.mostAtOnce, 1)
        XCTAssertEqual(
            redecoder.windows.map { $0.audio - $0.pause.upperBound },
            [Self.second, DictationSeamWindow.contextFrames, Self.second, DictationSeamWindow.contextFrames]
        )
        XCTAssertEqual(
            redecodes.texts(atBoundaryFrames: split.silenceBoundaryFrames, engine: .whisper),
            [redecoder.texts[1], redecoder.texts[3]]
        )
        XCTAssertEqual(redecodes.texts(atBoundaryFrames: split.silenceBoundaryFrames, engine: .parakeet), [])
    }

    func testTheLastPauseIsDecodedWithTheSecondOfSpeechThatFollowsIt() async throws {
        let audio = Self.speech(4) + Self.silence(2) + Self.speech(2)
        let redecoder = RecordingRedecoder()
        let session = try XCTUnwrap(DictationSeamRedecodeSession(redecoder: redecoder))

        await Self.stream(audio, into: session)
        let redecodes = await session.finish()

        let split = AudioParagraphChunker().split(audio)
        XCTAssertEqual(redecoder.windows.map { $0.audio - $0.pause.upperBound }, [Self.second])
        XCTAssertEqual(redecodes.texts(atBoundaryFrames: split.silenceBoundaryFrames, engine: .whisper), redecoder.texts)
    }

    func testAPauseWithLessThanASecondAfterItIsNotDecoded() async throws {
        let audio = Self.speech(4) + Self.silence(3) + Self.speech(0.5)
        let redecoder = RecordingRedecoder()
        let session = try XCTUnwrap(DictationSeamRedecodeSession(redecoder: redecoder))

        await Self.stream(audio, into: session)
        let redecodes = await session.finish()

        XCTAssertEqual(AudioParagraphChunker().split(audio).silenceRuns.count, 1)
        XCTAssertEqual(redecoder.calls, 0)
        XCTAssertTrue(redecodes.redecodes.isEmpty)
    }

    func testDecodesStillQueuedWhenTheUserStopsAreDroppedSoTheStopWaitsForNone() async throws {
        let decoded = Self.speech(4) + Self.silence(2) + Self.speech(4)
        let redecoder = RecordingRedecoder()
        let session = try XCTUnwrap(DictationSeamRedecodeSession(redecoder: redecoder))
        await Self.stream(decoded, into: session)
        let callsBeforeBacklog = redecoder.calls

        let backlog = Self.silence(2) + Self.speech(4)
        for start in stride(from: 0, to: backlog.count, by: 1_600) {
            session.append(Array(backlog[start..<min(backlog.count, start + 1_600)]))
        }
        let redecodes = await session.finish()

        XCTAssertEqual(AudioParagraphChunker().split(decoded + backlog).silenceRuns.count, 2)
        XCTAssertEqual(redecoder.calls, callsBeforeBacklog)
        XCTAssertEqual(redecodes.redecodes.map(\.pause), [AudioParagraphChunker().split(decoded).silenceRuns[0]])
    }

    func testEachChunkJoinReadsTheTextOfTheBlankLineBeforeItsWord() throws {
        // A chunk holding only a sentence mark adds blank lines with no chunk join behind them.
        let paragraphs = "we went home.\n\n.\n\nThen we slept.\n\nAnd we woke"
        let joins = DictationChunkJoins.wordIndices(inParagraphs: paragraphs)
        XCTAssertEqual(joins.count, 1)
        let join = try XCTUnwrap(joins.first)
        let kept = paragraphs.replacingOccurrences(of: "\n\n", with: " ")
        let joined = "Then we slept and we woke"

        let verdicts = DictationSeamRedecodeVerdict.verdicts(
            paragraphsText: paragraphs, chunkJoinWordIndices: joins, redecodeTexts: [kept, kept, joined],
            includesApostrophe: { _ in false }
        )

        XCTAssertEqual(verdicts, [join: true])
    }

    func testRedecodeTextDecidesWhetherTheChunkJoinKeepsItsMark() throws {
        let paragraphs = "we went home.\n\nThen we slept"
        let joins = DictationChunkJoins.wordIndices(inParagraphs: paragraphs)
        let join = try XCTUnwrap(joins.first)
        let joined = paragraphs.replacingOccurrences(of: ".\n\nThen", with: " then")
        let kept = paragraphs.replacingOccurrences(of: "\n\n", with: " ")

        func verdicts(_ texts: [String?]) -> [Int: Bool] {
            DictationSeamRedecodeVerdict.verdicts(
                paragraphsText: paragraphs, chunkJoinWordIndices: joins, redecodeTexts: texts, includesApostrophe: { _ in false }
            )
        }
        XCTAssertEqual(verdicts([joined]), [join: true])
        XCTAssertEqual(verdicts([kept]), [join: false])
        XCTAssertEqual(verdicts([nil]), [join: false])
        XCTAssertEqual(verdicts([String(paragraphs.reversed())]), [join: false])
        XCTAssertEqual(verdicts([]), [:])
    }

    private static func speech(_ seconds: Double) -> [Float] {
        (0..<Int(seconds * Double(second))).map { 0.3 * sin(Float($0) * 0.05) }
    }

    private static func silence(_ seconds: Double) -> [Float] {
        Array(repeating: 0, count: Int(seconds * Double(second)))
    }

    /// Feeds 100 ms blocks, letting each decode finish as one keeping up with live audio would.
    private static func stream(_ audio: [Float], into session: DictationSeamRedecodeSession) async {
        for start in stride(from: 0, to: audio.count, by: 1_600) {
            session.append(Array(audio[start..<min(audio.count, start + 1_600)]))
            await session.waitForScheduledDecodes()
        }
    }
}

@MainActor
private final class RecordingRedecoder: DictationSeamRedecoding {
    private(set) var windows: [(audio: Int, pause: Range<Int>)] = []
    private(set) var texts: [String?] = []
    private(set) var mostAtOnce = 0
    private var running = 0

    var calls: Int { windows.count }
    var seamRedecodeEngine: DictationTranscriptionEngine? { .whisper }

    func redecodeSeam(_ audio: [Float], pause: Range<Int>) async -> String? {
        running += 1
        mostAtOnce = max(mostAtOnce, running)
        defer { running -= 1 }
        windows.append((audio.count, pause))
        try? await Task.sleep(nanoseconds: 1_000_000)
        let text = "window \(windows.count)"
        texts.append(text)
        return text
    }
}
