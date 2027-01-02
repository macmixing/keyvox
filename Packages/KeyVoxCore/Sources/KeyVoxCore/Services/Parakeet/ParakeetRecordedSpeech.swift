import KeyVoxParakeet

/// What Parakeet still holds of a recording.
struct ParakeetRecordedSpeech: RecordedSpeech, @unchecked Sendable {
    let parakeet: Parakeet
    let recording: ParakeetRecording

    var engine: RecordingCheckPolicy.Engine { .parakeet }
    var text: String { recording.text }
    var stepCount: Int { recording.stepCount }

    func fits(of wordings: [RecordedWording], maximumStepCount: Int) async -> [RecordedWordingFit?] {
        let wordings = wordings.map {
            ParakeetWording(
                range: $0.range,
                text: $0.text,
                minimumLead: $0.minimumLead,
                advantage: $0.advantage,
                minimumDifference: $0.minimumDifference
            )
        }
        return await parakeet.fits(of: wordings, in: recording, maximumStepCount: maximumStepCount).map { fit in
            fit.map {
                RecordedWordingFit(
                    difference: $0.difference,
                    heardLogProbability: $0.heardLogProbability,
                    tokenCount: $0.tokenCount
                )
            }
        }
    }
}
