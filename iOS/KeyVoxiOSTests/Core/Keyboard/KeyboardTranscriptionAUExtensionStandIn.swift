import Foundation
@testable import KeyVox_iOS

/// Stands in for the Transcription AU extension's process: every connection has its own dictation,
/// as every hosted Audio Unit does, and all of them stop answering when the process stops.
final class KeyboardTranscriptionAUExtensionStandIn: @unchecked Sendable {
    private let lock = NSLock()
    private var madeConnections: [Connection] = []

    var connections: [Connection] {
        lock.lock()
        defer { lock.unlock() }
        return madeConnections
    }

    func makePool(answerTimeout: TimeInterval = 10) -> KeyboardTranscriptionAUConnectionPool {
        KeyboardTranscriptionAUConnectionPool(answerTimeout: answerTimeout) { [self] in
            let connection = Connection()
            lock.lock()
            madeConnections.append(connection)
            lock.unlock()
            return connection
        }
    }

    /// Ends the process; a connection made afterwards starts it again.
    func stop() {
        connections.forEach { $0.stop() }
    }

    final class Connection: KeyboardTranscriptionAUConnecting, @unchecked Sendable {
        private typealias Key = TranscriptionAUContract.Key
        typealias Command = TranscriptionAUContract.Command

        private let condition = NSCondition()
        private var isStopped = false
        private var stalledCommand: Command?
        private var isStalling = false
        private var commandCounts: [Command: Int] = [:]
        private var audioMessages: [[Data]] = []
        private var transcriptText: String?
        private var isTakingModels = false

        /// The audio of the current dictation, one element per message.
        var audio: [[Data]] { read { audioMessages } }
        var hasModels: Bool { read { isTakingModels } }

        func count(of command: Command) -> Int { read { commandCounts[command, default: 0] } }

        func stop() { change { isStopped = true } }
        func finishTranscribing(with text: String) { change { transcriptText = text } }
        /// Holds the next message with this command until `resume`.
        func stall(at command: Command) { change { stalledCommand = command } }
        func resume() { change { stalledCommand = nil } }

        /// Waits until a message with this command has arrived.
        func waitForMessage(_ command: Command) {
            condition.lock()
            while commandCounts[command, default: 0] == 0 { condition.wait() }
            condition.unlock()
        }

        func call(_ message: [AnyHashable: Any]) -> [AnyHashable: Any]? {
            guard let command = (message[Key.command] as? String).flatMap(Command.init(rawValue:)) else { return nil }
            condition.lock()
            defer { condition.unlock() }
            commandCounts[command, default: 0] += 1
            condition.broadcast()
            while stalledCommand == command, !isStopped { condition.wait() }
            guard !isStopped else { return nil }
            return reply(to: command, message)
        }

        private func reply(to command: Command, _ message: [AnyHashable: Any]) -> [AnyHashable: Any] {
            switch command {
            case .begin:
                audioMessages = []
                transcriptText = nil
                isTakingModels = true
            case .appendAudio:
                audioMessages.append(message[Key.audio] as? [Data] ?? [])
                return [
                    Key.accepted: true,
                    Key.meterLevel: Float(1),
                    Key.meterSignalState: Int(KeyVoxIPCLiveMeterSignalState.active.rawValue),
                ]
            case .poll:
                guard let transcriptText else {
                    return [Key.outcome: TranscriptionAUContract.Outcome.pending.rawValue]
                }
                return [
                    Key.outcome: TranscriptionAUContract.Outcome.transcript.rawValue,
                    Key.text: transcriptText,
                ]
            case .cancel:
                audioMessages = []
            case .releaseModels:
                audioMessages = []
                isTakingModels = false
            case .pollRestyle:
                return [Key.accepted: false]
            case .ping, .finish, .restyle:
                break
            }
            return [Key.accepted: true]
        }

        private func read<Value>(_ value: () -> Value) -> Value {
            condition.lock()
            defer { condition.unlock() }
            return value()
        }

        private func change(_ work: () -> Void) {
            condition.lock()
            work()
            condition.broadcast()
            condition.unlock()
        }
    }
}

/// The client's calls as values to wait for.
extension KeyboardTranscriptionAUClient {
    func begin() async -> Bool {
        await withCheckedContinuation { continuation in
            begin(styleIdentifier: "") { continuation.resume(returning: $0) }
        }
    }

    /// Whether the extension took the audio.
    func append(_ audio: Data, sampleRate: Double = 16000) async -> Bool {
        await withCheckedContinuation { continuation in
            append(audio: audio, sampleRate: sampleRate) { continuation.resume(returning: $0 != nil) }
        }
    }

    /// Begins a dictation and adds its first audio without waiting for the extension in between.
    /// Whether the extension took the audio.
    func begin(appending audio: Data, sampleRate: Double = 16000) async -> Bool {
        await withCheckedContinuation { continuation in
            begin(styleIdentifier: "") { _ in }
            append(audio: audio, sampleRate: sampleRate) { continuation.resume(returning: $0 != nil) }
        }
    }

    /// The transcript, or nil when there is none.
    func finish() async -> String? {
        await withCheckedContinuation { continuation in
            finish(styleIdentifier: "") { outcome in
                guard case .transcript(let text) = outcome else { return continuation.resume(returning: nil) }
                continuation.resume(returning: text)
            }
        }
    }

    func restyle(timeout: TimeInterval) async -> KeyVoxStyleRewriteIPCResponse? {
        let request = KeyVoxStyleRewriteIPCRequest(
            id: UUID(),
            styleIdentifier: "",
            baseText: "",
            languageCode: nil,
            createdAt: Date()
        )
        return await withCheckedContinuation { continuation in
            restyle(request, timeout: timeout) { continuation.resume(returning: $0) }
        }
    }
}
