import AVFoundation
import AudioToolbox
import Foundation
import KeyVoxTTS

/// TEMPORARY experiment: a PocketTTS runtime that synthesizes in the Speak probe Audio Unit, out of
/// process, on the GPU, and streams its frames back for the app's own playback. Compute-mode
/// requests are ignored: the Audio Unit always uses the GPU model set.
final class AudioUnitPocketTTSRuntime: PocketTTSEngineRuntime {
    private let client = AudioUnitSpeakClient()

    func prepareIfNeeded() async throws {
        let connected = await client.perform { $0.connect() }
        guard connected else {
            throw KeyVoxTTSError.inferenceFailure("The Speak audio unit could not be started.")
        }
    }

    func prepareVoiceIfNeeded(_ voice: KeyVoxTTSVoice) async throws {
        try await prepareIfNeeded()
    }

    func setPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) async {
        AudioUnitSpeakClient.log("app ignored compute mode request \(mode)")
    }

    func requestPreferredComputeMode(_ mode: KeyVoxTTSComputeMode) {
        AudioUnitSpeakClient.log("app ignored immediate compute mode request \(mode)")
    }

    func synthesizeStreaming(
        text: String,
        voice: KeyVoxTTSVoice,
        fastModeEnabled: Bool
    ) async throws -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        let requestID = UUID().uuidString
        let accepted = await client.perform { client in
            client.connect() && client.send([
                "command": "ttsStart",
                "requestID": requestID,
                "text": text,
                "voice": voice.rawValue,
                "fast": fastModeEnabled,
            ])?["accepted"] as? Bool == true
        }
        guard accepted else {
            throw KeyVoxTTSError.inferenceFailure("The Speak audio unit did not take the request.")
        }
        return client.frameStream(requestID: requestID)
    }
}

