import XCTest
import KeyVoxVoiceActivity
@testable import KeyVoxCore

final class WhisperSpeechRangePlannerTests: LinguisticAnalyzerTestCase {
    private let planner = WhisperSpeechRangePlanner()

    func testRangesClipSpeechToChunkAndDropSpeechOutsideChunk() {
        let chunk = AudioParagraphChunker.Chunk(
            startFrame: 16_000,
            endFrame: 48_000
        )
        let speechSegments = [
            VoiceActivitySegment(startTime: 50, endTime: 150),
            VoiceActivitySegment(startTime: 250, endTime: 350),
            VoiceActivitySegment(startTime: 400, endTime: 500)
        ]

        let ranges = planner.ranges(
            for: chunk,
            speechSegments: speechSegments,
            audioFrameCount: 64_000
        )

        XCTAssertEqual(
            ranges,
            [
                .init(startFrame: 16_000, endFrame: 24_000),
                .init(startFrame: 40_000, endFrame: 48_000)
            ]
        )
    }

    func testRangesMergeOverlappingSpeechSegments() {
        let chunk = AudioParagraphChunker.Chunk(
            startFrame: 0,
            endFrame: 32_000
        )
        let speechSegments = [
            VoiceActivitySegment(startTime: 50, endTime: 100),
            VoiceActivitySegment(startTime: 90, endTime: 150)
        ]

        let ranges = planner.ranges(
            for: chunk,
            speechSegments: speechSegments,
            audioFrameCount: 32_000
        )

        XCTAssertEqual(
            ranges,
            [.init(startFrame: 8_000, endFrame: 24_000)]
        )
    }

    func testCompactedFramesRemoveUnboundedSourceGap() {
        let audioFrames = (0..<6).map(Float.init)
        let ranges = [
            WhisperSpeechRangePlanner.FrameRange(startFrame: 0, endFrame: 2),
            WhisperSpeechRangePlanner.FrameRange(startFrame: 4, endFrame: 6)
        ]

        let compacted = planner.compactedFrames(
            from: audioFrames,
            ranges: ranges,
            maximumInterRangeSilenceMilliseconds: 0
        )

        XCTAssertEqual(compacted, [0, 1, 4, 5])
    }

    func testCompactedFramesPreserveOnlyBoundedInterRangeSilence() {
        let audioFrames = [Float](repeating: 1, count: 4_000)
        let ranges = [
            WhisperSpeechRangePlanner.FrameRange(startFrame: 0, endFrame: 1),
            WhisperSpeechRangePlanner.FrameRange(startFrame: 3_000, endFrame: 3_001)
        ]

        let compacted = planner.compactedFrames(
            from: audioFrames,
            ranges: ranges,
            maximumInterRangeSilenceMilliseconds: 100
        )

        XCTAssertEqual(compacted.count, 1 + 1_600 + 1)
        XCTAssertEqual(compacted.first, 1)
        XCTAssertEqual(compacted.last, 1)
        // Raised-cosine taper fades down to 0 at the splice midpoint and back up on the right side.
        XCTAssertEqual(compacted[1 + 800 - 1], 0, accuracy: 1e-5)
        XCTAssertEqual(compacted[1 + 800], 0, accuracy: 1e-5)
        XCTAssertTrue(compacted.allSatisfy { $0 >= 0 && $0 <= 1 })
    }

    func testCompactedFramesPreserveNaturalShortGapWithoutZeroSplice() {
        let audioFrames: [Float] = [0.9, 0.8, 0.11, 0.12, 0.13, 0.7, 0.6]
        let ranges = [
            WhisperSpeechRangePlanner.FrameRange(startFrame: 0, endFrame: 2),
            WhisperSpeechRangePlanner.FrameRange(startFrame: 5, endFrame: 7)
        ]

        let compacted = planner.compactedFrames(
            from: audioFrames,
            ranges: ranges,
            maximumInterRangeSilenceMilliseconds: 100
        )

        XCTAssertEqual(compacted, audioFrames)
    }

