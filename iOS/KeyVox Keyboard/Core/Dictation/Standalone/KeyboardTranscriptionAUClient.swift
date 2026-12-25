import Foundation

/// Exchanges messages with the Transcription AU extension for one keyboard, over a connection it
/// has to itself from `prepare` or its first command until `disconnect`.
/// Every exchange waits for the extension's answer, so the client works on its own queue and
/// reports back on the main queue.
final class KeyboardTranscriptionAUClient: @unchecked Sendable {
    enum Outcome: Sendable {
        case transcript(String)
        case noSpeech
        case failed
    }

    typealias LiveMeter = (level: Float, signalState: KeyVoxIPCLiveMeterSignalState)

    private typealias Key = TranscriptionAUContract.Key

    private static let outcomePollInterval: TimeInterval = 0.05
    /// A batch takes no more chunks once it holds this much audio.
    private static let fullBatchDuration: TimeInterval = 1

    /// Each message is freed before the next one is sent.
    private let queue = DispatchQueue(
        label: "com.cueit.keyvox.keyboard.dictation-audio-unit",
        autoreleaseFrequency: .workItem
    )
    private let connectionPool: KeyboardTranscriptionAUConnectionPool
    // Both are used only on `queue`.
    private var connection: (any KeyboardTranscriptionAUConnecting)?
    /// Whether the extension behind `connection` took the current dictation. One started again
    /// knows nothing of a dictation its predecessor had, so that dictation's audio and finish are
    /// not sent to it.
    private var hasDictation = false
    /// Set as soon as a cancel or disconnect is asked for, so a wait for an outcome already on
    /// `queue` stops and lets it through instead of holding it until the transcript is done.
    private let abandonLock = NSLock()
    private var isAbandonRequested = false
    /// Audio given while the queue is still busy with earlier audio or a command, such as one
    /// waiting for the extension's answer, joins the batch not yet sent, so a slow answer leaves
    /// a few messages waiting instead of a queued message for every capture chunk. A full batch
    /// takes no more, since a message exists several times over while it is sent. Any other
    /// command closes the batch, keeping audio and commands in order.
    private let batchLock = NSLock()
    private var openAudioBatch: AudioBatch?

    init(connectionPool: KeyboardTranscriptionAUConnectionPool = .shared) {
        self.connectionPool = connectionPool
    }

    /// A keyboard can go away without disconnecting.
    deinit {
        guard let connection else { return }
        queue.async { [connectionPool] in
            Self.release(connection, to: connectionPool)
        }
    }

    /// Starts the extension if it is not running, without beginning a dictation.
    func prepare() {
        enqueue { [self] in
            _ = connect()
        }
    }

    /// Starts the extension if it is not running and begins a dictation in it. Reports whether
    /// the extension took the dictation.
    func begin(styleIdentifier: String, completion: @escaping @MainActor (Bool) -> Void) {
        enqueue { [self] in
            let reply = sendStarting(.begin, [Key.styleIdentifier: styleIdentifier])
            let accepted = reply?[Key.accepted] as? Bool == true
            hasDictation = accepted
            DispatchQueue.main.async {
                completion(accepted)
            }
        }
    }

    /// Adds a capture chunk to the dictation, sent in one message with any chunks still waiting
    /// to be sent, each kept whole. Reports the live meter after the message's last chunk, or nil
    /// when the extension did not take it; when several chunks go in one message, only the
    /// latest one's completion runs.
    func append(audio: Data, sampleRate: Double, completion: @escaping @MainActor (LiveMeter?) -> Void) {
        batchLock.lock()
        if let batch = openAudioBatch, batch.sampleRate == sampleRate, batch.duration < Self.fullBatchDuration {
            batch.chunks.append(audio)
            batch.completion = completion
            batchLock.unlock()
            return
        }
        let batch = AudioBatch(audio: audio, sampleRate: sampleRate, completion: completion)
        openAudioBatch = batch
        batchLock.unlock()

        queue.async { [self] in
            batchLock.lock()
            if openAudioBatch === batch {
                openAudioBatch = nil
            }
            let chunks = batch.chunks
            let completion = batch.completion
            batchLock.unlock()

            // Audio still waiting when its dictation is abandoned has no one to go to.
            let reply = hasDictation && !abandonRequested
                ? send(.appendAudio, [Key.audio: chunks, Key.sampleRate: batch.sampleRate])
                : nil
            let meter = liveMeter(from: reply)
            DispatchQueue.main.async {
                completion(meter)
            }
        }
    }

    /// Ends the dictation's audio with the Vibe selected now and reports what the extension made
    /// of it.
    func finish(styleIdentifier: String, completion: @escaping @MainActor (Outcome) -> Void) {
        enqueue { [self] in
            let accepted = hasDictation
                && send(.finish, [Key.styleIdentifier: styleIdentifier])?[Key.accepted] as? Bool == true
            let outcome = accepted ? awaitOutcome() : .failed
            DispatchQueue.main.async {
                completion(outcome)
            }
        }
    }

    /// Abandons the dictation in the extension.
    func cancel() {
        setAbandonRequested(true)
        enqueue { [self] in
            _ = send(.cancel)
            hasDictation = false
            setAbandonRequested(false)
        }
    }

