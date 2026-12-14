import Foundation
import KeyVoxCore

extension DictationTextTaggerInput {
    /// Treats every sentence break as a chunk join, so the boundary head scores each one.
    static func joiningEveryBreak(
        _ text: String,
        localeContext: DictationLocaleContext,
        engine: DictationTranscriptionEngine? = nil,
        includesApostrophe: (String) -> Bool
    ) -> Self {
        let words = DictationWordSpan.tokenize(text, includesApostrophe: includesApostrophe)
        return Self(
            text: text,
            localeContext: localeContext,
            engine: engine,
            chunkJoinWordIndices: IndexSet(words.indices.filter { words[$0].boundary != nil })
        )
    }
}
