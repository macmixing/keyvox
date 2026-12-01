import Foundation
import KeyVoxTTS

/// How fast the active request's synthesis runs, from the profile's measured speed and the
/// chunks finished so far, for the buffering decisions of a synthesis that keeps its speed in
/// the background.
struct TTSSynthesisThroughput: Equatable {
    /// Below this measured speed, playback keeps the full start and background runways.
    static let minimumRealtimeFactorForEarlyStart = 1.5
    /// The share of the measured speed the buffering decisions count on.
    static let realtimeFactorSafetyRatio = 0.8

    let profile: TTSSynthesisProfile
    private var generatedSampleCount = 0
    private var generationSeconds = 0.0

    init(profile: TTSSynthesisProfile) {
        self.profile = profile
    }

    mutating func record(_ frame: KeyVoxTTSAudioFrame) {
        guard frame.isChunkFinalBatch,
              let chunkGeneratedSampleCount = frame.chunkGeneratedSampleCount,
              let chunkGenerationDurationSeconds = frame.chunkGenerationDurationSeconds,
              chunkGeneratedSampleCount > 0,
              chunkGenerationDurationSeconds > 0 else {
            return
        }
        generatedSampleCount += chunkGeneratedSampleCount
        generationSeconds += chunkGenerationDurationSeconds
    }

    /// The slower of the profile's measured speed and this request's, discounted by the safety
    /// ratio; nil when neither is known or the synthesis slows down in the background.
    var dependableRealtimeFactor: Double? {
        guard profile.keepsSpeedInBackground else { return nil }
        let requestRealtimeFactor = generationSeconds > 0
            ? (Double(generatedSampleCount) / KeyVoxTTSAudioFrame.sampleRate) / generationSeconds
            : nil
        let measured = [profile.measuredRealtimeFactor, requestRealtimeFactor].compactMap { $0 }
        guard let slowest = measured.min() else { return nil }
        return slowest * Self.realtimeFactorSafetyRatio
    }

    /// Synthesis runs far enough ahead of playback that playback can start on a short buffer
    /// and go on in the background without a runway.
    var outrunsPlayback: Bool {
        (dependableRealtimeFactor ?? 0) >= Self.minimumRealtimeFactorForEarlyStart
    }
}
