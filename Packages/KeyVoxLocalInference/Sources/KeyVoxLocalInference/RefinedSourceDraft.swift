/// Guesses the rest of a reply that repeats a source text with small edits.
///
/// Checking a guess shows what the model would write at every place, also after the first wrong one. Those picks
/// already carry most of the later edits, so they turn the source into a better guess for the next pass.
struct RefinedSourceDraft {
    private struct Place {
        let token: Int32
        var pick: Int32?
    }

    private static let leftOutTokenReach = 6

    private let source: [Int32]
    /// The lowercased letters and digits of a token, empty for spaces and punctuation.
    private let letters: (Int32) -> String
    private let endsReply: (Int32) -> Bool
    private var places: ArraySlice<Place>
    private var lastToken: Int32?
    private var followsSource = true
    /// Whether the last token was a guess or left some out. After an added one it is open how the reply goes on.
    private(set) var isSettled = true

    init(source: [Int32], letters: @escaping (Int32) -> String, endsReply: @escaping (Int32) -> Bool) {
        self.source = source
        self.letters = letters
        self.endsReply = endsReply
        places = Self.places(source[...])
    }

    /// Empty while the reply is away from the source, because a guess would rarely be right there.
    func tokens(limit: Int) -> [Int32] {
        followsSource ? places.prefix(max(limit, 0)).map(\.token) : []
    }

    /// `picks` are what the model would write in the next places, had the reply followed the guess until there.
    mutating func note(picks: [Int32]) {
        for (index, pick) in zip(places.indices, picks) {
            places[index].pick = pick
        }
    }

    mutating func record(_ token: Int32) {
        defer { lastToken = token }

        if followsSource, places.first?.token == token {
            places.removeFirst()
            isSettled = true
        } else if let rest = rest(of: places, after: token) {
            isSettled = rest.count < places.count
            places = refined(rest, startsAfterAddedToken: !isSettled)
            followsSource = true
        } else if let index = closestIndex(of: token, after: lastToken) {
            places = Self.places(source[(index + 1)...])
            followsSource = true
            isSettled = true
        } else {
            followsSource = false
        }
    }

    private static func places(_ tokens: ArraySlice<Int32>) -> ArraySlice<Place> {
        tokens.map { Place(token: $0) }[...]
    }

    /// What follows once `token` is written: it repeats a nearby place, perhaps in another case, or adds a mark.
    private func rest(of places: ArraySlice<Place>, after token: Int32) -> ArraySlice<Place>? {
        let nearby = places.prefix(Self.leftOutTokenReach)
        if let index = nearby.firstIndex(where: { $0.token == token }) {
            return places[(index + 1)...]
        }

        let word = letters(token)
        if word.isEmpty {
            let replacesMark = places.first.map { letters($0.token).isEmpty } ?? false
            return replacesMark ? places.dropFirst() : places
        }
        return nearby.firstIndex { letters($0.token) == word }.map { places[($0 + 1)...] }
    }

    private func refined(_ guess: ArraySlice<Place>, startsAfterAddedToken: Bool) -> ArraySlice<Place> {
        var result: [Place] = []
        var places = guess
        var isAfterAddedToken = startsAfterAddedToken
        while let place = places.first {
            guard let pick = place.pick else { return (result + places)[...] }

            // The pick was the added token itself, so it says nothing about the place that comes next.
            if isAfterAddedToken {
                result.append(Place(token: place.token))
                places.removeFirst()
                isAfterAddedToken = false
                continue
            }
            if endsReply(pick) { break }

            result.append(Place(token: pick))
            let rest = rest(of: places, after: pick) ?? places.dropFirst()
            isAfterAddedToken = rest.count == places.count
            places = rest
        }
        return result[...]
    }

    /// The reply moved to another place in the source. One token is too common to tell where, two in a row are not.
    private func closestIndex(of token: Int32, after previous: Int32?) -> Int? {
        let current = source.count - places.count
        return source.indices.dropFirst()
            .filter { source[$0] == token && source[$0 - 1] == previous }
            .min { abs($0 - current) < abs($1 - current) }
    }
}
