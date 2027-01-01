@testable import KeyVoxCore

/// A recording that fits each wording as well as the test says.
struct FakeRecordedSpeech: RecordedSpeech {
    let engine: RecordingCheckPolicy.Engine
    let text: String
    let stepCount = 0
    /// By wording. One that is missing cannot be compared.
    let differences: [String: Float]
    var tokenCount = 3

    func fits(of wordings: [RecordedWording], maximumStepCount: Int) async -> [RecordedWordingFit?] {
        wordings.map { wording in
            differences[wording.text].map { difference in
                RecordedWordingFit(difference: difference < wording.minimumDifference(tokenCount) ? nil : difference, tokenCount: tokenCount)
            }
        }
    }
}
