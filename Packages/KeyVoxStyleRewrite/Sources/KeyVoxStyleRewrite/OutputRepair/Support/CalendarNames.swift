import Foundation

enum CalendarNames {
    static let months = names(\.monthSymbols, \.shortMonthSymbols)
    static let weekdays = names(\.weekdaySymbols, \.shortWeekdaySymbols)

    /// The day before a date, the date, and the day after it, as said from that date.
    static let relativeDays: Set<String> = Set([-1, 0, 1].map { relativeName(ofDay: $0, timeStyle: .none) })
    /// The word between a day and its clock time.
    static let clockPreposition: String? = relativeName(ofDay: 0, timeStyle: .short)
        .split(separator: " ").dropFirst().first.map(String.init)

    private static func relativeName(ofDay offset: Int, timeStyle: DateFormatter.Style) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateStyle = .long
        formatter.timeStyle = timeStyle
        formatter.doesRelativeDateFormatting = true
        let day = Calendar(identifier: .gregorian).date(byAdding: .day, value: offset, to: Date()) ?? Date()
        return formatter.string(from: day).lowercased()
    }

    private static func names(_ full: KeyPath<Calendar, [String]>, _ short: KeyPath<Calendar, [String]>) -> Set<String> {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return Set((calendar[keyPath: full] + calendar[keyPath: short]).map { $0.lowercased() })
    }
}
