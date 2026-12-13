import Foundation

nonisolated enum KeyVoxURLRoute: Equatable, Sendable {
    case startRecording
    case stopRecording
    case startTTS
    /// A run of the Speak Anywhere action that the app has to finish in front.
    case startSpeakAnywhere
    case openSpeakSetup
    case openDictionary
    case openScratch
    case openSettings
    case openVibes
    case openVibesTrialStart
    case openVibesModelRecovery

    init?(url: URL) {
        guard url.scheme?.lowercased() == "keyvoxios" else { return nil }
        guard let host = url.host?.lowercased() else { return nil }

        let normalizedPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        switch host {
        case "record":
            switch normalizedPath {
            case "start":
                self = .startRecording
            case "stop":
                self = .stopRecording
            default:
                return nil
            }
        case "tts":
            switch normalizedPath {
            case "start":
                self = .startTTS
            case "speak-anywhere":
                self = .startSpeakAnywhere
            case "setup":
                self = .openSpeakSetup
            default:
                return nil
            }
        case "scratch" where normalizedPath.isEmpty:
            self = .openScratch
        case "tab":
            switch normalizedPath {
            case "dictionary":
                self = .openDictionary
            case "settings":
                self = .openSettings
            default:
                return nil
            }
        case "vibes":
            switch normalizedPath {
            case "open":
                self = .openVibes
            case "trial-start":
                self = .openVibesTrialStart
            case "model-recovery":
                self = .openVibesModelRecovery
            default:
                return nil
            }
        default:
            return nil
        }
    }
}
