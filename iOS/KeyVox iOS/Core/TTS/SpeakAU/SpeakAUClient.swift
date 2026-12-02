import AVFoundation
import AudioToolbox
import Foundation

/// Hosts the Speak AU extension out of process and exchanges messages with it. Every call waits
/// for the extension's answer, so callers run it off the main thread; calls from several threads
/// at once are safe, which lets a cancel through while a long poll waits.
nonisolated final class SpeakAUClient: @unchecked Sendable {
    private static let componentDiscoveryTimeout: TimeInterval = 2
    private static let componentDiscoveryPollInterval: TimeInterval = 0.02
    private static let instantiationTimeout: TimeInterval = 10

    private let lock = NSLock()
    // Changed only under `lock`.
    private var audioUnit: AVAudioUnit?
    private var messageChannel: (any AUMessageChannel)?

    /// Starts the extension if it is not running. Reports whether it is connected.
    func connect() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if messageChannel != nil { return true }
        guard let audioUnit = Self.instantiateAudioUnit() else { return false }
        self.audioUnit = audioUnit
        messageChannel = audioUnit.auAudioUnit.messageChannel(for: SpeakAUContract.messageChannelName)
        return messageChannel != nil
    }

    /// Returns nil when the extension is not connected or its process is gone; a gone process
    /// also drops the connection, so the next `connect` starts the extension again.
    func send(
        _ command: SpeakAUContract.Command,
        _ payload: [AnyHashable: Any] = [:]
    ) -> [AnyHashable: Any]? {
        lock.lock()
        let messageChannel = messageChannel
        lock.unlock()

        var message = payload
        message[SpeakAUContract.Key.command] = command.rawValue
        guard let reply = messageChannel?.callAudioUnit?(message), !reply.isEmpty else {
            dropConnection(ifStill: messageChannel)
            return nil
        }
        return reply
    }

    /// Has the extension free its models and lets go of it.
    func disconnect() {
        _ = send(.unload)
        lock.lock()
        audioUnit = nil
        messageChannel = nil
        lock.unlock()
    }

    private func dropConnection(ifStill channel: (any AUMessageChannel)?) {
        guard let channel else { return }
        lock.lock()
        defer { lock.unlock() }
        guard messageChannel === channel else { return }
        audioUnit = nil
        messageChannel = nil
    }

    private static func instantiateAudioUnit() -> AVAudioUnit? {
        let description = SpeakAUContract.componentDescription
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
