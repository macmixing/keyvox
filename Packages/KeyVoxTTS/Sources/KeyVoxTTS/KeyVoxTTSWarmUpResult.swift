import Foundation

/// What a warm-up measured: how long one frame of speech took to make once the models were hot.
public struct KeyVoxTTSWarmUpResult: Sendable, Equatable {
    /// Seconds of compute for one frame, the steady-state cost after the first frames.
    public let secondsPerFrame: Double

    public init(secondsPerFrame: Double) {
        self.secondsPerFrame = secondsPerFrame
    }

    /// Seconds of speech made per second of compute. Above 1, synthesis outruns playback.
    public var realtimeFactor: Double {
        guard secondsPerFrame > 0 else { return 0 }
        return KeyVoxTTSAudioFrame.secondsPerFrame / secondsPerFrame
    }
}
