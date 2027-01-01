import KeyVoxSpeechRuntime

/// Cuts English text into the tokens the model writes it with.
///
/// The model learned from texts whose letters were joined in the order the tokens have in its
/// vocabulary, and finds the same words in any other tokens very unlikely. whisper.cpp cuts off the
/// longest token it knows each time, which often leaves others.
struct WhisperWordPieces {
    private enum Kind {
        case letters, digits, signs
    }

    private static let apostrophe = UInt8(ascii: "'")
    private static let space = UInt8(ascii: " ")
    /// What follows an apostrophe in a token of its own.
    private static let contractions = ["s", "t", "re", "ve", "m", "ll", "d"]

    private let idsByPiece: [String: whisper_token]

    init(pieces: some Sequence<(id: whisper_token, text: String)>) {
        idsByPiece = pieces.reduce(into: [:]) { ids, piece in
            if ids[piece.text] == nil { ids[piece.text] = piece.id }
        }
    }

    /// Nil for text with other characters than ASCII, whose tokens may hold parts of characters.
    func pieces(of text: String) -> [whisper_token]? {
        guard !text.isEmpty, text.utf8.allSatisfy({ $0 < 0x80 }) else { return nil }
        var ids: [whisper_token] = []
        for word in Self.words(in: Array(text.utf8)) {
            var pieces = word.map { String(UnicodeScalar($0)) }
            while let (position, piece) = nextJoin(in: pieces) {
                pieces.replaceSubrange(position...(position + 1), with: [piece])
            }
            for piece in pieces {
                guard let id = idsByPiece[piece] else { return nil }
                ids.append(id)
            }
        }
        return ids
    }

    private func nextJoin(in pieces: [String]) -> (position: Int, piece: String)? {
        zip(pieces, pieces.dropFirst()).enumerated()
            .compactMap { position, pair in
                let piece = pair.0 + pair.1
                return idsByPiece[piece].map { (id: $0, position: position, piece: piece) }
            }
            .min { ($0.id, $0.position) < ($1.id, $1.position) }
            .map { ($0.position, $0.piece) }
    }

    /// No token reaches over the edge of these: runs of letters, digits or signs with the space
    /// before them, and contractions.
    private static func words(in text: [UInt8]) -> [ArraySlice<UInt8>] {
        var words: [ArraySlice<UInt8>] = []
        var start = 0
        while start < text.count {
            let end = endOfWord(at: start, in: text)
            words.append(text[start..<end])
            start = end
        }
        return words
    }

    private static func endOfWord(at start: Int, in text: [UInt8]) -> Int {
        if text[start] == apostrophe {
            let behind = String(decoding: text[(start + 1)...].prefix(2), as: UTF8.self)
            if let contraction = contractions.first(where: behind.hasPrefix) { return start + 1 + contraction.utf8.count }
        }
        var end = text[start] == space && start + 1 < text.count && text[start + 1] != space ? start + 1 : start
        guard text[end] != space else { return end + 1 }
        let kind = kind(of: text[end])
        while end < text.count, text[end] != space, self.kind(of: text[end]) == kind { end += 1 }
        return end
    }

    private static func kind(of character: UInt8) -> Kind {
        switch character {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"): .letters
        case UInt8(ascii: "0")...UInt8(ascii: "9"): .digits
        default: .signs
        }
    }
}
