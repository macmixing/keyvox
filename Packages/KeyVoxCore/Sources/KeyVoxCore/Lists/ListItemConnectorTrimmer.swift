import Foundation
import KeyVoxLinguistics

/// Removes a joining word left at the start or end of a list item, such as the one spoken
/// between two items. Joining words are found through the word roles of the dictation
/// language, so no language's words are listed here. Text in a language without word roles
/// keeps its edges as spoken.
struct ListItemConnectorTrimmer {
    private static let edgeSeparators = CharacterSet.whitespacesAndNewlines
        .union(CharacterSet(charactersIn: ",:-"))

    func trimmingConnectors(from text: String, languageCode: String?) -> String {
        let nsText = text as NSString
        let wordTokens = TextLinguistics.analyze(text, languageCode: languageCode).tokens.filter { token in
            nsText.substring(with: token.range).rangeOfCharacter(from: .letters) != nil
        }
        guard let first = wordTokens.first, let last = wordTokens.last else { return text }

        var start = 0
        var end = nsText.length
        if first.role == .conjunction {
            start = first.range.location + first.range.length
        }
        if last.role == .conjunction {
            end = last.range.location
        }
        guard start < end else { return "" }

        return nsText
            .substring(with: NSRange(location: start, length: end - start))
            .trimmingCharacters(in: Self.edgeSeparators)
    }
}
