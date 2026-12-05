import Foundation

/// Capitalizes text that begins its own block in a rendered list: an item, or the text spoken
/// after the list. A leading website keeps its domain casing, and a first word with stylized
/// capitals keeps its spelling.
struct ListTextCapitalizer {
    private let stylizedCapitalizationPreserver = StylizedCapitalizationPreserver()

    func capitalizingStart(of text: String) -> String {
        if let normalizedDomainText = WebsiteNormalizer.normalizeLeadingDomainTokenCasing(in: text) {
            return normalizedDomainText
        }

        let firstToken = text.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
        if stylizedCapitalizationPreserver.preservesExistingCasing(in: firstToken) {
            return text
        }

        guard let firstLetter = text.firstIndex(where: { $0.isLetter }) else { return text }
        var capitalized = text
        capitalized.replaceSubrange(firstLetter...firstLetter, with: String(text[firstLetter]).uppercased())
        return capitalized
    }
}
