import Foundation

/// Engines transcribe audio split at long pauses one chunk at a time, and the services place a
/// blank line where a chunk ending in a sentence mark meets the next one.
public enum DictationChunkJoins {
    /// Indices of the words whose sentence-mark gap in the paragraphs rendering holds a line break.
    public static func wordIndices(
        inParagraphs paragraphsText: String,
        includesApostrophe: (String) -> Bool = { _ in false }
    ) -> IndexSet {
        let text = paragraphsText as NSString
        var indices = IndexSet()
        for (index, word) in DictationWordSpan.tokenize(paragraphsText, includesApostrophe: includesApostrophe)
            .enumerated() {
            guard let gap = word.boundary, text.substring(with: gap).contains("\n") else { continue }
            indices.insert(index)
        }
        return indices
    }
}
