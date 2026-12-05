import Foundation
import KeyVoxLinguistics

/// Removes a joining word left at the start or end of a list item, such as the one spoken
/// between two items. Joining words are found through the word roles of the dictation
/// language, so no language's words are listed here. Text in a language without word roles
/// keeps its edges as spoken.
struct ListItemConnectorTrimmer {
    private static let separatorsBesideConnector = CharacterSet.whitespacesAndNewlines
        .union(CharacterSet(charactersIn: ",:-"))

    func trimmingConnectors(from text: String, languageCode: String?) -> String {
        let nsText = text as NSString
        let edgeTokens = TextLinguistics.analyze(text, languageCode: languageCode).tokens.filter { token in
            nsText.substring(with: token.range).rangeOfCharacter(from: .alphanumerics) != nil
        }
        guard let first = edgeTokens.first, let last = edgeTokens.last else { return text }

        var start = 0
        var end = nsText.length
        if first.role == .conjunction {
            start = first.range.location + first.range.length
            while start < end, isSeparatorBesideConnector(at: start, in: nsText) {
                start += 1
            }
        }
        if last.role == .conjunction {
            end = min(end, last.range.location)
            while end > start, isSeparatorBesideConnector(at: end - 1, in: nsText) {
                end -= 1
            }
        }
        guard start < end else { return "" }

        return nsText.substring(with: NSRange(location: start, length: end - start))
    }

    private func isSeparatorBesideConnector(at index: Int, in nsText: NSString) -> Bool {
        nsText.substring(with: NSRange(location: index, length: 1))
            .rangeOfCharacter(from: Self.separatorsBesideConnector) != nil
    }
}
