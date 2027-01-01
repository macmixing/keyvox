/// A provider that can check dictionary entries against the recording while its engine holds it.
@MainActor
protocol DictionaryCheckingProvider: AnyObject {
    func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool,
        enableAutoParagraphs: Bool,
        dictionaryCheck: DictionaryRecordingCheck?,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    )
}
