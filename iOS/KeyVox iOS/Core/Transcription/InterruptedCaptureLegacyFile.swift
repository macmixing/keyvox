import Foundation

/// Reads the single property list that earlier versions stored a whole recovery in, audio included.
/// One can still be waiting when the app is updated.
enum InterruptedCaptureLegacyFile {
    private struct Contents: Decodable {
        let recovery: InterruptedCaptureRecovery
        let audioFrames: [Float]
    }

    static func read(from url: URL) -> InterruptedCaptureRecoveryPayload? {
        guard let data = try? Data(contentsOf: url),
              let contents = try? PropertyListDecoder().decode(Contents.self, from: data) else {
            return nil
        }

        return InterruptedCaptureRecoveryPayload(
            recovery: contents.recovery,
            audioFrames: contents.audioFrames
        )
    }
}
