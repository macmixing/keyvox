/// Guesses the next tokens of a reply that mostly repeats a source text.
struct GuessedReplyDraft {
    private static let leftOutTokenReach = 5

    private let source: [Int32]
    private var nextIndex = 0
    private var lastToken: Int32?
    private var followsSource = true

    init(source: [Int32]) {
        self.source = source
    }

    /// Empty while the reply is away from the source, because a guess would rarely be right there.
    func tokens(limit: Int) -> ArraySlice<Int32> {
        followsSource ? source[nextIndex...].prefix(max(limit, 0)) : []
    }

    mutating func record(_ token: Int32) {
        let index = nearbyIndex(of: token) ?? closestIndex(of: token, after: lastToken)
        if let index {
            nextIndex = index + 1
        }
        followsSource = index != nil
        lastToken = token
    }

    /// The reply repeats the source here, or left out a few tokens.
    private func nearbyIndex(of token: Int32) -> Int? {
        source[nextIndex...].prefix(Self.leftOutTokenReach).firstIndex(of: token)
    }

    /// The reply moved to another place in the source. One token is too common to tell where, two in a row are not.
    private func closestIndex(of token: Int32, after previous: Int32?) -> Int? {
        source.indices.dropFirst()
            .filter { source[$0] == token && source[$0 - 1] == previous }
            .min { abs($0 - nextIndex) < abs($1 - nextIndex) }
    }
}
