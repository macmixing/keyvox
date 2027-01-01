import Foundation
import KeyVoxPronunciation
import KeyVoxWhisper
import KeyVoxVoiceActivity

extension WhisperService {
    struct TranscribedChunk {
        let text: String
        let trailingBoundaryFrame: Int?
    }

    public func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool = true,
        enableAutoParagraphs: Bool = true,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        transcribe(
            audioFrames: audioFrames,
            useDictionaryHintPrompt: useDictionaryHintPrompt,
            enableAutoParagraphs: enableAutoParagraphs,
            dictionaryCheck: nil,
            completion: completion
        )
    }

    func transcribe(
        audioFrames: [Float],
        useDictionaryHintPrompt: Bool,
        enableAutoParagraphs: Bool,
        dictionaryCheck: DictionaryRecordingCheck?,
        completion: @escaping (TranscriptionProviderResult?) -> Void
    ) {
        let requestID = beginTranscriptionRequest()
        transcriptionTask?.cancel()
        transcriptionTask = nil

        guard !audioFrames.isEmpty else {
            #if DEBUG
            print("Skipping transcription: audio buffer is empty or silent.")
            #endif
            finishEmptyRequest(requestID, completion: completion)
            return
        }

        isTranscribing = true
        lastResultWasLikelyNoSpeech = false

        // Ensure model is loading (if warmup wasn't called/finished)
        let warmupHandle = scheduleWarmupIfNeeded()
        let shouldUseDictionaryHintPrompt = isPromptHintingEnabled && useDictionaryHintPrompt
        // Hints already steer the engine toward the entries.
        let dictionaryCheck = shouldUseDictionaryHintPrompt ? nil : dictionaryCheck

        let paragraphChunker = self.paragraphChunker
        let speechRangePlanner = WhisperSpeechRangePlanner()
        let noSpeechSegmentProbabilityThreshold = self.noSpeechSegmentProbabilityThreshold
        let noSpeechAverageProbabilityThreshold = self.noSpeechAverageProbabilityThreshold
        let pronunciationLookup = PronunciationLexicon.shared.pronunciationLookup

        transcriptionTask = Task { [weak self] in
            guard let self else { return }
            if let warmupHandle {
                await self.installWarmupResultIfCurrent(warmupHandle)
            }
            if Task.isCancelled {
                self.finishCancelledRequest(
                    requestID,
                    usedDictionaryHintPrompt: shouldUseDictionaryHintPrompt
                )
                return
            }

            self.applyConfiguredLanguage()
            self.whisper?.params.keepsRecording = dictionaryCheck != nil

            if shouldUseDictionaryHintPrompt {
                self.whisper?.params.initialPrompt = self.dictionaryHintPrompt
            } else {
                self.whisper?.params.initialPrompt = ""
                #if DEBUG
                let hintReason = self.isPromptHintingEnabled ? "capture_gated_off" : "globally_disabled"
                print("WhisperService: Dictionary hint prompt not used (\(hintReason)).")
                #endif
            }

            #if DEBUG
            print(
                "Transcribing \(audioFrames.count) raw frames " +
                "language=\(self.configuredLanguage.rawValue)..."
            )
            #endif

            do {
                let voiceActivityAnalysis: VoiceActivityAnalysis?
                if let voiceActivityDetector = self.voiceActivityDetector,
                   let voiceActivity = await voiceActivityDetector.analyze(
                    audioFrames: audioFrames,
                    configuration: .standard
                   ) {
                    guard voiceActivity.containsSpeech else {
                        self.finishSuccessfulRequest(
                            requestID,
                            usedDictionaryHintPrompt: shouldUseDictionaryHintPrompt,
                            finalText: "",
                            paragraphsText: "",
                            inlineText: "",
                            likelyNoSpeech: true,
                            detectedLanguageCode: nil,
                            completion: completion
                        )
                        return
                    }
                    voiceActivityAnalysis = voiceActivity
                } else {
                    voiceActivityAnalysis = nil
                }

                let chunkResult = paragraphChunker.split(
                    audioFrames,
                    speechSegments: voiceActivityAnalysis?.speechSegments ?? []
                )
                #if DEBUG
                let boundaryMs = chunkResult.boundaryFrames.map { Int((Double($0) / 16_000.0) * 1_000.0) }
                let chunkDurationsMs = chunkResult.chunkFrameLengths.map { Int((Double($0) / 16_000.0) * 1_000.0) }
                print(
                    "WhisperService chunking: chunks=\(chunkResult.chunks.count) " +
                    "boundariesMs=\(boundaryMs) " +
                    "silenceBoundaryCount=\(chunkResult.silenceBoundaryFrames.count) " +
                    "fallbackBoundaryCount=\(chunkResult.fallbackBoundaryFrames.count) " +
                    "chunkDurationsMs=\(chunkDurationsMs) " +
                    "maxChunkMs=\(Int((Double(chunkResult.maxChunkFrames) / 16_000.0) * 1_000.0)) " +
                    "silenceThreshold=\(String(format: "%.5f", chunkResult.silenceThreshold))"
                )
                #endif

                var transcribedSegments: [Segment] = []
                var transcribedChunks: [TranscribedChunk] = []
                var dictionaryFindings = DictionaryCheckFindings.none
                var detectedLanguageCode: String? = nil
                var nonEmptyChunkTextCount = 0
                var precedingChunkText = ""
                var vadSkippedChunkCount = 0
                var vadSelectedFrameCount = 0

                for (chunkIndex, chunk) in chunkResult.chunks.enumerated() {
                    if Task.isCancelled {
                        self.finishCancelledRequest(
                            requestID,
                            usedDictionaryHintPrompt: shouldUseDictionaryHintPrompt
                        )
                        return
                    }

                    let sourceChunkFrames = Array(audioFrames[chunk.startFrame..<chunk.endFrame])
                    guard !sourceChunkFrames.isEmpty else { continue }

                    let trailingBoundaryFrame = chunkIndex < (chunkResult.chunks.count - 1)
                        ? chunk.endFrame
                        : nil
                    let selectedSpeechRanges: [WhisperSpeechRangePlanner.FrameRange]?
                    let chunkFrames: [Float]
                    let trailingPaddingMilliseconds: Int

                    if let speechSegments = voiceActivityAnalysis?.speechSegments {
                        let additionalPaddingMilliseconds = 130
                        let plannedRanges = speechRangePlanner.planRanges(
                            for: chunk,
                            speechSegments: speechSegments,
                            audioFrameCount: audioFrames.count,
                            additionalPaddingMilliseconds: additionalPaddingMilliseconds,
                            speechPaddingMilliseconds: Int(
                                VoiceActivityConfiguration.standard.speechPaddingMilliseconds
                            )
                        )
                        let ranges = plannedRanges.ranges
                        selectedSpeechRanges = ranges

                        guard !ranges.isEmpty else {
                            vadSkippedChunkCount += 1
                            transcribedChunks.append(
                                TranscribedChunk(
                                    text: "",
                                    trailingBoundaryFrame: trailingBoundaryFrame
                                )
                            )
                            #if DEBUG
                            print(
                                "WhisperService VAD chunk: chunk=\(chunkIndex + 1)/\(chunkResult.chunks.count) " +
                                "sourceSeconds=\(String(format: "%.2f", Double(sourceChunkFrames.count) / 16_000.0)) " +
                                "action=skip_no_speech_overlap"
                            )
                            #endif
                            continue
                        }

                        chunkFrames = speechRangePlanner.compactedFrames(
                            from: audioFrames,
                            ranges: ranges,
                            maximumInterRangeSilenceMilliseconds: 300
                        )
                        trailingPaddingMilliseconds = plannedRanges.trailingPaddingMilliseconds
                        vadSelectedFrameCount += chunkFrames.count
                    } else {
                        selectedSpeechRanges = nil
                        chunkFrames = sourceChunkFrames
                        trailingPaddingMilliseconds = 0
                    }

                    guard !chunkFrames.isEmpty else {
                        vadSkippedChunkCount += 1
                        transcribedChunks.append(
                            TranscribedChunk(
                                text: "",
                                trailingBoundaryFrame: trailingBoundaryFrame
                            )
                        )
                        #if DEBUG
                        print(
                            "WhisperService VAD chunk: chunk=\(chunkIndex + 1)/\(chunkResult.chunks.count) " +
                            "sourceSeconds=\(String(format: "%.2f", Double(sourceChunkFrames.count) / 16_000.0)) " +
                            "action=skip_empty_selection"
                        )
                        #endif
                        continue
                    }

                    let result = try await self.transcribeChunkWithLeadingPhraseRetry(
                        chunkFrames: chunkFrames,
                        usedDictionaryHintPrompt: shouldUseDictionaryHintPrompt,
                        trailingPaddingMilliseconds: trailingPaddingMilliseconds
                    )
                    let segments = result.segments
                    if detectedLanguageCode == nil {
                        detectedLanguageCode = result.detectedLanguageCode
                    }
                    #if DEBUG
                    self.logChunkSegments(segments, chunkIndex: chunkIndex, totalChunks: chunkResult.chunks.count)
                    #endif
                    transcribedSegments.append(contentsOf: segments)
                    let chunkText = await WhisperSegmentTextAssembler(
                        pronunciationLookup: pronunciationLookup,
                        linguisticAnalyzer: self.linguisticAnalyzer
                    ).assemble(
                        segments.map(\.text),
                        after: precedingChunkText,
                        languageCode: result.detectedLanguageCode,
                        normalizesContinuationCasing: result.detectedLanguageCode == WhisperLanguage.english.rawValue
                    )
                    let normalizedChunkText = self.normalizeWhitespace(chunkText)
                    if !normalizedChunkText.isEmpty {
                        precedingChunkText = normalizedChunkText
                    }
                    let checked = await dictionaryCheck?.check(
                        normalizedChunkText,
                        against: WhisperRecordedSpeech(whisper: self.whisper, recording: result.recording),
                        languageCode: detectedLanguageCode
                    )
                    dictionaryFindings.add(checked?.findings ?? .none)
                    transcribedChunks.append(
                        TranscribedChunk(
                            text: checked?.text ?? normalizedChunkText,
                            trailingBoundaryFrame: trailingBoundaryFrame
                        )
                    )
                    if !normalizedChunkText.isEmpty {
                        nonEmptyChunkTextCount += 1
                    }
                    #if DEBUG
                    let sourceChunkDurationSeconds = Double(sourceChunkFrames.count) / 16_000.0
                    let decodedChunkDurationSeconds = Double(chunkFrames.count) / 16_000.0
                    let selectedRangeSummary = selectedSpeechRanges?.map {
                        "\($0.startFrame)-\($0.endFrame)"
                    } ?? ["full"]
                    let averageChunkNoSpeechProbability: Float = segments.isEmpty
                        ? 1.0
                        : (segments.reduce(0) { $0 + $1.noSpeechProbability } / Float(segments.count))
                    print(
                        "WhisperService chunk result: chunk=\(chunkIndex + 1)/\(chunkResult.chunks.count) " +
                        "sourceSeconds=\(String(format: "%.2f", sourceChunkDurationSeconds)) " +
                        "decodedSeconds=\(String(format: "%.2f", decodedChunkDurationSeconds)) " +
                        "selectedRanges=\(selectedRangeSummary) " +
                        "segments=\(segments.count) " +
                        "avgNoSpeech=\(String(format: "%.3f", averageChunkNoSpeechProbability)) " +
                        "emptyText=\(normalizedChunkText.isEmpty)"
                    )
                    #endif
                }

                // Check if task was cancelled before proceeding
                if Task.isCancelled {
                    self.finishCancelledRequest(
                        requestID,
                        usedDictionaryHintPrompt: shouldUseDictionaryHintPrompt
                    )
                    return
                }

                let paragraphText = self.assembleTranscription(
                    from: transcribedChunks,
                    silenceBoundaryFrames: Set(chunkResult.silenceBoundaryFrames),
                    enableAutoParagraphs: true
                )
                let inlineText = self.assembleTranscription(
                    from: transcribedChunks,
                    silenceBoundaryFrames: Set(chunkResult.silenceBoundaryFrames),
                    enableAutoParagraphs: false
                )
                let hasSegments = !transcribedSegments.isEmpty
                let allSegmentsHighNoSpeech = hasSegments && transcribedSegments.allSatisfy {
                    $0.noSpeechProbability >= noSpeechSegmentProbabilityThreshold
                }
                let averageNoSpeechProbability: Float = hasSegments
                    ? transcribedSegments.reduce(0) { $0 + $1.noSpeechProbability } / Float(transcribedSegments.count)
                    : 1.0
                let likelyNoSpeechByDecoder = !hasSegments
                    || allSegmentsHighNoSpeech
                    || averageNoSpeechProbability >= noSpeechAverageProbabilityThreshold

                let cleanedParagraphText = self.normalizeWhitespace(paragraphText, preservingNewlines: true)
                let cleanedInlineText = self.normalizeWhitespace(inlineText)
                let selectedText = enableAutoParagraphs ? cleanedParagraphText : cleanedInlineText
                let finalText = likelyNoSpeechByDecoder ? "" : selectedText
                #if DEBUG
                print(
                    "WhisperService paragraphing: segments=\(transcribedSegments.count) " +
                    "enabled=\(enableAutoParagraphs) " +
                    "hasParagraphBreaks=\(cleanedParagraphText.contains("\n\n"))"
                )
                print(
                    "WhisperService final decode: totalChunks=\(chunkResult.chunks.count) " +
                    "nonEmptyChunks=\(nonEmptyChunkTextCount) " +
                    "vadSkippedChunks=\(vadSkippedChunkCount) " +
                    "vadSelectedFrames=\(vadSelectedFrameCount) " +
                    "segments=\(transcribedSegments.count) " +
                    "likelyNoSpeech=\(likelyNoSpeechByDecoder) " +
                    "finalChars=\(finalText.count)"
                )
                #endif

                self.finishSuccessfulRequest(
                    requestID,
                    usedDictionaryHintPrompt: shouldUseDictionaryHintPrompt,
                    finalText: finalText,
                    paragraphsText: likelyNoSpeechByDecoder ? "" : cleanedParagraphText,
                    inlineText: likelyNoSpeechByDecoder ? "" : cleanedInlineText,
                    likelyNoSpeech: likelyNoSpeechByDecoder,
                    detectedLanguageCode: detectedLanguageCode,
                    dictionaryFindings: dictionaryFindings,
                    completion: completion
                )
            } catch {
                if Task.isCancelled {
                    self.finishCancelledRequest(
                        requestID,
                        usedDictionaryHintPrompt: shouldUseDictionaryHintPrompt
                    )
                    return
                }

                #if DEBUG
                print("Transcription error: \(error)")
                #endif
                self.finishFailedRequest(
                    requestID,
                    usedDictionaryHintPrompt: shouldUseDictionaryHintPrompt,
                    completion: completion
                )
            }
        }
    }

    // Legacy support for file-based transcription (can be removed later)
    public func transcribe(audioURL: URL, completion: @escaping (TranscriptionProviderResult?) -> Void) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let audioFrames = try SpeechAudioFileLoader.load(url: audioURL)
                self.transcribe(audioFrames: audioFrames, enableAutoParagraphs: true, completion: completion)
            } catch {
                completion(nil)
            }
        }
    }


    func assembleTranscription(
        from chunks: [TranscribedChunk],
        silenceBoundaryFrames: Set<Int>,
        enableAutoParagraphs: Bool
    ) -> String {
        guard !chunks.isEmpty else { return "" }

        let punctuationNormalizer = TerminalPunctuationNormalizer()
        var assembled = ""
        var lastNonEmptyChunkIndex: Int?

        for (index, chunk) in chunks.enumerated() {
            guard !chunk.text.isEmpty else { continue }

            if let previousIndex = lastNonEmptyChunkIndex, !assembled.isEmpty {
                let sawSilenceBoundary = enableAutoParagraphs && chunks[previousIndex..<index].contains {
                    guard let boundaryFrame = $0.trailingBoundaryFrame else { return false }
                    return silenceBoundaryFrames.contains(boundaryFrame)
                }
                let separator = sawSilenceBoundary &&
                    punctuationNormalizer.hasTerminalSentencePunctuation(chunks[previousIndex].text)
                    ? "\n\n"
                    : " "
                assembled += separator
            }

            assembled += chunk.text
            lastNonEmptyChunkIndex = index
        }

        return assembled.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func normalizeWhitespace(_ text: String, preservingNewlines: Bool = false) -> String {
        guard !preservingNewlines else {
            let normalizedLines = text
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { line in
                    String(line)
                        .replacingOccurrences(of: "[\\t ]+", with: " ", options: .regularExpression)
                        .trimmingCharacters(in: .whitespaces)
                }
            return normalizedLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    #if DEBUG
    private func logChunkSegments(_ segments: [Segment], chunkIndex: Int, totalChunks: Int) {
        guard !segments.isEmpty else {
            print("WhisperService segments: chunk=\(chunkIndex + 1)/\(totalChunks) count=0")
            return
        }
        let rawDebugTextLoggingEnabled = ProcessInfo.processInfo.environment["KVX_DEBUG_LOG_RAW_TEXT"] == "1"

        let segmentSummaries = segments.prefix(3).enumerated().map { index, segment in
            let loggedText: String
            if rawDebugTextLoggingEnabled {
                let compactText = normalizeWhitespace(segment.text)
                loggedText = compactText.count > 80 ? String(compactText.prefix(80)) + "…" : compactText
            } else {
                loggedText = "<redacted>"
            }
            return
                "#\(index + 1){start=\(segment.startTime),end=\(segment.endTime),p=\(String(format: "%.3f", segment.noSpeechProbability)),text=\(loggedText)}"
        }.joined(separator: " ")

        print(
            "WhisperService segments: chunk=\(chunkIndex + 1)/\(totalChunks) count=\(segments.count) \(segmentSummaries)"
        )
    }
    #endif
}
