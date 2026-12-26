/// Remembers the ordinal values one repair has already looked up, since the formatters are slow to refuse a word.
final class OrdinalValueCache {
    // Keyed by bytes, since equal strings can be encoded differently.
    private var values: [[UInt8]: Int?] = [:]

    func value(for text: String) -> Int? {
        let key = Array(text.utf8)
        if let value = values[key] {
            return value
        }
        let value = RepairNumberParsing.parsedOrdinalInteger(text)
        values[key] = .some(value)
        return value
    }
}