    func testRangesAdditionalPaddingExpandsMergesAndExcludesOutsideSegments() {
        let chunk = AudioParagraphChunker.Chunk(
            startFrame: 16_000,
            endFrame: 48_000
        )
        let speechSegments = [
            // Completely before chunk: must not bleed into chunk via padding.
            VoiceActivitySegment(startTime: 20, endTime: 95),
            // Two close segments inside chunk whose +130ms pads overlap and merge.
            VoiceActivitySegment(startTime: 150, endTime: 200),
            VoiceActivitySegment(startTime: 220, endTime: 260)
        ]

        let ranges = planner.ranges(
            for: chunk,
            speechSegments: speechSegments,
            audioFrameCount: 64_000,
            additionalPaddingMilliseconds: 130
        )

        XCTAssertEqual(
            ranges,
            [.init(startFrame: 24_000 - 2_080, endFrame: 41_600 + 2_080)]
        )
    }

    func testCompactedFramesReturnEmptyForNoSpeechRanges() {
        let compacted = planner.compactedFrames(
            from: [0.1, 0.2],
            ranges: [],
            maximumInterRangeSilenceMilliseconds: 100
        )

        XCTAssertTrue(compacted.isEmpty)
    }

    func testPlanRangesTracksFullTrailingPaddingWhenUnclipped() {
        let chunk = AudioParagraphChunker.Chunk(startFrame: 0, endFrame: 80_000)
        let segments = [VoiceActivitySegment(startTime: 50, endTime: 450)] // 0.50s..4.50s inside 5.00s

        let planned = planner.planRanges(
            for: chunk,
            speechSegments: segments,
            audioFrameCount: 80_000,
            additionalPaddingMilliseconds: 130,
            speechPaddingMilliseconds: 30
        )

        XCTAssertEqual(planned.trailingPaddingMilliseconds, 160)
    }

    func testPlanRangesTracksPartialAdditionalPaddingWhenClippedAtEnd() {
        let chunk = AudioParagraphChunker.Chunk(startFrame: 0, endFrame: 80_000)
        // Ends at 4.95s (50ms before 5.00s recording end): full 30ms VAD pad + 50ms retained planner pad.
        let segments = [VoiceActivitySegment(startTime: 50, endTime: 495)]

        let planned = planner.planRanges(
            for: chunk,
            speechSegments: segments,
            audioFrameCount: 80_000,
            additionalPaddingMilliseconds: 130,
            speechPaddingMilliseconds: 30
        )

        XCTAssertEqual(planned.trailingPaddingMilliseconds, 80)
    }

    func testPlanRangesReportsZeroTrailingPaddingWhenSpeechHitsRecordingEnd() {
        let chunk = AudioParagraphChunker.Chunk(startFrame: 0, endFrame: 80_000)
        // Speech runs right to 5.00s recording end: both planner and VAD pads may be clipped.
        let segments = [VoiceActivitySegment(startTime: 50, endTime: 500)]

        let planned = planner.planRanges(
            for: chunk,
            speechSegments: segments,
            audioFrameCount: 80_000,
            additionalPaddingMilliseconds: 130,
            speechPaddingMilliseconds: 30
        )

        XCTAssertEqual(planned.trailingPaddingMilliseconds, 0)
    }

    func testPlanRangesTracksClippedChunkBoundaryTrailingPadding() {
        let chunk = AudioParagraphChunker.Chunk(startFrame: 0, endFrame: 48_000) // 0.00s..3.00s

        // Speech continues well past chunk boundary (ends at 4.00s inside 5.00s audio): 0ms retained in chunk.
        let midSpeechSplit = planner.planRanges(
            for: chunk,
            speechSegments: [VoiceActivitySegment(startTime: 100, endTime: 400)],
            audioFrameCount: 80_000,
            additionalPaddingMilliseconds: 130,
            speechPaddingMilliseconds: 30
        )
        XCTAssertEqual(midSpeechSplit.trailingPaddingMilliseconds, 0)

        // Segment extends 10ms past chunk boundary (ends at 3.01s inside 5.00s audio): 20ms of 30ms VAD pad inside chunk.
        let partialVadOverlap = planner.planRanges(
            for: chunk,
            speechSegments: [VoiceActivitySegment(startTime: 100, endTime: 301)],
            audioFrameCount: 80_000,
            additionalPaddingMilliseconds: 130,
            speechPaddingMilliseconds: 30
        )
        XCTAssertEqual(partialVadOverlap.trailingPaddingMilliseconds, 20)
    }
}
