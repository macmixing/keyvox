import Foundation

/// How a day near a date and the time on it are said, as the system words them.
public enum RelativeDayNames {
    /// The day before a date, the date, and the day after it, as said from that date.
    public static let days: Set<String> = Set([-1, 0, 1].map { name(ofDay: $0, timeStyle: .none) })
    /// The word between a day and its clock time.
    public static let clockPreposition: String? = name(ofDay: 0, timeStyle: .short)
        .split(separator: " ").dropFirst().first.map(String.init)

    private static func name(ofDay offset: Int, timeStyle: DateFormatter.Style) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateStyle = .long
        formatter.timeStyle = timeStyle
        formatter.doesRelativeDateFormatting = true
        let day = Calendar(identifier: .gregorian).date(byAdding: .day, value: offset, to: Date()) ?? Date()
        return formatter.string(from: day).lowercased()
    }
}
