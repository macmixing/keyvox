import KeyVoxSpeechRuntime
import XCTest
@testable import KeyVoxWhisper

final class WhisperWordingScorerTests: XCTestCase {
    func testDifferenceComparesTheWholeSequenceOfBothWordings() throws {
        let model = ScriptedDecoder(segments: [[" red", " fox", " ran", " off", "."]])
        let fits = model.fits(of: [model.wording(" fox", "fix")])
        let expected = model.logProbability(of: [" red", " fix", " ran", " off", "."])
            - model.logProbability(of: [" red", " fox", " ran", " off", "."])
        XCTAssertEqual(try XCTUnwrap(fits[0]?.difference), expected, accuracy: 1e-4)
        XCTAssertEqual(fits[0]?.tokenCount, 1)
    }

    func testEveryWordingIsDecodedBehindTheWordsHeardBeforeIt() throws {
        let replacements = [(" off", "red"), (" red", "off"), (" fox", "ran fix"), (" fox", "fix")]
        for isSinglePass in [true, false] {
            let model = ScriptedDecoder(segments: [[" red", " fox", " ran", " off", "."]], isSinglePass: isSinglePass)
            let fits = model.fits(of: replacements.map { model.wording($0.0, $0.1) })
            for (replacement, fit) in zip(replacements, fits) {
                let alone = ScriptedDecoder(segments: [[" red", " fox", " ran", " off", "."]], isSinglePass: false)
                let expected = alone.fits(of: [alone.wording(replacement.0, replacement.1)])[0]
                XCTAssertEqual(
                    try XCTUnwrap(fit?.difference),
                    try XCTUnwrap(expected?.difference),
                    accuracy: 1e-5
                )
            }
        }
    }

    func testScoringStopsBelowTheLeastDifference() {
        let model = ScriptedDecoder(segments: [[" red", " fox", " ran", " off", "."]])
        let allSteps = { model.decodeCount = 0; _ = model.fits(of: [model.wording(" red", "fix fix fix fix")]) }
        allSteps()
        let completeCount = model.decodeCount
        model.decodeCount = 0
        let fits = model.fits(of: [model.wording(" red", "fix fix fix fix", minimumDifference: 0)])
        XCTAssertNotNil(fits[0])
        XCTAssertNil(fits[0]?.difference)
        XCTAssertLessThan(model.decodeCount, completeCount)
    }

    func testWordsBeforeTheAudioTheModelHoldsAreNotCompared() {
        let model = ScriptedDecoder(segments: [[" red", " fox"], [" ran", " off", "."]], firstSegment: 1)
        let fits = model.fits(of: [model.wording(" fox", "fix"), model.wording(" off", "red")])
        XCTAssertNil(fits[0])
        XCTAssertNotNil(fits[1]?.difference)
    }

    func testSegmentsOfOneStretchKeepTheTimestampBetweenThem() throws {
        let model = ScriptedDecoder(segments: [[" red", " fox"], [" ran", " off", "."]])
        _ = model.fits(of: [model.wording(" off", "red")])
        let end = model.timestamp(1)
        XCTAssertEqual(
            Array(model.decoded.prefix(6)),
            [model.start] + model.ids([" red", " fox"]) + [end, end] + model.ids([" ran"])
        )
    }

    func testAnotherRecordingAndACancelledComparisonHaveNoFits() {
        let model = ScriptedDecoder(segments: [[" red", " fox", "."]])
        let wording = model.wording(" fox", "fix")
        XCTAssertNil(model.scorer.fits(
            of: [wording],
            in: WhisperRecording(id: UUID(), text: model.recording.text),
            isCancelled: { false }
        )[0])
        XCTAssertNil(model.scorer.fits(of: [wording], in: model.recording, isCancelled: { true })[0])
        model.scorer.replaceSource(with: nil)
        XCTAssertNil(model.fits(of: [wording])[0])
    }
}

/// Predicts each token from the one before it, and fails when it is asked to carry on from tokens
/// it has not decoded.
private final class ScriptedDecoder {
    private static let pieces = [" red", " fox", " ran", " off", ".", " fix"]

    let start = whisper_token(pieces.count)
    private var firstTimestamp: whisper_token { start + 1 }
    private var vocabularySize: Int { Int(firstTimestamp) + 10 }
    private let segments: [[String]]
    private let firstSegment: Int
    private let isSinglePass: Bool
    private let logits = UnsafeMutablePointer<Float>.allocate(capacity: 32)
    private(set) var decoded: [whisper_token] = []
    var decodeCount = 0
    let recording: WhisperRecording

