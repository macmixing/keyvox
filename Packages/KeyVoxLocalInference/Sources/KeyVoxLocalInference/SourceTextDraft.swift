/// Guesses the rest of a reply that mostly repeats a source text.
/// Every checked guess also tells what the model would write in its place, so later edits are guessed too.
struct SourceTextDraft {
    /// `sourceIndex` is the source token a guess stands for, or nil for one that follows an added token.
    typealias Guess = (token: Int32, sourceIndex: Int?)
    private static let leftOutTokenReach = 5

    private let source: [Int32]
    private let isWord: (Int32) -> Bool
    private var wanted: [Int32?]
    private var nextIndex = 0
    private var lastToken: Int32?
    /// The reply's last token replaced or added something.
    private(set) var isAwayFromSource = false

    init(source: [Int32], isWord: @escaping (Int32) -> Bool) {
        self.source = source
        self.isWord = isWord
        wanted = Array(repeating: nil, count: source.count)
    }

    func guesses(limit: Int) -> [Guess] {
        var guesses: [Guess] = []
        var index = nextIndex
        if isAwayFromSource, let lastToken, index < source.count, replaces(lastToken, at: index) { index += 1 }
        while index < source.count, guesses.count < limit {
            let token = wanted[index] ?? source[index]
            guesses.append((token, index))
            if let kept = keptIndex(of: token, from: index) {
                index = kept
            } else if !replaces(token, at: index) {
                guesses.append((source[index], nil))
            }
            index += 1
        }
        return Array(guesses.prefix(max(limit, 0)))
    }

    mutating func learn(_ choice: Int32, inPlaceOf guess: Guess) {
        if let index = guess.sourceIndex { wanted[index] = choice }
    }

    mutating func record(_ token: Int32) {
        let index = keptIndex(of: token, from: nextIndex) ?? closestIndex(of: token, after: lastToken)
        if let index { nextIndex = index + 1 }
        isAwayFromSource = index == nil
        lastToken = token
        // The model wanted this token here and now has it.
        for index in source.indices[nextIndex...].prefix(2) where wanted[index] == token { wanted[index] = nil }
    }

    /// Starts over with another reply but keeps what the model wanted.
    mutating func restart(with reply: [Int32]) {
        (nextIndex, lastToken, isAwayFromSource) = (0, nil, false)
        reply.forEach { record($0) }
    }

    /// A word takes a word's place. A mark next to a word was added.
    private func replaces(_ token: Int32, at index: Int) -> Bool { isWord(token) || !isWord(source[index]) }

    private func keptIndex(of token: Int32, from index: Int) -> Int? {
        source[index...].prefix(isWord(token) ? Self.leftOutTokenReach : 2).firstIndex(of: token)
    }

    /// The reply moved to another place in the source. One token is too common to tell where, two in a row are not.
    private func closestIndex(of token: Int32, after previous: Int32?) -> Int? {
        source.indices.dropFirst()
            .filter { source[$0] == token && source[$0 - 1] == previous }
            .min { abs($0 - nextIndex) < abs($1 - nextIndex) }
    }
}
