import Foundation

/// The names of common units of time, length, temperature, and frequency, as the system spells them out, and what
/// is said after the hour of a clock.
enum MeasureUnits {
    private static let locale = Locale(identifier: "en_US")
    private static let names: Set<String> = {
        let formatter = MeasurementFormatter()
        formatter.locale = locale
        formatter.unitStyle = .long
        formatter.unitOptions = .providedUnit
        let units: [Unit] = [
            UnitDuration.seconds, UnitDuration.minutes, UnitDuration.hours,
            UnitLength.inches, UnitLength.feet, UnitLength.yards, UnitLength.miles,
            UnitLength.centimeters, UnitLength.meters, UnitLength.kilometers,
            UnitArea.acres, UnitTemperature.celsius, UnitFrequency.hertz,
        ]
        var names = units.flatMap { unit in [1, 2].map { formatter.string(from: Measurement(value: $0, unit: unit)) } }

        let calendar = DateComponentsFormatter()
        calendar.calendar = Calendar(identifier: .gregorian)
        calendar.calendar?.locale = locale
        calendar.unitsStyle = .full
        names += [1, 2].flatMap { count in
            [DateComponents(day: count), DateComponents(weekOfMonth: count), DateComponents(month: count), DateComponents(year: count)]
                .compactMap(calendar.string(from:))
        }
        let clock = DateFormatter()
        clock.locale = locale
        return Set(names.compactMap { $0.split(separator: " ").dropFirst().first.map(String.init) })
            .union([clock.amSymbol.lowercased(), clock.pmSymbol.lowercased(), "oclock", "percent"])
    }()

    static func contains(_ word: String) -> Bool {
        names.contains(word)
    }
}
