#if canImport(CoreML)
import Foundation
import CoreML

internal final class ParakeetCoreMLBackend: ParakeetRuntimeBackend {
    let preprocessorModel: MLModel
    let encoderModel: MLModel
    let decoderModel: MLModel
    let jointModel: MLModel
    let vocabulary: ParakeetVocabulary
    let blankTokenID: Int32
    let usesCurrentArtifactLayout: Bool
    /// Only some joint models tell how likely tokens are that they do not choose.
    let canCompareWordings: Bool
    let lock = NSLock()
    var activeRequestID = UUID()
    /// What the last transcription leaves for comparing other wordings with it, for as long as
    /// somebody has its handle. Guarded by `lock`.
    weak var lastRecording: ParakeetCoreMLRecording?
    private var loadedWordPieces: ParakeetWordPieces?

    init(modelDirectoryURL: URL) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: modelDirectoryURL.path) else {
            throw ParakeetError.modelNotFound
        }

        let preprocessorDirectoryURL = modelDirectoryURL.appendingPathComponent(Constants.preprocessorDirectoryName, isDirectory: true)
        let encoderDirectoryURL = Self.preferredEncoderDirectoryURL(in: modelDirectoryURL, fileManager: fileManager)
        let decoderDirectoryURL = modelDirectoryURL.appendingPathComponent(Constants.decoderDirectoryName, isDirectory: true)
        let jointDirectoryURL = Self.preferredJointDirectoryURL(in: modelDirectoryURL, fileManager: fileManager)

        let requiredDirectoryURLs = [
            preprocessorDirectoryURL,
            encoderDirectoryURL,
            decoderDirectoryURL,
            jointDirectoryURL,
        ]

        for directoryURL in requiredDirectoryURLs where !fileManager.fileExists(atPath: directoryURL.path) {
            throw ParakeetError.initializationFailed
        }

        let preprocessorConfiguration = MLModelConfiguration()
        preprocessorConfiguration.computeUnits = .cpuOnly

        let inferenceConfiguration = MLModelConfiguration()
        inferenceConfiguration.computeUnits = .cpuAndNeuralEngine

        do {
            self.preprocessorModel = try MLModel(contentsOf: preprocessorDirectoryURL, configuration: preprocessorConfiguration)
            self.encoderModel = try MLModel(contentsOf: encoderDirectoryURL, configuration: inferenceConfiguration)
            self.decoderModel = try MLModel(contentsOf: decoderDirectoryURL, configuration: inferenceConfiguration)
            self.jointModel = try MLModel(contentsOf: jointDirectoryURL, configuration: inferenceConfiguration)
            self.canCompareWordings = Self.namesLikeliestTokens(jointModel)
            self.vocabulary = try ParakeetVocabulary(modelDirectoryURL: modelDirectoryURL)
            self.blankTokenID = vocabulary.tokenCount
            self.usesCurrentArtifactLayout = encoderDirectoryURL.lastPathComponent == Constants.encoderInt4DirectoryName
                || jointDirectoryURL.lastPathComponent == Constants.jointV3DirectoryName
            debugLog("loaded_encoder=\(encoderDirectoryURL.lastPathComponent)")
            debugLog("loaded_joint=\(jointDirectoryURL.lastPathComponent)")
        } catch let error as ParakeetError {
            throw error
        } catch {
            throw ParakeetError.initializationFailed
        }
    }

    func transcribe(audioFrames: [Float], params: ParakeetParams) async throws -> ParakeetTranscriptionResult {
        let requestID = beginRequest()
        var detectedLanguageCode: String?
        var detectedLanguageName: String?
        var mergedTokens: [EmittedToken] = []
        var noSpeechProbability: Float?

        var recordedWindows: [ParakeetCoreMLRecording.Window] = []

        for window in Self.decodeWindows(forFrameCount: audioFrames.count) {
            await Task.yield()
            try throwIfCancelled(requestID)

            let chunkFrames = Array(audioFrames[window.startFrame..<window.endFrame])
            let decodedChunk = try decodeChunk(
                audioFrames: chunkFrames,
                params: params,
                requestID: requestID,
                startFrame: window.startFrame,
                windowIndex: recordedWindows.count
            )
            if let recordedWindow = decodedChunk.recording { recordedWindows.append(recordedWindow) }
            await Task.yield()
            try throwIfCancelled(requestID)

            if detectedLanguageCode == nil {
                detectedLanguageCode = decodedChunk.detectedLanguageCode
                detectedLanguageName = decodedChunk.detectedLanguageName
            }

            mergedTokens = Self.mergedTokens(
                mergedTokens,
                appending: decodedChunk.emittedTokens,
                usesTailContext: window.usesTailContext
            )

            if let chunkNoSpeechProbability = decodedChunk.noSpeechProbability {
                noSpeechProbability = max(noSpeechProbability ?? 0, chunkNoSpeechProbability)
            }
        }

        let mergedTokenIDs = mergedTokens.map(\.tokenID)
        let mergedText = vocabulary.decodedText(from: mergedTokenIDs)
        let confidenceTotal = mergedTokens.reduce(Float(0)) { $0 + $1.confidence }
        let averageConfidence = !mergedTokens.isEmpty
            ? confidenceTotal / Float(mergedTokens.count)
            : nil
        let segments = mergedText.isEmpty
            ? []
            : [
                ParakeetSegment(
                    startTime: 0,
                    endTime: milliseconds(forFrameCount: audioFrames.count),
                    text: mergedText,
                    confidence: averageConfidence,
                    noSpeechProbability: noSpeechProbability
                )
            ]

        return ParakeetTranscriptionResult(
            segments: segments,
            detectedLanguageCode: detectedLanguageCode,
            detectedLanguageName: detectedLanguageName,
            recording: holdRecording(windows: recordedWindows, tokens: mergedTokens, requestID: requestID)
        )
    }

    private func holdRecording(
        windows: [ParakeetCoreMLRecording.Window],
        tokens: [EmittedToken],
        requestID: UUID
    ) -> ParakeetRecording? {
        guard !windows.isEmpty, !tokens.isEmpty else { return nil }
        let recording = ParakeetCoreMLRecording(
            windows: windows,
            tokens: tokens.map { ($0.origin, vocabulary.writtenText(for: $0.tokenID) ?? "") }
        )
        return lock.withLock {
            guard activeRequestID == requestID else { return nil }
            lastRecording = recording
            return ParakeetRecording(
                text: recording.tokens.map(\.text).joined(),
                stepCount: windows.reduce(0) { $0 + $1.modelStepCount },
                contents: recording
            )
        }
    }

    /// Made when it is first needed, since most transcriptions have no other wording to compare.
    var wordPieces: ParakeetWordPieces {
        lock.withLock {
            if let loadedWordPieces { return loadedWordPieces }
            let pieces = ParakeetWordPieces(vocabulary: vocabulary)
            loadedWordPieces = pieces
            return pieces
        }
    }

    func cancelCurrentTranscription() {
        lock.lock()
        activeRequestID = UUID()
        lastRecording = nil
        lock.unlock()
    }

    func unload() {
        cancelCurrentTranscription()
    }

    func beginRequest() -> UUID {
        lock.lock()
        defer { lock.unlock() }
        let requestID = UUID()
        activeRequestID = requestID
        lastRecording = nil
        return requestID
    }

    func isCurrentRequest(_ requestID: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return activeRequestID == requestID
    }

    func throwIfCancelled(_ requestID: UUID) throws {
        if Task.isCancelled || !isCurrentRequest(requestID) {
            throw ParakeetError.cancelled
        }
    }

    func debugLog(_ message: String) {
#if DEBUG
        print("[ParakeetCoreML] \(message)")
#endif
    }
}

#endif
