import Foundation

enum CalendarNames {
    static let months = names(\.monthSymbols, \.shortMonthSymbols)
    static let weekdays = names(\.weekdaySymbols, \.shortWeekdaySymbols)

    private static func names(_ full: KeyPath<Calendar, [String]>, _ short: KeyPath<Calendar, [String]>) -> Set<String> {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return Set((calendar[keyPath: full] + calendar[keyPath: short]).map { $0.lowercased() })
    }
}
