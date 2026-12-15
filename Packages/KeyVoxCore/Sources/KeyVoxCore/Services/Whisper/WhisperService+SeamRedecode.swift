import Foundation
import KeyVoxPronunciation
import KeyVoxVoiceActivity
import KeyVoxWhisper

extension WhisperService: DictationSeamRedecoding {
    public var seamRedecodeEngine: DictationTranscriptionEngine? {
        isModelReady ? .whisper : nil
    }

    /// Decodes the window like a chunk: detected speech with gaps shortened, no dictionary prompt.
    /// Uses only the model already loaded and never runs beside a transcription.
    public func redecodeSeam(_ audio: [Float], pause: Range<Int>) async -> String? {
        guard whisper != nil, !isTranscribing else { return nil }
        let planner = WhisperSpeechRangePlanner()
        var selected = [0..<audio.count]
        if let voiceActivityDetector,
           let voiceActivity = await voiceActivityDetector.analyze(audioFrames: audio, configuration: .standard) {
            selected = planner.planRanges(
                for: AudioParagraphChunker.Chunk(startFrame: 0, endFrame: audio.count),
                speechSegments: voiceActivity.speechSegments,
                audioFrameCount: audio.count,
                additionalPaddingMilliseconds: 130,
                speechPaddingMilliseconds: Int(VoiceActivityConfiguration.standard.speechPaddingMilliseconds)
            ).ranges.map { $0.startFrame..<$0.endFrame }
        }
        let frames = planner.compactedFrames(
            from: audio,
            ranges: DictationSeamWindow.speechRanges(selected, around: pause)
                .map { WhisperSpeechRangePlanner.FrameRange(startFrame: $0.lowerBound, endFrame: $0.upperBound) },
            maximumInterRangeSilenceMilliseconds: 300
        )
        guard !frames.isEmpty, let whisper, !isTranscribing else { return nil }
        applyConfiguredLanguage()
        whisper.params.initialPrompt = ""
        guard let result = try? await transcribeChunkWithLeadingPhraseRetry(
            chunkFrames: frames,
            usedDictionaryHintPrompt: false,
            trailingPaddingMilliseconds: 0
        ) else { return nil }
        let text = await WhisperSegmentTextAssembler(
            pronunciationLookup: PronunciationLexicon.shared.pronunciationLookup,
            linguisticAnalyzer: linguisticAnalyzer
        ).assemble(
            result.segments.map(\.text),
            after: "",
            languageCode: result.detectedLanguageCode,
            normalizesContinuationCasing: result.detectedLanguageCode == WhisperLanguage.english.rawValue
        )
        return normalizeWhitespace(text)
    }
}
