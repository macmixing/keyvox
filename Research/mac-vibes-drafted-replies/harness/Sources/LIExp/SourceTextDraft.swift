/// Guesses the rest of a reply that mostly repeats a source text.
///
/// Every checked guess also tells what the model would write in its place, so edits further on are guessed too.
struct SourceTextDraft {
    struct Guess {
        let token: Int32
        /// The source token this one stands for, or nil for an added one.
        let sourceIndex: Int?
    }

    private static let leftOutTokenReach = 5

    private let source: [Int32]
    private let isWord: (Int32) -> Bool
    /// What the model last wanted in place of each source token.
    private var wanted: [Int32?]
    private var nextIndex = 0
    private var lastToken: Int32?
    /// The reply is between two places of the source: its last token replaced or added something.
    private(set) var isAwayFromSource = false

    init(source: [Int32], isWord: @escaping (Int32) -> Bool) {
        self.source = source
        self.isWord = isWord
        wanted = Array(repeating: nil, count: source.count)
    }

    func guesses(limit: Int) -> [Guess] {
        var guesses: [Guess] = []
        var index = nextIndex
        if isAwayFromSource, let lastToken, index < source.count, isWord(lastToken) || !isWord(source[index]) { index += 1 }
        while index < source.count, guesses.count < limit {
            let token = source[index]
            guard let choice = wanted[index], choice != token else {
                guesses.append(Guess(token: token, sourceIndex: index))
                index += 1
                continue
            }
            if let kept = keptIndex(of: choice, from: index) {
                guesses.append(Guess(token: choice, sourceIndex: index))
                index = kept + 1
            } else if isWord(choice) || !isWord(token) {
                guesses.append(Guess(token: choice, sourceIndex: index))
                index += 1
            } else {
                guesses.append(Guess(token: choice, sourceIndex: index))
                guesses.append(Guess(token: token, sourceIndex: nil))
                index += 1
            }
        }
        return Array(guesses.prefix(max(limit, 0)))
    }

    mutating func learn(_ choice: Int32, inPlaceOf guess: Guess) {
        if let index = guess.sourceIndex { wanted[index] = choice }
    }

    mutating func record(_ token: Int32) {
        if let index = keptIndex(of: token, from: nextIndex) ?? closestIndex(of: token, after: lastToken) {
            nextIndex = index + 1
            isAwayFromSource = false
        } else {
            isAwayFromSource = true
        }
        // The model wanted this token here and now has it.
        for index in source.indices[min(nextIndex, source.count)...].prefix(2) where wanted[index] == token && source[index] != token {
            wanted[index] = nil
        }
        lastToken = token
    }

    /// Starts over with another reply but keeps what the model wanted.
    mutating func restart(with reply: [Int32]) {
        nextIndex = 0
        lastToken = nil
        isAwayFromSource = false
        reply.forEach { record($0) }
    }

    private func keptIndex(of token: Int32, from index: Int) -> Int? {
        source[min(index, source.count)...].prefix(isWord(token) ? Self.leftOutTokenReach : 2).firstIndex(of: token)
    }

    /// The reply moved to another place in the source. One token is too common to tell where, two in a row are not.
    private func closestIndex(of token: Int32, after previous: Int32?) -> Int? {
        source.indices.dropFirst()
            .filter { source[$0] == token && source[$0 - 1] == previous }
            .min { abs($0 - nextIndex) < abs($1 - nextIndex) }
    }
}
