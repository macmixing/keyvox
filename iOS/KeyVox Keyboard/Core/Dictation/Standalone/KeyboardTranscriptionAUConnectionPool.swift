import Foundation

/// Keeps the keyboard process's connections to the Transcription AU extension between keyboard
/// appearances. The system can keep a hosted Audio Unit alive on both sides after its host lets
/// go of it, so a connection a keyboard is done with is handed to the next one instead of being
/// dropped. A connection has one user at a time: a dictation still finishing in the background
/// keeps its own, and a keyboard shown meanwhile gets another.
final class KeyboardTranscriptionAUConnectionPool: @unchecked Sendable {
    static let shared = KeyboardTranscriptionAUConnectionPool(
        makeConnection: { KeyboardTranscriptionAUConnection() }
    )

    private let makeConnection: @Sendable () -> (any KeyboardTranscriptionAUConnecting)?
    private let answerTimeout: TimeInterval
    private let lock = NSLock()
    private var idleConnections: [any KeyboardTranscriptionAUConnecting] = []

    /// - Parameter answerTimeout: How long a kept connection has to answer before a new one
    ///   replaces it.
    init(
        answerTimeout: TimeInterval = 2,
        makeConnection: @escaping @Sendable () -> (any KeyboardTranscriptionAUConnecting)?
    ) {
        self.answerTimeout = answerTimeout
        self.makeConnection = makeConnection
    }

    /// Hands out a connection for the caller's use alone, starting the extension if it is not
    /// running. Kept connections whose extension stopped meanwhile are dropped.
    func take() -> (any KeyboardTranscriptionAUConnecting)? {
        while let connection = takeIdleConnection() {
            if isAnswering(connection) { return connection }
        }
        return makeConnection()
    }

    /// Keeps a connection its user is done with, once its models are freed.
    func giveBack(_ connection: any KeyboardTranscriptionAUConnecting) {
        lock.lock()
        idleConnections.append(connection)
        lock.unlock()
    }

    private func takeIdleConnection() -> (any KeyboardTranscriptionAUConnecting)? {
        lock.lock()
        defer { lock.unlock() }
        return idleConnections.popLast()
    }

    private func isAnswering(_ connection: any KeyboardTranscriptionAUConnecting) -> Bool {
        let answered = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var isAnswering = false
        DispatchQueue.global(qos: .userInitiated).async {
            let command = TranscriptionAUContract.Command.ping.rawValue
            isAnswering = connection.call([TranscriptionAUContract.Key.command: command]) != nil
            answered.signal()
        }
        return answered.wait(timeout: .now() + answerTimeout) == .success && isAnswering
    }
}
