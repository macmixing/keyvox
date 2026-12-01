import AudioToolbox
import Foundation

/// The message contract between the app and the Speak AU extension it hosts for KeyVox Speak
/// synthesis. The component codes repeat the ones in the extension's Info.plist, which cannot
/// read code.
nonisolated enum SpeakAUContract {
    static let messageChannelName = "com.cueit.keyvox.speak-au"

    /// How long a `prepare` or `poll` waits in the extension for something to report before it
    /// answers with nothing new.
    static let longPollMilliseconds = 250

    static var componentDescription: AudioComponentDescription {
        AudioComponentDescription(
            componentType: kAudioUnitType_Generator,
            componentSubType: fourCharacterCode("kvsp"),
            componentManufacturer: fourCharacterCode("KVox"),
            componentFlags: 0,
            componentFlagsMask: 0
        )
    }

    enum Command: String {
        /// Loads the models, and with a voice also loads the voice and warms them up; answers
        /// with the preparation state once it changes or the long poll ends.
        case prepare
        /// Starts synthesizing a request's text; answers whether it started.
        case synthesize
        /// Answers with the request's frames made since the last poll, waiting up to the long
        /// poll for the first one, and whether the request is over.
        case poll
        /// Stops a request.
        case cancel
        /// Frees the models; the next request loads them again.
        case unload
    }

    /// Why a preparation or request ended without speech.
    enum Failure: String {
        /// The engine or the voice is not installed.
        case notInstalled
        /// The models or the voice could not be loaded or run; `failureMessage` has the engine's
        /// own description.
        case engineFailed
        /// The request was stopped.
        case cancelled
        /// The request is not the one running, as after an unload.
        case requestNotRunning
    }

    enum PreparationState: String {
        case preparing
        case ready
        case failed
    }

    enum Key {
        static let command = "command"
        static let accepted = "accepted"
        /// The installed engine's folder, which the app resolves for both processes.
        static let assetRootPath = "assetRootPath"
        static let voice = "voice"
        static let requestID = "requestID"
        static let text = "text"
        static let fastMode = "fastMode"
        static let startingChunkIndex = "startingChunkIndex"
        static let preparationState = "preparationState"
        static let secondsPerFrame = "secondsPerFrame"
        static let frames = "frames"
        static let isDone = "isDone"
        static let failure = "failure"
        static let failureMessage = "failureMessage"
    }

    private static func fourCharacterCode(_ code: String) -> FourCharCode {
        code.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }
}
