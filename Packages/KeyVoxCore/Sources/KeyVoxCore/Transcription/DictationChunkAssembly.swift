import Foundation

/// Joins the texts of separately decoded chunks for every engine: a blank line where a long pause
/// follows a finished sentence, a space everywhere else.
enum DictationChunkAssembly {
    /// What goes between two chunks at a long pause after a finished sentence.
    static let blankLine = "\n\n"

    struct Assembled {
        let text: String
        /// The silence boundary behind each blank line, in order.
        let chunkJoinFrames: [Int]
    }

    static func assemble(
        texts: [String],
        trailingBoundaryFrames: [Int?],
        silenceBoundaryFrames: Set<Int>,
        enableAutoParagraphs: Bool
    ) -> Assembled {
        let punctuationNormalizer = TerminalPunctuationNormalizer()
        var assembled = ""
        var joinFrames: [Int] = []
        var lastNonEmptyChunkIndex: Int?

        for (index, text) in texts.enumerated() {
            guard !text.isEmpty else { continue }

            if let previousIndex = lastNonEmptyChunkIndex, !assembled.isEmpty {
                let silenceBoundary = enableAutoParagraphs
                    ? trailingBoundaryFrames[previousIndex..<index].lazy
                        .compactMap { $0 }
                        .first(where: silenceBoundaryFrames.contains)
                    : nil
                if let silenceBoundary, punctuationNormalizer.hasTerminalSentencePunctuation(texts[previousIndex]) {
                    assembled += blankLine
                    joinFrames.append(silenceBoundary)
                } else {
                    assembled += " "
                }
            }

            assembled += text
            lastNonEmptyChunkIndex = index
        }

        return Assembled(
            text: assembled.trimmingCharacters(in: .whitespacesAndNewlines),
            chunkJoinFrames: joinFrames
        )
    }
}
