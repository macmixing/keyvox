import Foundation

/// What a text and an edited copy of it start and end with alike.
struct UnchangedTextEnds {
    private let startLength: Int
    private let endLength: Int
    private let originalLength: Int
    private let editedLength: Int

    init(of original: String, in edited: String) {
        let original = Array(original.utf16), edited = Array(edited.utf16)
        let shortest = min(original.count, edited.count)
        let startLength = zip(original, edited).prefix { $0 == $1 }.count
        self.startLength = startLength
        endLength = min(shortest - startLength, zip(original.reversed(), edited.reversed()).prefix { $0 == $1 }.count)
        originalLength = original.count
        editedLength = edited.count
    }

    /// Where a range of the edited text was before, or nil when the edit touches it.
    func originalRange(of range: NSRange) -> NSRange? {
        if range.location + range.length < startLength { return range }
        guard range.location > editedLength - endLength else { return nil }
        return NSRange(location: range.location + originalLength - editedLength, length: range.length)
    }
}