    lazy var scorer: WhisperWordingScorer = {
        var runtime = WhisperTokenRuntime.live
        runtime.startTokens = { [unowned self] _ in [start] }
        runtime.firstTimestamp = { [unowned self] _ in firstTimestamp }
        runtime.maximumTokenCount = { _ in 64 }
        runtime.vocabularySize = { [unowned self] _ in vocabularySize }
        runtime.textTokens = { _ in
            // Letters join in this order.
            let joins = Self.pieces.flatMap { piece in (2...max(2, piece.count)).map { String(piece.prefix($0)) } }
            return Self.pieces.enumerated().map { (whisper_token($0), $1) }
                + (joins + (joins.joined()).map(String.init)).enumerated().map { (whisper_token(1_000 + $0), $1) }
        }
        runtime.segments = { [unowned self] _, indexes in indexes.map { heardSegment(Int($0)) } }
        runtime.decode = { [unowned self] _, tokens, position, _ in
            decodeCount += tokens.count
            guard position <= decoded.count else {
                XCTFail("Decoding started behind tokens that were never decoded")
                return nil
            }
            decoded = decoded.prefix(position) + tokens
            for id in 0..<vocabularySize { logits[id] = logit(of: id, after: tokens[tokens.count - 1]) }
            return UnsafePointer(logits)
        }
        return WhisperWordingScorer(runtime: runtime)
    }()

    init(segments: [[String]], firstSegment: Int = 0, isSinglePass: Bool = true) {
        self.segments = segments
        self.firstSegment = firstSegment
        self.isSinglePass = isSinglePass
        recording = WhisperRecording(id: UUID(), text: segments.joined().joined())
        let params = WhisperParams.default
        params.temperature_inc = 0
        params.no_context = isSinglePass
        scorer.replaceSource(with: WhisperWordingScorer.Source(
            recordingID: recording.id,
            context: OpaquePointer(bitPattern: 1)!,
            languageID: 0,
            params: params.whisperParams,
            segmentCount: Int32(segments.count),
            firstSegment: Int32(firstSegment)
        ))
        if isSinglePass { decoded = [start] + sequence(from: firstSegment) }
    }

    deinit { logits.deallocate() }

    func fits(of wordings: [WhisperWording]) -> [WhisperWordingFit?] {
        scorer.fits(of: wordings, in: recording, isCancelled: { false })
    }

    func wording(_ heard: String, _ text: String, minimumDifference: Float = -.infinity) -> WhisperWording {
        let text8 = Array(recording.text.utf8), word = Array(heard.dropFirst().utf8)
        let start = text8.indices.first { text8[$0...].starts(with: word) }!
        return WhisperWording(range: start..<(start + word.count), text: text) { _ in minimumDifference }
    }

    func ids(_ pieces: [String]) -> [whisper_token] {
        pieces.map { whisper_token(Self.pieces.firstIndex(of: $0)!) }
    }

    func timestamp(_ segment: Int) -> whisper_token { firstTimestamp + whisper_token(segment) }

    func logProbability(of pieces: [String]) -> Float {
        logProbability(of: [start] + ids(pieces))
    }

    private func logProbability(of ids: [whisper_token]) -> Float {
        zip(ids, ids.dropFirst()).reduce(0) { $0 + logProbability(of: $1.1, after: $1.0) }
    }

    private func sequence(from first: Int) -> [whisper_token] {
        segments.indices[first...].flatMap { segment in
            (segment > first ? [timestamp(segment)] : []) + ids(segments[segment]) + [timestamp(segment + 1)]
        }
    }

    private func heardSegment(_ index: Int) -> WhisperHeardSegment {
        let before = index > firstSegment ? timestamp(index) : start
        let tokens = ids(segments[index]) + [timestamp(index + 1)]
        return WhisperHeardSegment(
            startTime: Int64(index) * 2,
            endTime: Int64(index + 1) * 2,
            tokens: zip([before] + tokens, tokens).map { previous, id in
                WhisperHeardToken(
                    id: id,
                    logProbability: logProbability(of: id, after: previous),
                    bytes: id < start ? Array(Self.pieces[Int(id)].utf8) : []
                )
            }
        )
    }

    private func logit(of id: Int, after previous: whisper_token) -> Float {
        Float((id * 7 + Int(previous) * 5) % 11) / 3
    }

    private func logProbability(of id: whisper_token, after previous: whisper_token) -> Float {
        let sum = (0..<vocabularySize).reduce(Float(0)) { $0 + exp(logit(of: $1, after: previous)) }
        return logit(of: Int(id), after: previous) - log(sum)
    }
}
