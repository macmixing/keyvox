import Foundation
import KeyVoxTTS

struct PocketTTSArtifact: Equatable, Sendable {
    let relativePath: String
    let remoteURL: URL
    let expectedSHA256: String
    let expectedByteCount: Int64
}

struct PocketTTSDescriptor: Equatable, Sendable {
    let displayName: String
    let artifacts: [PocketTTSArtifact]

    var requiredDownloadBytes: Int64 {
        artifacts.reduce(0) { $0 + $1.expectedByteCount }
    }
}

enum PocketTTSModelCatalog {
    static let repositoryID = PocketTTSModelSource.repositoryID
    static let displayName = "PocketTTS CoreML"
    private static let approximateVoiceDownloadBytesByID: [AppSettingsStore.TTSVoice: Int64] = [
        .alba: 19_000_000,
        .azelma: 17_000_000,
        .cosette: 18_000_000,
        .eponine: 18_000_000,
        .fantine: 18_000_000,
        .javert: 19_000_000,
        .jean: 19_000_000,
        .marius: 18_000_000,
    ]

    static func approximateVoiceDownloadBytes(for voice: AppSettingsStore.TTSVoice) -> Int64 {
        approximateVoiceDownloadBytesByID[voice] ?? 18_000_000
    }

    static var sharedModelDescriptor: PocketTTSDescriptor {
        PocketTTSDescriptor(
            displayName: displayName,
            artifacts: PocketTTSModelSource.engineFiles.map { file in
                PocketTTSArtifact(
                    relativePath: "Model/\(file.path)",
                    remoteURL: PocketTTSModelSource.downloadURL(for: file.path),
                    expectedSHA256: file.sha256,
                    expectedByteCount: file.byteCount
                )
            }
        )
    }

    static func voiceDescriptor(for voice: AppSettingsStore.TTSVoice) -> PocketTTSDescriptor {
        PocketTTSDescriptor(
            displayName: voice.displayName,
            artifacts: [
                PocketTTSArtifact(
                    relativePath: "Voices/\(voice.rawValue)/audio_prompt.bin",
                    remoteURL: voiceAudioPromptURL(for: voice),
                    expectedSHA256: voiceAudioPromptSHA256(for: voice),
                    expectedByteCount: voiceAudioPromptByteCount(for: voice)
                )
            ]
        )
    }

    static func repositoryID(for target: PocketTTSInstallTarget) -> String {
        switch target {
        case .sharedModel:
            return repositoryID
        case .voice(let voice):
            return isKeyVoxVoice(voice) ? KeyVoxVoiceSource.repositoryID : repositoryID
        }
    }

    private static func isKeyVoxVoice(_ voice: AppSettingsStore.TTSVoice) -> Bool {
        switch voice {
        case .alba, .azelma, .cosette, .eponine, .fantine, .javert, .jean, .marius:
            return false
        case .keaton:
            return true
        }
    }

    private static func voiceAudioPromptURL(for voice: AppSettingsStore.TTSVoice) -> URL {
        let filename = "\(voice.rawValue)_audio_prompt.bin"
        if isKeyVoxVoice(voice) {
            return KeyVoxVoiceSource.downloadURL(for: "\(KeyVoxVoiceSource.voicePromptDirectory)/\(filename)")
        }
        return PocketTTSModelSource.downloadURL(for: "\(PocketTTSModelSource.voicePromptDirectory)/\(filename)")
    }

    private static func voiceAudioPromptByteCount(for voice: AppSettingsStore.TTSVoice) -> Int64 {
        switch voice {
        case .alba, .azelma, .cosette, .eponine, .fantine, .javert, .jean, .marius:
            return PocketTTSModelSource.voicePromptByteCount
        case .keaton:
            return 430_080
        }
    }

    private static func voiceAudioPromptSHA256(for voice: AppSettingsStore.TTSVoice) -> String {
        switch voice {
        case .alba:
            return "0b2429b1cce77de299cfe79900a7662b342e58674e659a17892fb08103e389fb"
        case .azelma:
            return "b34007e08c0ca2a7c1e55ca309762376abd67ee9ad6866f31eab3b2a9dc193dd"
        case .cosette:
            return "888d9c8d292b070f607d7dbc7567d27889c91e48ce2228650aa8d38d1dc112b0"
        case .eponine:
            return "ce0be4dede8f54eec21a07ec83af2ef2b673cb60399403b7371ae09f13d4f7b0"
        case .fantine:
            return "85a97436fb3d29fdffe78b0414b66e2e8d0a68d25de662c60b2ec41da8d61dd9"
        case .javert:
            return "5a18376fa3f04245e009a8a3c050ca9611f313c1984d3d46a6c272f97799e6de"
        case .jean:
            return "703bb2b90f981e34af1982b15a4733a0391ab80804abaa8e6e30e5c0dd5ed77a"
        case .keaton:
            return "8488524de6eccf5f76b768e77bd3dc9f724ff0bd7c7158feec8266a263cd898a"
        case .marius:
            return "6b14cbb30771b20948da5d0ad3b3adbd6563782eae73e30fe3561d597bef1ef3"
        }
    }
}
