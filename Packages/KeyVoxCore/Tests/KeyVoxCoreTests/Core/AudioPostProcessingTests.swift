import XCTest
@testable import KeyVoxCore

final class AudioPostProcessingTests: LinguisticAnalyzerTestCase {
    func testRemoveInternalGapsPreservesTrailingPartialWindow() {
        let speechWindow = Array(repeating: Float(0.2), count: 1_600)
        let removableGapWindowCount = 17
        let gap = Array(repeating: Float(0.0), count: removableGapWindowCount * 1_600)
        let tail: [Float] = [0.31, 0.32, 0.33, 0.34, 0.35]
        let samples = speechWindow + gap + speechWindow + tail

        let processed = AudioPostProcessing.removeInternalGaps(
            from: samples,
            gapRemovalRMSThreshold: 0.01
        )

        let expected = speechWindow
            + Array(repeating: Float(0.0), count: (removableGapWindowCount - 1) * 1_600)
            + speechWindow
            + tail

        XCTAssertEqual(processed.count, samples.count - 1_600)
        XCTAssertEqual(processed, expected)
        XCTAssertEqual(Array(processed.suffix(5)), tail)
    }

    func testNormalizeForTranscriptionAmplifiesQuietModulatedSpeechPastNominalCap() {
        var samples = Array(repeating: Float(0.0), count: 8_000)
        // 0.25s silence + 0.5s quiet 440Hz speech-like tone (RMS ~0.004) + 0.25s silence.
        let activeCount = 8_000
        for index in 0..<activeCount {
            let phase = Float(index) * 2 * .pi * 440 / 16_000
            samples.append(0.006 * sin(phase))
        }
        samples.append(contentsOf: Array(repeating: Float(0.0), count: 8_000))

        let normalized = AudioPostProcessing.normalizeForTranscription(samples)
        let activeNormalized = normalized[8_000..<16_000]
        let peak = activeNormalized.map(abs).max() ?? 0
        XCTAssertGreaterThan(peak, 0.05)
        XCTAssertLessThanOrEqual(peak, 0.9)
    }

    func testNormalizeForTranscriptionAmplifiesQuietSpeechDespiteLoudClickAndSoftLimitsClick() {
        var samples = Array(repeating: Float(0.0), count: 8_000)
        for index in 0..<8_000 {
            let phase = Float(index) * 2 * .pi * 440 / 16_000
            samples.append(0.008 * sin(phase))
        }
        samples.append(contentsOf: Array(repeating: Float(0.0), count: 8_000))
        // Inject a 2ms bipolar click at peak 0.85 that would defeat naive peak normalization.
        for offset in 0..<32 {
            samples[4_000 + offset] = offset < 16 ? 0.85 : -0.85
        }

        let normalized = AudioPostProcessing.normalizeForTranscription(samples)
        let speechPeak = normalized[8_000..<16_000].map(abs).max() ?? 0
        let overallPeak = normalized.map(abs).max() ?? 0

        // Quiet speech must be substantially boosted beyond naive ~1.06x peak gain.
        XCTAssertGreaterThan(speechPeak, 0.05)
        // Soft-knee limiter must keep the click strictly within targetPeak (0.9) with no clipping past 1.0.
        XCTAssertLessThan(overallPeak, 0.9)
        XCTAssertTrue(normalized.allSatisfy(\.isFinite))
    }

    func testNormalizeForTranscriptionDoesNotBoostStationaryNoiseBeyondNominalGain() {
        // Stationary constant-amplitude wave has floor == envelope, so conditioner must not trigger.
        let samples = (0..<16_000).map { index -> Float in
            let phase = Float(index) * 2 * .pi * 300 / 16_000
            return 0.005 * sin(phase)
        }

        let normalized = AudioPostProcessing.normalizeForTranscription(samples, targetPeak: 0.9, maxGain: 3.0)
        let peak = normalized.map(abs).max() ?? 0
        XCTAssertEqual(peak, 0.015, accuracy: 0.001)
    }

    func testNormalizeForTranscriptionDoesNotBoostShortSilentClipWithBoundaryClick() {
        // 200ms (10 windows) of silence with a 2ms click straddling two windows.
        var samples = Array(repeating: Float(0.0), count: 3_200)
        for offset in 0..<32 {
            samples[304 + offset] = offset < 16 ? 0.85 : -0.85
        }

        let normalized = AudioPostProcessing.normalizeForTranscription(samples, targetPeak: 0.9, maxGain: 3.0)
        // Peak gain is 0.9 / 0.85 ~= 1.0588; conditioner must NOT trigger.
        let peak = normalized.map(abs).max() ?? 0
        XCTAssertEqual(peak, 0.9, accuracy: 0.001)
        XCTAssertEqual(normalized[0], 0.0)
    }

    func testNormalizeForTranscriptionHandlesNonFiniteAndSilentBuffersSafely() {
        let silent = Array(repeating: Float(0.0), count: 3_200)
        XCTAssertEqual(AudioPostProcessing.normalizeForTranscription(silent), silent)

        var corrupted = Array(repeating: Float(0.0), count: 6_400)
        for index in 1_600..<4_800 {
            corrupted[index] = 0.006 * sin(Float(index) * 2 * .pi * 440 / 16_000)
        }
        corrupted[10] = .nan
        corrupted[20] = .infinity
        corrupted[30] = -.infinity

        let normalized = AudioPostProcessing.normalizeForTranscription(corrupted)
        XCTAssertEqual(normalized.count, corrupted.count)
        XCTAssertTrue(normalized.allSatisfy { $0.isFinite && abs($0) <= 1.0 })
        XCTAssertEqual(normalized[10], 0.0)
        XCTAssertEqual(normalized[20], 0.0)
        XCTAssertEqual(normalized[30], 0.0)
    }
}
