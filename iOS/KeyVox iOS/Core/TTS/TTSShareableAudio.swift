import Foundation

/// The audio of a saved Speak, all of it rendered: one channel of samples and their rate, with
/// what its file is named after.
nonisolated struct TTSShareableAudio: Sendable {
    let samples: [Float]
    let sampleRate: Double
    /// The voice's name as the person sees it; nil for a voice the app no longer knows.
    let voiceName: String?
    /// When the Speak was made.
    let createdAt: Date
}
