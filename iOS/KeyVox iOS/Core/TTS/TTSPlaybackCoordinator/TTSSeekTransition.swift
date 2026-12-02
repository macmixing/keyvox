import Foundation

/// The first audio played after a seek: what was playing fades out while the audio at the new
/// spot fades in, over a span too short to hear as a fade, so a seek never cuts the waveform and
/// clicks. With nothing playing, the new spot only fades in.
enum TTSSeekTransition {
    static let durationSeconds: Double = 0.01

    static func sampleCount(sampleRate: Double) -> Int {
        max(1, Int((sampleRate * durationSeconds).rounded()))
    }

    /// `fadingOut` is the audio that was about to play, empty when nothing was playing.
    static func crossfade(fadingOut: [Float], fadingIn: [Float]) -> [Float] {
        let count = fadingIn.count
        guard count > 0 else { return [] }
        return (0..<count).map { index in
            let gain = Float(index + 1) / Float(count)
            let outgoing = index < fadingOut.count ? fadingOut[index] : 0
            return outgoing * (1 - gain) + fadingIn[index] * gain
        }
    }
}
