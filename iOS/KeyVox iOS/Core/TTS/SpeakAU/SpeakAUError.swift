import Foundation

/// Why the Speak AU extension could not prepare or synthesize. The app falls back to its own
/// runtime on any of them, so none is shown to the user.
nonisolated enum SpeakAUError: Error, Equatable {
    /// The extension could not be found or started, or its process is gone.
    case unavailable
    /// The extension answered with a failure.
    case failed(SpeakAUContract.Failure?, message: String?)
}
