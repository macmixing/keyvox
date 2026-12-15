import Foundation
import KeyVoxCore

/// Speaks each bundled clip into `TranscriptionAUSession` in real time, with and without seam
/// re-decodes, and reports the wait from stop to transcript and the process memory.
@MainActor
enum AUDictationProbe {
    /// Read by the generated copy of `TranscriptionAUSession.begin`.
    static var seamRedecodesEnabled = true
    /// Set by the generated copy of `TranscriptionAUSession.finish` to the session it hands over.
    static var lastSeamRedecodes: DictationSeamRedecodeSession?
    static let engines = ["whisper", "parakeet"]
    static let blockFrames = 1_600

    static func model(_ path: String) -> URL {
        TranscriptionAUServiceRegistry.containingAppBundleURL
            .appendingPathComponent("dictation/models", isDirectory: true)
            .appendingPathComponent(path)
    }

    static func run() async throws -> String {
        let folder = TranscriptionAUServiceRegistry.containingAppBundleURL
            .appendingPathComponent("dictation/clips", isDirectory: true)
        let clips = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "wav" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !clips.isEmpty else { throw CocoaError(.fileNoSuchFile) }
        let services = TranscriptionAUServiceRegistry()
        var lines = ["DICTATION start footprint_mb=\(megabytes(ProcessMemorySampler.footprint()))"]
        for engine in engines {
            services.settingsDefaults.set(engine, forKey: UserDefaultsKeys.App.activeDictationProvider)
            // Loads the model the way the first dictation after the keyboard appears does.
            _ = try await dictate(SpeechAudioFileLoader.load(url: clips[0]), services: services, redecodes: false)
            for clip in clips {
                let audio = try SpeechAudioFileLoader.load(url: clip)
                for redecodes in [false, true] {
                    let run = try await dictate(audio, services: services, redecodes: redecodes)
                    lines.append(
                        "DICTATION engine=\(engine) clip=\(clip.deletingPathExtension().lastPathComponent) "
                            + "audio_s=\(String(format: "%.1f", Double(audio.count) / 16_000)) "
                            + "redecodes=\(redecodes ? "on" : "off") "
                            + "stop_to_text_ms=\(String(format: "%.0f", run.wait)) "
                            + "peak_footprint_mb=\(megabytes(run.memory.peakFootprint)) "
                            + "least_available_mb=\(megabytes(UInt64(max(0, run.memory.leastAvailable)))) "
                            + "seam_decodes=\(run.decodes.map(\.text).debugDescription) "
                            + "text=\(run.text.debugDescription)"
                            + run.tagging.map { "\n  TAGGER \($0)" }.joined()
                    )
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func dictate(
        _ audio: [Float],
        services: TranscriptionAUServiceRegistry,
        redecodes: Bool
    ) async throws -> (
        wait: Double, memory: ProcessMemorySampler.Reading, text: String, decodes: [DictationSeamRedecode], tagging: [String]
    ) {
        seamRedecodesEnabled = redecodes
        lastSeamRedecodes = nil
        _ = RecordingTextTagger.take()
        let session = TranscriptionAUSession(services: services)
        guard session.begin(styleIdentifier: nil) else { throw CocoaError(.fileReadNoSuchFile) }
        let sampler = ProcessMemorySampler()
        sampler.start()
        let clock = ContinuousClock()
        var next = clock.now
        for start in stride(from: 0, to: audio.count, by: blockFrames) {
            let block = Array(audio[start..<min(audio.count, start + blockFrames)])
            _ = session.append(audio: block.withUnsafeBufferPointer { Data(buffer: $0) }, sampleRate: 16_000)
            next += .milliseconds(100)
            try await Task.sleep(until: next, clock: clock)
        }
        let stop = clock.now
        session.finish(styleIdentifier: nil)
        while case .pending = session.outcome {
            try await Task.sleep(for: .milliseconds(1))
        }
        let wait = stop.duration(to: clock.now)
        let memory = sampler.stop()
        let text: String = switch session.outcome {
        case .transcript(let text): text
        case .noSpeech: "<no speech>"
        case .failed, .pending: "<failed>"
        }
        // The pipeline already waited for this session, so this returns at once.
        let decodes = await lastSeamRedecodes?.finish().redecodes ?? []
        let waitMilliseconds = Double(wait.components.seconds) * 1_000 + Double(wait.components.attoseconds) / 1e15
        return (waitMilliseconds, memory, text, decodes, RecordingTextTagger.take())
    }

    private static func megabytes(_ bytes: UInt64) -> String {
        String(format: "%.1f", Double(bytes) / 1_048_576)
    }
}
