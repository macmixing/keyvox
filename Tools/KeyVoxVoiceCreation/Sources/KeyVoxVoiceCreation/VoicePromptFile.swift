import Foundation

/// A voice prompt file as the app downloads it: little-endian float32 values, frame after frame,
/// with no header.
enum VoicePromptFile {
    static let fileName = "audio_prompt.bin"

    static func write(_ prompt: [Float], to url: URL) throws {
        let data = prompt.withUnsafeBufferPointer { Data(buffer: $0) }
        try data.write(to: url, options: .atomic)
    }
}
