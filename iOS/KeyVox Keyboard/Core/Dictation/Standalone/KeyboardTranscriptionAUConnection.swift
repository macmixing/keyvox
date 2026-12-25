import AVFoundation
import AudioToolbox

/// A connection to the Transcription AU extension. Every call waits for the extension's answer.
protocol KeyboardTranscriptionAUConnecting: AnyObject, Sendable {
    /// Returns nil when the extension's process is gone; the connection then never answers again.
    func call(_ message: [AnyHashable: Any]) -> [AnyHashable: Any]?
}

/// Hosts one Audio Unit of the Transcription AU extension out of process. The Audio Unit has its
/// own dictation session and models, which no other connection's messages reach.
final class KeyboardTranscriptionAUConnection: KeyboardTranscriptionAUConnecting, @unchecked Sendable {
    private static let componentDiscoveryTimeout: TimeInterval = 2
    private static let componentDiscoveryPollInterval: TimeInterval = 0.02
    private static let instantiationTimeout: TimeInterval = 10
    private static let refusalTimeout: TimeInterval = 2
    private static let refusalRetryInterval: TimeInterval = 0.05

    private let audioUnit: AVAudioUnit
    private let messageChannel: any AUMessageChannel

    /// Starts the extension if it is not running. Blocks until it is hosted, and returns nil when
    /// it cannot be.
    init?() {
        // The system refuses to host the extension for a moment after its process has ended.
        let refusalDeadline = Date().addingTimeInterval(Self.refusalTimeout)
        var hosted = Self.instantiateAudioUnit()
        while hosted == nil, Date() < refusalDeadline {
            Thread.sleep(forTimeInterval: Self.refusalRetryInterval)
            hosted = Self.instantiateAudioUnit()
        }
        guard let audioUnit = hosted else { return nil }
        self.audioUnit = audioUnit
        messageChannel = audioUnit.auAudioUnit.messageChannel(for: TranscriptionAUContract.messageChannelName)
    }

    func call(_ message: [AnyHashable: Any]) -> [AnyHashable: Any]? {
        guard let reply = messageChannel.callAudioUnit?(message), !reply.isEmpty else { return nil }
        return reply
    }

    private static func instantiateAudioUnit() -> AVAudioUnit? {
        let description = TranscriptionAUContract.componentDescription
        // Extension components are reported shortly after the first lookup.
        let discoveryDeadline = Date().addingTimeInterval(componentDiscoveryTimeout)
        while AVAudioUnitComponentManager.shared().components(matching: description).isEmpty {
            guard Date() < discoveryDeadline else { return nil }
            Thread.sleep(forTimeInterval: componentDiscoveryPollInterval)
        }

        let instantiated = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var audioUnit: AVAudioUnit?
        AVAudioUnit.instantiate(with: description, options: [.loadOutOfProcess]) { unit, _ in
            audioUnit = unit
            instantiated.signal()
        }
        guard instantiated.wait(timeout: .now() + instantiationTimeout) == .success else {
            return nil
        }
        return audioUnit
    }
}