    /// Starts the extension if it is not running and has it restyle an inserted dictation.
    /// Reports its response, or nil when the extension did not answer within `timeout` of this
    /// call or was let go of.
    func restyle(
        _ request: KeyVoxStyleRewriteIPCRequest,
        timeout: TimeInterval,
        completion: @escaping @MainActor (KeyVoxStyleRewriteIPCResponse?) -> Void
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        enqueue { [self] in
            let response = performRestyle(request, deadline: deadline)
            DispatchQueue.main.async {
                completion(response)
            }
        }
    }

    /// Abandons the dictation, has the extension free its models, and lets the next keyboard use
    /// the connection.
    func disconnect() {
        setAbandonRequested(true)
        enqueue { [self] in
            if let connection {
                Self.release(connection, to: connectionPool)
            }
            connection = nil
            hasDictation = false
            setAbandonRequested(false)
        }
    }

    /// Runs a command other than adding audio after everything asked for before it, closing the
    /// audio batch so later audio is sent after the command.
    private func enqueue(_ work: @escaping @Sendable () -> Void) {
        batchLock.lock()
        openAudioBatch = nil
        batchLock.unlock()
        queue.async(execute: work)
    }

    private func setAbandonRequested(_ isRequested: Bool) {
        abandonLock.lock()
        isAbandonRequested = isRequested
        abandonLock.unlock()
    }

    private var abandonRequested: Bool {
        abandonLock.lock()
        defer { abandonLock.unlock() }
        return isAbandonRequested
    }

    private func connect() -> Bool {
        if connection == nil {
            connection = connectionPool.take()
        }
        return connection != nil
    }

    /// Frees the models behind a connection and keeps it for the next keyboard, unless its
    /// extension is gone.
    private static func release(
        _ connection: any KeyboardTranscriptionAUConnecting,
        to connectionPool: KeyboardTranscriptionAUConnectionPool
    ) {
        guard connection.call([Key.command: TranscriptionAUContract.Command.releaseModels.rawValue]) != nil else {
            return
        }
        connectionPool.giveBack(connection)
    }

    private func liveMeter(from reply: [AnyHashable: Any]?) -> LiveMeter? {
        guard let reply,
              let level = reply[Key.meterLevel] as? Float,
              let rawSignalState = reply[Key.meterSignalState] as? Int,
              let signalState = KeyVoxIPCLiveMeterSignalState(rawValue: UInt8(clamping: rawSignalState)) else {
            return nil
        }
        return (level, signalState)
    }

    private func awaitOutcome() -> Outcome {
        while true {
            guard !abandonRequested else { return .failed }
            guard let reply = send(.poll),
                  let rawOutcome = reply[Key.outcome] as? String,
                  let outcome = TranscriptionAUContract.Outcome(rawValue: rawOutcome) else {
                return .failed
            }

            switch outcome {
            case .pending:
                Thread.sleep(forTimeInterval: Self.outcomePollInterval)
            case .transcript:
                guard let text = reply[Key.text] as? String else { return .failed }
                return .transcript(text)
            case .noSpeech:
                return .noSpeech
            case .failed:
                return .failed
            }
        }
    }

    private func performRestyle(
        _ request: KeyVoxStyleRewriteIPCRequest,
        deadline: Date
    ) -> KeyVoxStyleRewriteIPCResponse? {
        guard let data = try? JSONEncoder().encode(request),
              sendStarting(.restyle, [Key.restyleRequest: data])?[Key.accepted] as? Bool == true else {
            return nil
        }

        while Date() < deadline {
            guard !abandonRequested, let reply = send(.pollRestyle) else { return nil }
            if let responseData = reply[Key.restyleResponse] as? Data,
               let response = try? JSONDecoder().decode(KeyVoxStyleRewriteIPCResponse.self, from: responseData),
               response.id == request.id {
                return response
            }
            Thread.sleep(forTimeInterval: Self.outcomePollInterval)
        }
        return nil
    }

    /// Sends a command that starts something new. The extension can stop while nothing is asked
    /// of it, which only shows when it does not answer, so the command then goes once more to an
    /// extension started again.
    private func sendStarting(
        _ command: TranscriptionAUContract.Command,
        _ payload: [AnyHashable: Any]
    ) -> [AnyHashable: Any]? {
        guard connect() else { return nil }
        if let reply = send(command, payload) { return reply }
        guard connect() else { return nil }
        return send(command, payload)
    }

    /// Returns nil when the extension is not connected or its process is gone, and lets go of a
    /// connection that is.
    private func send(
        _ command: TranscriptionAUContract.Command,
        _ payload: [AnyHashable: Any] = [:]
    ) -> [AnyHashable: Any]? {
        var message = payload
        message[Key.command] = command.rawValue
        guard let reply = connection?.call(message) else {
            connection = nil
            hasDictation = false
            return nil
        }
        return reply
    }
}

/// Capture chunks waiting to be sent in one message. Changed only under the client's batch lock.
private final class AudioBatch: @unchecked Sendable {
    let sampleRate: Double
    var chunks: [Data]
    var completion: @MainActor (KeyboardTranscriptionAUClient.LiveMeter?) -> Void

    var duration: TimeInterval {
        let sampleCount = chunks.reduce(0) { $0 + $1.count } / MemoryLayout<Float>.size
        return Double(sampleCount) / sampleRate
    }

    init(
        audio: Data,
        sampleRate: Double,
        completion: @escaping @MainActor (KeyboardTranscriptionAUClient.LiveMeter?) -> Void
    ) {
        chunks = [audio]
        self.sampleRate = sampleRate
        self.completion = completion
    }
}
