import Foundation

/// How loud Speak's voice is at a point in its audio, for visuals that move with it.
enum TTSPlaybackLoudness {
    /// The stretch of audio one reading covers, ending at the point it is asked about.
    static let windowSeconds = 0.08
    /// The signal level read as full loudness. Louder stretches of the bundled voice previews
    /// reach about this level.
    static let fullLevelRMS: Float = 0.4

    /// From 0 for silence to 1 for full loudness. Quiet speech reads higher than its share of
    /// the signal level, the way it sounds.
    static func level(
        of samples: [Float],
        endingAt sampleOffset: Int,
        windowSampleCount: Int
    ) -> Float {
        let end = min(max(0, sampleOffset), samples.count)
        let start = max(0, end - max(0, windowSampleCount))
        guard end > start else { return 0 }

        var sumOfSquares: Float = 0
        samples.withUnsafeBufferPointer { buffer in
            for index in start..<end {
                sumOfSquares += buffer[index] * buffer[index]
            }
        }
        let rms = (sumOfSquares / Float(end - start)).squareRoot()
        return min(1, (rms / fullLevelRMS).squareRoot())
    }
}