/// TEMPORARY experiment: hosts the Speak probe Audio Unit out of process and exchanges messages
/// with it on its own queue.
nonisolated final class AudioUnitSpeakClient: @unchecked Sendable {
    private static let messageChannelName = "com.cueit.keyvox.speak-probe"
    private static let pollInterval: TimeInterval = 0.02
    private static let componentDescription = AudioComponentDescription(
        componentType: kAudioUnitType_Generator,
        componentSubType: fourCharacterCode("kvsp"),
        componentManufacturer: fourCharacterCode("KVox"),
        componentFlags: 0,
        componentFlagsMask: 0
    )

    private let queue = DispatchQueue(label: "com.cueit.keyvox.speak-audio-unit-client")
    // Used only on `queue`.
    private var audioUnit: AVAudioUnit?
    private var messageChannel: (any AUMessageChannel)?

    func perform<Result: Sendable>(_ work: @escaping @Sendable (AudioUnitSpeakClient) -> Result) async -> Result {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                continuation.resume(returning: work(self))
            }
        }
    }

    /// Polls the Audio Unit for the request's frames until it is done, failed, or cancelled.
    func frameStream(requestID: String) -> AsyncThrowingStream<KeyVoxTTSAudioFrame, Error> {
        AsyncThrowingStream { continuation in
            let cancellation = AudioUnitSpeakCancellation()
            continuation.onTermination = { _ in
                cancellation.cancel()
            }
            queue.async { [self] in
                let startTime = CFAbsoluteTimeGetCurrent()
                var frameCount = 0
                while true {
                    if cancellation.isCancelled {
                        _ = send(["command": "ttsCancel", "requestID": requestID])
                        Self.log("app cancelled request after \(frameCount) frames")
                        return
                    }
                    guard let reply = send(["command": "ttsPoll", "requestID": requestID]) else {
                        Self.log("app lost the audio unit after \(frameCount) frames")
                        continuation.finish(throwing: KeyVoxTTSError.inferenceFailure("The Speak audio unit stopped answering."))
                        return
                    }
                    let frames = (reply["frames"] as? [[String: Any]] ?? []).compactMap(Self.decode)
                    for frame in frames {
                        if frameCount == 0 {
                            Self.log("app received first frame after \(String(format: "%.2f", CFAbsoluteTimeGetCurrent() - startTime))s")
                        }
                        frameCount += 1
                        continuation.yield(frame)
                    }
                    if reply["done"] as? Bool == true {
                        if let failure = reply["failure"] as? String {
                            Self.log("app request failed: \(failure)")
                            continuation.finish(throwing: KeyVoxTTSError.inferenceFailure(failure))
                        } else {
                            Self.log("app request finished with \(frameCount) frames")
                            continuation.finish()
                        }
                        return
                    }
                    if frames.isEmpty {
                        Thread.sleep(forTimeInterval: Self.pollInterval)
                    }
                }
            }
        }
    }

    func connect() -> Bool {
        if messageChannel != nil { return true }
        let discoveryDeadline = Date().addingTimeInterval(2)
        while AVAudioUnitComponentManager.shared().components(matching: Self.componentDescription).isEmpty {
            guard Date() < discoveryDeadline else {
                Self.log("app could not find the speak audio unit")
                return false
            }
            Thread.sleep(forTimeInterval: 0.02)
        }
        let instantiated = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: AVAudioUnit?
        AVAudioUnit.instantiate(with: Self.componentDescription, options: [.loadOutOfProcess]) { unit, error in
            result = unit
            if let error {
                Self.log("app audio unit instantiation error \(error)")
            }
            instantiated.signal()
        }
        guard instantiated.wait(timeout: .now() + 10) == .success, let result else {
            Self.log("app audio unit instantiation failed")
            return false
        }
        audioUnit = result
        messageChannel = result.auAudioUnit.messageChannel(for: Self.messageChannelName)
        Self.log("app hosted the speak audio unit out of process")
        return true
    }

    /// Returns nil when the Audio Unit is not connected or its process is gone.
    func send(_ message: [AnyHashable: Any]) -> [AnyHashable: Any]? {
        guard let reply = messageChannel?.callAudioUnit?(message), !reply.isEmpty else {
            return nil
        }
        return reply
    }

    private static func decode(_ encoded: [String: Any]) -> KeyVoxTTSAudioFrame? {
        guard let data = encoded["samples"] as? Data,
              let frameIndex = encoded["frameIndex"] as? Int,
              let chunkIndex = encoded["chunkIndex"] as? Int,
              let chunkCount = encoded["chunkCount"] as? Int,
              let isChunkFinalBatch = encoded["final"] as? Bool,
              let chunkDebugID = encoded["debugID"] as? String,
              let remaining = encoded["remaining"] as? Int else {
            return nil
        }
        let samples = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        return KeyVoxTTSAudioFrame(
            samples: samples,
            frameIndex: frameIndex,
            chunkIndex: chunkIndex,
            chunkCount: chunkCount,
            computeMode: .foreground,
            isChunkFinalBatch: isChunkFinalBatch,
            chunkDebugID: chunkDebugID,
            estimatedRemainingSampleCount: remaining,
            chunkGeneratedSampleCount: encoded["generated"] as? Int,
            chunkGenerationDurationSeconds: encoded["duration"] as? Double
        )
    }

    /// Appends to the same Library/Caches/speak-probe.log the Audio Unit writes.
    static func log(_ message: String) {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.cueit.keyvox"
        ) else { return }
        let directory = container.appendingPathComponent("Library/Caches", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent("speak-probe.log").path
        let line = String(format: "%.3f", Date().timeIntervalSince1970) + " [app pid=\(getpid())] " + message + "\n"
        let descriptor = open(path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard descriptor >= 0 else { return }
        _ = line.utf8CString.withUnsafeBufferPointer { Darwin.write(descriptor, $0.baseAddress, $0.count - 1) }
        close(descriptor)
    }

    private static func fourCharacterCode(_ code: String) -> FourCharCode {
        code.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }
}

/// TEMPORARY experiment: set when the app stops listening to a request's frames.
nonisolated final class AudioUnitSpeakCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}
