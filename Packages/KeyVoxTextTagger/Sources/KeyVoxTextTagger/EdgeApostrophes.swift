import Foundation

/// Spellings that begin or end with an apostrophe, such as `'cause` or `students'`, one per line.
/// Word splitting keeps those apostrophes attached to the word instead of treating them as quotes.
struct EdgeApostrophes {
    let spellings: Set<String>

    init(data: Data) {
        spellings = Set(String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init))
    }
}
