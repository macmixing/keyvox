import Foundation
import KeyVoxTTS

/// TEMPORARY experiment: runs PocketTTS in this extension's process with the GPU model set and
/// queues its frames until the app polls for them.
final class SpeakSynthesisSession: @unchecked Sendable {
    private static let sampleRate = 24_000.0

    private let lock = NSLock()
    private var runtime: KeyVoxPocketTTSRuntime?
    private var task: Task<Void, Never>?
    private var requestID = ""
    private var pendingFrames: [KeyVoxTTSAudioFrame] = []
    private var isDone = false
    private var failure: String?

    func start(requestID: String, text: String, voiceID: String, fastModeEnabled: Bool) -> Bool {
        guard let voice = KeyVoxTTSVoice(rawValue: voiceID),
              let rootDirectoryURL = SharedPaths.pocketTTSRootDirectoryURL(fileManager: .default) else {
            SpeakProbeLog.write("synthesis refused voice=\(voiceID)")
            return false
        }

        lock.lock()
        task?.cancel()
        self.requestID = requestID
        pendingFrames = []
        isDone = false
        failure = nil
        let runtime = runtime ?? KeyVoxPocketTTSRuntime(
            assetLayout: KeyVoxTTSAssetLayout(rootDirectoryURL: rootDirectoryURL),
            linguisticAnalyzer: DictationLinguisticAnalyzer.make(
                portableResourceDirectory: { Self.containingAppBundleURL }
            )
        )
        self.runtime = runtime
        lock.unlock()

        SpeakProbeLog.write("synthesis start id=\(requestID) chars=\(text.count) voice=\(voiceID) fast=\(fastModeEnabled)")
        task = Task.detached(priority: .userInitiated) { [self] in
            let startTime = CFAbsoluteTimeGetCurrent()
            do {
                try await runtime.prepareIfNeeded()
                await runtime.setPreferredComputeMode(.foreground)
                SpeakProbeLog.write("models ready after \(seconds(since: startTime))s \(SpeakProbeGPU.run())")
                let stream = try await runtime.synthesizeStreaming(
                    text: text,
                    voice: voice,
                    fastModeEnabled: fastModeEnabled
                )
                var emittedSamples = 0
                var isFirstFrame = true
                for try await frame in stream {
                    try Task.checkCancellation()
                    if isFirstFrame {
                        isFirstFrame = false
                        SpeakProbeLog.write("first audio after \(seconds(since: startTime))s chunks=\(frame.chunkCount)")
                    }
                    emittedSamples += frame.sampleCount
                    if let generatedSamples = frame.chunkGeneratedSampleCount,
                       let duration = frame.chunkGenerationDurationSeconds, duration > 0 {
                        let audioSeconds = Double(generatedSamples) / Self.sampleRate
                        SpeakProbeLog.write(
                            "chunk \(frame.chunkIndex + 1)/\(frame.chunkCount) audioSec=\(String(format: "%.2f", audioSeconds)) "
                            + "genSec=\(String(format: "%.2f", duration)) realtimeX=\(String(format: "%.2f", audioSeconds / duration)) "
                            + SpeakProbeGPU.run()
                        )
                    }
                    append(frame, for: requestID)
                }
                SpeakProbeLog.write(
                    "synthesis done audioSec=\(String(format: "%.1f", Double(emittedSamples) / Self.sampleRate)) totalSec=\(seconds(since: startTime))"
                )
                finish(requestID: requestID, failure: nil)
            } catch is CancellationError {
                SpeakProbeLog.write("synthesis cancelled")
                finish(requestID: requestID, failure: "cancelled")
            } catch {
                let nsError = error as NSError
                SpeakProbeLog.write("synthesis FAILED \(nsError.domain)#\(nsError.code) \(nsError.localizedDescription)")
                finish(requestID: requestID, failure: nsError.localizedDescription)
            }
        }
        return true
    }

    /// The frames made since the last poll, and whether the request is over.
    func poll(requestID: String) -> (frames: [KeyVoxTTSAudioFrame], isDone: Bool, failure: String?) {
        lock.lock()
        defer { lock.unlock() }
        guard requestID == self.requestID else { return ([], true, "unknown request") }
        let frames = pendingFrames
        pendingFrames = []
        return (frames, isDone && frames.isEmpty == false ? false : isDone, failure)
    }

    func cancel(requestID: String) {
        lock.lock()
        defer { lock.unlock() }
        guard requestID == self.requestID else { return }
        task?.cancel()
        task = nil
    }

    private func append(_ frame: KeyVoxTTSAudioFrame, for requestID: String) {
        lock.lock()
        if requestID == self.requestID {
            pendingFrames.append(frame)
        }
        lock.unlock()
    }

    private func finish(requestID: String, failure: String?) {
        lock.lock()
        if requestID == self.requestID {
            isDone = true
            self.failure = failure
        }
        lock.unlock()
    }

    private func seconds(since start: CFAbsoluteTime) -> String {
        String(format: "%.2f", CFAbsoluteTimeGetCurrent() - start)
    }

    /// The containing app's bundle, two levels above this extension's own.
    private static var containingAppBundleURL: URL {
        Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
    }
}
