import Foundation

/// Approximate download sizes shown before a download, written with the user's language's units.
enum ApproximateDownloadSize {
    static let whisperBaseBytes: Int64 = 190_000_000
    static let parakeetBytes: Int64 = 335_000_000
    static let vibesAIBytes: Int64 = 491_000_000
    /// The real download, rounded to whole megabytes.
    static let speakEngineBytes: Int64 = {
        let bytesPerMegabyte = 1_000_000.0
        let megabytes = Double(PocketTTSModelCatalog.sharedModelDescriptor.requiredDownloadBytes) / bytesPerMegabyte
        return Int64(megabytes.rounded() * bytesPerMegabyte)
    }()

    static var whisperBase: String { text(for: whisperBaseBytes) }
    static var parakeet: String { text(for: parakeetBytes) }
    static var vibesAI: String { text(for: vibesAIBytes) }
    static var speakEngine: String { text(for: speakEngineBytes) }

    static func speakVoice(_ voice: AppSettingsStore.TTSVoice) -> String {
        text(for: PocketTTSModelCatalog.voiceDownloadBytes(for: voice))
    }

    static func speakEngineAndVoice(_ voice: AppSettingsStore.TTSVoice) -> String {
        text(for: speakEngineBytes + PocketTTSModelCatalog.voiceDownloadBytes(for: voice))
    }

    static func text(for bytes: Int64) -> String {
        AppTypography.fontSupportedSpacing("~" + bytes.formatted(.byteCount(style: .file, allowedUnits: .mb)))
    }
}
