import Foundation
import KeyVoxTTS

/// Downloads the Speak engine and its voice encoder from the model source the app uses, at the
/// same revision, into a local folder, and checks every file's SHA-256 value.
struct ModelFileStore {
    let rootURL: URL

    /// The engine, laid out the way `KeyVoxTTSAssetLayout` expects under a root folder.
    var engineDirectoryURL: URL { rootURL.appendingPathComponent("Model", isDirectory: true) }
    var encoderDirectoryURL: URL { rootURL.appendingPathComponent("Encoder", isDirectory: true) }
    var encoderModelURL: URL {
        encoderDirectoryURL.appendingPathComponent(PocketTTSModelSource.voiceEncoderModelName + ".mlmodelc", isDirectory: true)
    }

    static var defaultRootURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KeyVoxVoiceCreation", isDirectory: true)
            .appendingPathComponent(PocketTTSModelSource.revision, isDirectory: true)
    }

    func fetchAll() async throws {
        try await fetch(PocketTTSModelSource.engineFiles, into: engineDirectoryURL)
        try await fetch(PocketTTSModelSource.voiceEncoderFiles, into: encoderDirectoryURL)
    }

    private func fetch(_ files: [PocketTTSModelFile], into directoryURL: URL) async throws {
        for file in files {
            let destinationURL = directoryURL.appendingPathComponent(file.path, isDirectory: false)
            if try Self.matches(file, at: destinationURL) {
                continue
            }
            print("Downloading \(file.path)")
            try FileManager.default.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let (downloadedURL, response) = try await URLSession.shared.download(from: PocketTTSModelSource.downloadURL(for: file.path))
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                throw VoiceCreationError("Downloading \(file.path) failed.")
            }
            try? FileManager.default.removeItem(at: destinationURL)
            try FileManager.default.moveItem(at: downloadedURL, to: destinationURL)
            guard try Self.matches(file, at: destinationURL) else {
                try? FileManager.default.removeItem(at: destinationURL)
                throw VoiceCreationError("\(file.path) does not match its SHA-256 value.")
            }
        }
    }

    private static func matches(_ file: PocketTTSModelFile, at url: URL) throws -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              (attributes[.size] as? NSNumber)?.int64Value == file.byteCount else {
            return false
        }
        return try FileSHA256.hex(of: url) == file.sha256
    }
}
