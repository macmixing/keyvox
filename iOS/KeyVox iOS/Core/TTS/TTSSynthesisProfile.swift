import Foundation

/// How the synthesis feeding playback behaves, which decides how much audio playback holds
/// before it starts and before it can go on in the background.
struct TTSSynthesisProfile: Equatable {
    /// Synthesis keeps its foreground speed while the app is in the background, as it does in the
    /// Speak AU extension, which keeps the GPU there.
    let keepsSpeedInBackground: Bool
    /// Seconds of speech made per second of compute, measured on this device; nil when not
    /// measured.
    let measuredRealtimeFactor: Double?

    /// The in-process runtime: the GPU in the foreground and the slower CPU-only models in the
    /// background, at speeds the buffering policy assumes rather than measures.
    static let inProcess = TTSSynthesisProfile(keepsSpeedInBackground: false, measuredRealtimeFactor: nil)
}
