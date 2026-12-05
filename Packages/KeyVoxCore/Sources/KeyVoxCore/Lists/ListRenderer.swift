import Foundation

public struct ListRenderer {
    private let capitalizer = ListTextCapitalizer()

    public init() {}

    public func render(_ list: DetectedList, mode: ListRenderMode) -> String {
        let lines = list.items.map { "\($0.spokenIndex). \($0.content)" }
        let listText: String

        switch mode {
        case .multiline:
            listText = lines.joined(separator: "\n")
        case .singleLineInline:
            listText = lines.joined(separator: "; ")
        }

        let leadIn = formattedLeadIn(list.leadingText)
        let trailing = normalizedTrailingText(list.trailingText, mode: mode)
        var composed = listText

        if !leadIn.isEmpty {
            switch mode {
            case .multiline:
                composed = leadIn + "\n\n" + composed
            case .singleLineInline:
                composed = leadIn + " " + composed
            }
        }

        if !trailing.isEmpty {
            switch mode {
            case .multiline:
                composed += "\n\n" + trailing
            case .singleLineInline:
                composed += " " + trailing
            }
        }

        return composed
    }

    private func formattedLeadIn(_ text: String) -> String {
        var leadIn = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !leadIn.isEmpty else { return "" }

        if leadIn.hasSuffix(":") {
            return leadIn
        }

        leadIn = leadIn.trimmingCharacters(in: CharacterSet(charactersIn: ".,;!?"))
        return leadIn + ":"
    }

    // Multiline text after the list begins its own paragraph; inline text continues the line.
    private func normalizedTrailingText(_ text: String, mode: ListRenderMode) -> String {
        let trailing = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trailing.isEmpty else { return "" }

        switch mode {
        case .multiline:
            return capitalizer.capitalizingStart(of: trailing)
        case .singleLineInline:
            return trailing
        }
    }
}
