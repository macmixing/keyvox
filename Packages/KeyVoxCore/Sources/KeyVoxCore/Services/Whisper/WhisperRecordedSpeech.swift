import KeyVoxWhisper

/// What Whisper still holds of a recording.
struct WhisperRecordedSpeech: RecordedSpeech, @unchecked Sendable {
    let whisper: Whisper
    let recording: WhisperRecording

    init?(whisper: Whisper?, recording: WhisperRecording?) {
        guard let whisper, let recording else { return nil }
        self.whisper = whisper
        self.recording = recording
    }

    var engine: RecordingCheckPolicy.Engine { .whisper }
    var text: String { recording.text }
    var stepCount: Int { recording.stepCount }

    func fits(of wordings: [RecordedWording], maximumStepCount: Int) async -> [RecordedWordingFit?] {
        let wordings = wordings.map {
            WhisperWording(
                range: $0.range,
                text: $0.text,
                minimumLead: $0.minimumLead,
                advantage: $0.advantage,
                minimumDifference: $0.minimumDifference
            )
        }
        return await whisper.fits(of: wordings, in: recording, maximumStepCount: maximumStepCount).map { fit in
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
