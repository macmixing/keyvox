import KeyVoxParakeet

/// What Parakeet still holds of a recording.
struct ParakeetRecordedSpeech: RecordedSpeech, @unchecked Sendable {
    let parakeet: Parakeet
    let recording: ParakeetRecording

    var engine: RecordingCheckPolicy.Engine { .parakeet }
    var text: String { recording.text }

    func fits(of wordings: [RecordedWording]) async -> [RecordedWordingFit?] {
        let wordings = wordings.map {
            ParakeetWording(range: $0.range, text: $0.text, minimumDifference: $0.minimumDifference)
        }
        return await parakeet.fits(of: wordings, in: recording).map { fit in
            fit.map { RecordedWordingFit(difference: $0.difference, tokenCount: $0.tokenCount) }
        }
    }
}
