import Foundation

/// Hands the model a full hour without its minutes, and writes them back afterwards. A speaker corrects a time by its
/// hour alone, and the model only connects the two when they are written alike.
struct WholeHourTimes {
    private static let minutes = ":00"
    private static let hour = #"(?<![\p{L}\p{N}:.,])(?:1[0-2]|[1-9])"#
    private static let meridiem = #"(?=\s?([ap])\.?m\b)"#
    private static let shortHour = hour + meridiem
    private static let options: NSRegularExpression.Options = [.caseInsensitive]

    let shortened: String
    private let isShortened: Bool
    /// Hours the dictation already said without minutes, which stay that way.
    private let shortHours: Set<String>

    init(dictated: String) {
        shortened = RepairMatching.replacingMatches(
            in: dictated,
            pattern: "(\(Self.hour))\(Self.minutes)\(Self.meridiem)",
            options: Self.options
        ) { match, text in text.substring(with: match.range(at: 1)) }

        var shortHours: Set<String> = []
        RepairMatching.inspectingMatches(
            in: dictated,
            pattern: Self.shortHour,
            options: Self.options
        ) { match, text in shortHours.insert(Self.name(of: match, in: text)) }
        self.shortHours = shortHours
        isShortened = shortened != dictated
    }

    func restored(in rewritten: String) -> String {
        guard isShortened else { return rewritten }
        return RepairMatching.replacingMatches(
            in: rewritten,
            pattern: Self.shortHour,
            options: Self.options
        ) { match, text in
            shortHours.contains(Self.name(of: match, in: text)) ? nil : text.substring(with: match.range) + Self.minutes
        }
    }

    /// The hour and the half of the day it is in, however they are written.
    private static func name(of match: NSTextCheckingResult, in text: NSString) -> String {
        (text.substring(with: match.range) + text.substring(with: match.range(at: 1))).lowercased()
    }
}
