import Foundation
import KeyVoxCore

/// Wraps the AU's tagger and keeps what each call received and proposed, for the dictation probe.
final class RecordingTextTagger: DictationTextTagging, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var calls: [String] = []

    private let tagger: any DictationTextTagging

    init(_ tagger: any DictationTextTagging) {
        self.tagger = tagger
    }

    func tag(_ input: DictationTextTaggerInput) -> [DictationTextTagEdit] {
        let edits = tagger.tag(input)
        let context = input.localeContext
        let call = "engine=\(input.engine?.rawValue ?? "nil") asr=\(context.asrLanguageCode ?? "nil") "
            + "configured=\(context.configuredLanguageCode ?? "nil") joins=\(Array(input.chunkJoinWordIndices)) "
            + "redecodes=\(input.chunkJoinRedecodes.sorted { $0.key < $1.key }) edits=\(edits)"
        Self.lock.withLock { Self.calls.append(call) }
        return edits
    }

    func includesApostrophe(_ key: String) -> Bool {
        tagger.includesApostrophe(key)
    }

    /// Returns and clears the calls recorded so far.
    static func take() -> [String] {
        lock.withLock {
            defer { calls.removeAll() }
            return calls
        }
    }
}
