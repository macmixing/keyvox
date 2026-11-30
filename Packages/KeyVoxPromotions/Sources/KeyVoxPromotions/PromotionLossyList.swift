import Foundation

/// Decodes a JSON array element by element and keeps only the elements that decode, so a value
/// this package does not understand drops that element instead of the whole list.
struct PromotionLossyList<Element: Decodable>: Decodable {
    let elements: [Element]

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var elements: [Element] = []
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                elements.append(element)
            } else if (try? container.decode(PromotionSkippedValue.self)) == nil {
                // Nothing could move past the element, so the rest cannot be read.
                break
            }
        }
        self.elements = elements
    }
}

/// Decodes a JSON object value by value and keeps only the values that decode.
struct PromotionLossyDictionary<Value: Decodable>: Decodable {
    let values: [String: Value]

    private struct Key: CodingKey {
        let stringValue: String
        let intValue: Int? = nil

        init?(stringValue: String) {
            self.stringValue = stringValue
        }

        init?(intValue: Int) {
            nil
        }
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        var values: [String: Value] = [:]
        for key in container.allKeys {
            if let value = try? container.decode(Value.self, forKey: key) {
                values[key.stringValue] = value
            }
        }
        self.values = values
    }
}

/// Any JSON value, read only to move past it.
private struct PromotionSkippedValue: Decodable {
    init(from decoder: any Decoder) throws {
        _ = try decoder.singleValueContainer()
    }
}
