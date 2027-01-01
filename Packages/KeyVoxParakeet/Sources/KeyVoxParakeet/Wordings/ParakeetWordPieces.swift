import Foundation

/// Cuts text into the pieces the model writes it with.
///
/// The model learned from texts whose letters were joined in the order the pieces have in its
/// vocabulary. It finds the same words in any other pieces very unlikely.
struct ParakeetWordPieces {
    private let idsByPiece: [String: Int32]

    init(vocabulary: ParakeetVocabulary) {
        self.init(pieces: (0..<vocabulary.tokenCount).lazy.compactMap { id in
            vocabulary.writtenText(for: id).map { (id, $0) }
        })
    }

    init(pieces: some Sequence<(id: Int32, text: String)>) {
        idsByPiece = pieces.reduce(into: [:]) { ids, piece in
            if ids[piece.text] == nil { ids[piece.text] = piece.id }
        }
    }

    /// Nil when the vocabulary lacks some of the characters.
    func pieces(of text: String) -> [Int32]? {
        var pieces = text.map(String.init)
        while let (position, piece) = nextJoin(in: pieces) {
            pieces.replaceSubrange(position...(position + 1), with: [piece])
        }
        let ids = pieces.compactMap { idsByPiece[$0] }
        return ids.isEmpty || ids.count < pieces.count ? nil : ids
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
}
