import Foundation

/// File names, web addresses, product names, and abbreviations with a period between their letters.
/// The cleanup of the dictation already decided how they are written, so their marks stay and do not end a sentence.
enum WrittenInOnePiece {
    private static let period: Character = "."
    private static let schemeSeparator = "://"
    private static let marks: Set<Character> = [period, "_", "-", "/", "~", "?", "=", "&", "#", "%", "+"]

    static func contains(_ token: String) -> Bool {
        let name = token.replacingOccurrences(of: schemeSeparator, with: "")
        guard let first = name.first, let last = name.last,
              isWordCharacter(first), isWordCharacter(last) || last == "/",
              name.allSatisfy({ isWordCharacter($0) || marks.contains($0) }) else { return false }
        return zip(name, zip(name.dropFirst(), name.dropFirst(2))).contains { left, rest in
            rest.0 == period && joins(left, rest.1)
        }
    }

    /// Whether a period between two characters belongs to one written word. Digits on both sides are a number.
    static func joins(_ left: Character?, _ right: Character?) -> Bool {
        guard let left, let right, isWordCharacter(left), isWordCharacter(right) else { return false }
        return left.isLetter || right.isLetter
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }
}
