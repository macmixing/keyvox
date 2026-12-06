import Foundation
import KeyVoxTTS

/// Command-line entry: reads the command and its options and runs the matching step.
@main
struct VoiceCreationCommand {
    static let usage = """
    Usage: swift run KeyVoxVoiceCreation <command>

      fetch                                   Download the Speak engine and voice encoder.
      takes <recording>                       List the spoken passages in a recording.
      make <source> --out <folder>            Make a voice from a source recording, as it is.
      speak <audio_prompt.bin> --out <file.wav> [--text <text>] [--seed <number>]
                                              Speak text with a voice through the app's Speak runtime.

    Every command that needs the models accepts --models <folder> (default: \(ModelFileStore.defaultRootURL.path)).
    """

    static func main() async {
        do {
            try await run(Array(CommandLine.arguments.dropFirst()))
        } catch {
            FileHandle.standardError.write(Data("Error: \(error)\n".utf8))
            exit(1)
        }
    }

    private static func run(_ arguments: [String]) async throws {
        let options = CommandOptions(arguments)
        guard let command = options.positional.first else {
            print(usage)
            return
        }
        let store = ModelFileStore(rootURL: options.value(for: "--models").map(fileURL) ?? ModelFileStore.defaultRootURL)

        switch command {
        case "fetch":
            try await store.fetchAll()
            print("Models are ready in \(store.rootURL.path)")
        case "takes":
            let recordingURL = fileURL(try options.requiredPositional(1, name: "recording"))
            try listTakes(in: recordingURL)
        case "make":
            let sourceURL = fileURL(try options.requiredPositional(1, name: "source"))
            let outputURL = fileURL(try options.requiredValue(for: "--out"))
            try await store.fetchAll()
            try VoiceMaker.make(sourceURL: sourceURL, outputURL: outputURL, store: store)
        case "speak":
            let promptURL = fileURL(try options.requiredPositional(1, name: "audio_prompt.bin"))
            let outputURL = fileURL(try options.requiredValue(for: "--out"))
            let text = options.value(for: "--text") ?? VoicePreviewSpeaker.defaultText
            let seed = try options.value(for: "--seed").map { value in
                guard let seed = UInt64(value) else {
                    throw VoiceCreationError("--seed needs a whole number from 0 to \(UInt64.max).")
                }
                return seed
            } ?? VoicePreviewSpeaker.defaultSeed
            try await store.fetchAll()
            let samples = try await VoicePreviewSpeaker.speak(text: text, promptURL: promptURL, engineDirectoryURL: store.engineDirectoryURL, seed: seed)
            try WAVFileWriter.write(samples, sampleRate: PocketTTSModelSource.audioSampleRate, to: outputURL)
            print("Wrote \(outputURL.path)")
        default:
            throw VoiceCreationError("Unknown command \(command).\n\n\(usage)")
        }
    }

    private static func listTakes(in recordingURL: URL) throws {
        let sampleRate = PocketTTSModelSource.audioSampleRate
        let samples = try SpeechAudioReader.read(recordingURL, sampleRate: sampleRate)
        let level = AudioLevel(samples)
        print(String(format: "%@: %.1f s, peak %.1f dBFS%@", recordingURL.lastPathComponent, Double(samples.count) / Double(sampleRate), level.peakDBFS, level.isClipped ? " (clipping)" : ""))
        for (index, take) in TakeFinder.takes(in: samples, sampleRate: sampleRate).enumerated() {
            let startSample = Int(take.startSeconds * Double(sampleRate))
            let endSample = min(samples.count, Int(take.endSeconds * Double(sampleRate)))
            let takeLevel = AudioLevel(samples[startSample..<endSample])
            print(String(
                format: "%3d  %8.2f s to %8.2f s  (%5.2f s)  peak %6.1f dBFS%@",
                index + 1, take.startSeconds, take.endSeconds, take.durationSeconds, takeLevel.peakDBFS,
                takeLevel.isClipped ? "  clipping" : ""
            ))
        }
    }

    private static func fileURL(_ path: String) -> URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
    }
}
