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

    static func voiceDownloadBytes(for voice: AppSettingsStore.TTSVoice) -> Int64 {
        voiceDescriptor(for: voice).requiredDownloadBytes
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
                    expectedSHA256: voiceAudioPrompt(for: voice).sha256,
                    expectedByteCount: voiceAudioPrompt(for: voice).byteCount
                )
            ]
        )
    }

    static func descriptor(for target: PocketTTSInstallTarget) -> PocketTTSDescriptor {
        switch target {
        case .sharedModel:
            return sharedModelDescriptor
        case .voice(let voice):
            return voiceDescriptor(for: voice)
        }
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
        case .alba, .anna, .azelma, .caroDavy, .charles, .eponine, .fantine, .george, .jane, .javert, .marius, .mary,
             .michael, .paul:
            return false
        case .keaton, .violet:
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

    /// Each voice's prompt file as its repository publishes it at the pinned revision.
    private static func voiceAudioPrompt(for voice: AppSettingsStore.TTSVoice) -> (sha256: String, byteCount: Int64) {
        switch voice {
        case .alba:
            return ("0b2429b1cce77de299cfe79900a7662b342e58674e659a17892fb08103e389fb", 512_000)
        case .anna:
            return ("a002868678fb9c75913ab167164f6c6f8ca76dd02ac8146cb06d79b10ac35d3a", 647_168)
        case .azelma:
            return ("b34007e08c0ca2a7c1e55ca309762376abd67ee9ad6866f31eab3b2a9dc193dd", 512_000)
        case .caroDavy:
            return ("b0974027a9dac7e3520d3e558a3964b4bf21c94877afacc4be7485858da751f0", 434_176)
        case .charles:
            return ("98028effa2a2db8a94dd17346518fdf0dd4eb0000565ddaf6b50df5d48bd9e80", 512_000)
        case .eponine:
            return ("ce0be4dede8f54eec21a07ec83af2ef2b673cb60399403b7371ae09f13d4f7b0", 512_000)
        case .fantine:
            return ("85a97436fb3d29fdffe78b0414b66e2e8d0a68d25de662c60b2ec41da8d61dd9", 512_000)
        case .george:
            return ("478c8bff0918712de103bcd8ac4bdf13d87a763181a04cf4340bf14bcaf65c2a", 516_096)
        case .jane:
            return ("5bc7db35b7a6a79ad3b1106f3b99324f1074365f63285507ee928f172f6353dd", 610_304)
        case .javert:
            return ("5a18376fa3f04245e009a8a3c050ca9611f313c1984d3d46a6c272f97799e6de", 512_000)
        case .keaton:
            return ("8488524de6eccf5f76b768e77bd3dc9f724ff0bd7c7158feec8266a263cd898a", 430_080)
        case .marius:
            return ("6b14cbb30771b20948da5d0ad3b3adbd6563782eae73e30fe3561d597bef1ef3", 512_000)
        case .mary:
            return ("7e7820829238cf1f2cdd69f43e1879e2264c19bb783f125a2074f66eb82f669d", 512_000)
        case .michael:
            return ("3a317a655617949c9f76020d70b8c6cf57d9ceec8b685f2874fcd8f2cb512a5c", 602_112)
        case .paul:
            return ("201c6dc765ce5f42bbdb74b047abd2f2d9ed48897f0d4052fc609a9d798bb6d1", 577_536)
        case .violet:
            return ("a6ff587fc34a396aa28a79f42e74ad5d13d5cfca4d8905aea97d47c9d2d9954a", 413_696)
        }
    }
}
