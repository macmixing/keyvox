import AudioToolbox
import Foundation

/// The message contract between the keyboard and the Transcription AU extension it hosts.
/// The component codes repeat the ones in the extension's Info.plist, which cannot read code.
nonisolated enum TranscriptionAUContract {
    static let messageChannelName = "com.cueit.keyvox.transcription-au"

    static var componentDescription: AudioComponentDescription {
        AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: fourCharacterCode("kvta"),
            componentManufacturer: fourCharacterCode("KVox"),
            componentFlags: 0,
            componentFlagsMask: 0
        )
    }

    enum Command: String {
        /// Starts a dictation with the keyboard's selected Vibe; answers whether dictation can run.
        case begin
        /// Adds captured microphone audio, one or more capture chunks in the order captured;
        /// answers with the live meter after the last.
        case appendAudio
        /// Ends the capture and starts transcription with the keyboard's selected Vibe, which
        /// can differ from the one at `begin` when it changed during the dictation.
        case finish
        /// Answers with the current outcome.
        case poll
        /// Abandons the dictation.
        case cancel
        case releaseModels
        /// Loads the Vibes model for a restyle that is likely to follow in a moment.
        case prepareRestyle
        /// Rewrites an inserted dictation in another Vibe, for a keyboard restyle while the
        /// containing app's session is not running; answers whether the rewrite started.
        case restyle
        /// Answers with the restyle's response once it is done; until then it answers not
        /// accepted.
        case pollRestyle
    }

    enum Outcome: String {
        case pending
        case transcript
        case noSpeech
        case failed
    }

    enum Key {
        static let command = "command"
        static let styleIdentifier = "styleIdentifier"
        /// The capture chunks, in order, as `[Data]`.
        static let audio = "audio"
        static let sampleRate = "sampleRate"
        static let accepted = "accepted"
        static let meterLevel = "meterLevel"
        static let meterSignalState = "meterSignalState"
        static let outcome = "outcome"
        static let text = "text"
        /// An encoded `KeyVoxStyleRewriteIPCPreparation`.
        static let restylePreparation = "restylePreparation"
        /// An encoded `KeyVoxStyleRewriteIPCRequest`.
        static let restyleRequest = "restyleRequest"
        /// An encoded `KeyVoxStyleRewriteIPCResponse`.
        static let restyleResponse = "restyleResponse"
    }

    private static func fourCharacterCode(_ code: String) -> FourCharCode {
        code.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }
}
