import Foundation

/// Re-decodes the audio around each long pause while the user keeps talking, so the tagger learns after
/// dictation ends whether the engine still hears a sentence break where its chunks will be joined.
/// A pause is decoded once 1 s of audio follows it, so the last pause before the user stops has a
/// decode too, and again with the full window once 3 s follow; the later decode replaces the earlier.
/// Decodes run one at a time on the engine's loaded model; `finish()` waits for the one in flight and
/// drops the ones still queued.
public final class DictationSeamRedecodeSession: @unchecked Sendable {
    /// How much new audio arrives between looks for a finished pause.
    static let scanStepFrames = DictationSeamWindow.sampleRate / 2
    /// Audio after a pause before its first decode.
    static let earlyFrames = DictationSeamWindow.sampleRate

    private let redecoder: any DictationSeamRedecoding
    private let engine: DictationTranscriptionEngine
    private let chunker: AudioParagraphChunker
    private let lock = NSLock()
    private var frames: [Float] = []
    private var scannedFrameCount = 0
    /// Pauses decoded or waiting, and whether that decode had the full window after the pause.
    private var scheduledPauses: [(pause: Range<Int>, hasFullWindow: Bool)] = []
    private var redecodes: [DictationSeamRedecode] = []
    private var lastDecode: Task<Void, Never>?
    private var isClosed = false
    private var wasCancelled = false

    /// Whether `cancel()` ended the session, so the dictation waiting on it was abandoned.
    public var isCancelled: Bool { lock.withLock { wasCancelled } }

    /// Nil when the engine has no loaded model to decode with.
    @MainActor
    public init?(redecoder: any DictationSeamRedecoding, chunker: AudioParagraphChunker = AudioParagraphChunker()) {
        guard let engine = redecoder.seamRedecodeEngine else { return nil }
        self.redecoder = redecoder
        self.engine = engine
        self.chunker = chunker
    }

    /// Adds 16 kHz mono capture frames in recording order. Safe from any thread.
    public func append(_ newFrames: [Float]) {
        lock.lock()
        defer { lock.unlock() }
        guard !isClosed, !newFrames.isEmpty else { return }
        frames.append(contentsOf: newFrames)
        guard frames.count - scannedFrameCount >= Self.scanStepFrames else { return }
        scannedFrameCount = frames.count
        // The chunker's own silent runs, with enough audio after each to decode.
        for pause in chunker.split(frames).silenceRuns where frames.count - pause.upperBound >= Self.earlyFrames {
            let hasFullWindow = frames.count - pause.upperBound >= DictationSeamWindow.contextFrames
            if let index = scheduledPauses.firstIndex(where: { $0.pause.overlaps(pause) }) {
                guard hasFullWindow, !scheduledPauses[index].hasFullWindow else { continue }
                scheduledPauses[index] = (pause, true)
            } else {
                scheduledPauses.append((pause, hasFullWindow))
            }
            schedule(pause)
        }
    }

    /// Stops listening, waits for the decode in flight and returns every seam decoded so far.
    public func finish() async -> DictationSeamRedecodes {
        let pending = lock.withLock {
            close()
            return lastDecode
        }
        await pending?.value
        return lock.withLock { DictationSeamRedecodes(engine: engine, redecodes: redecodes) }
    }

    /// Waits for every decode scheduled so far while the session keeps listening, for feeding a
    /// recording faster than it was spoken.
    public func waitForScheduledDecodes() async {
        await lock.withLock { lastDecode }?.value
    }

    /// Stops listening and abandons the dictation without waiting.
    public func cancel() {
        lock.withLock {
            close()
            wasCancelled = true
            lastDecode?.cancel()
        }
    }

    // Called with the lock held. Scheduled decodes hold their own audio.
    private func close() {
        isClosed = true
        frames = []
    }

    // Called with the lock held.
    private func schedule(_ pause: Range<Int>) {
        let start = max(0, pause.lowerBound - DictationSeamWindow.leadingRegionFrames)
        let end = min(frames.count, pause.upperBound + DictationSeamWindow.contextFrames)
        let audio = Array(frames[start..<end])
        let local = (pause.lowerBound - start)..<(pause.upperBound - start)
        let previous = lastDecode
        let redecoder = self.redecoder, engine = self.engine
        lastDecode = Task { @MainActor [weak self] in
            await previous?.value
            // A decode still queued when listening stops is dropped, so the stop waits for one at most.
            guard let self, !self.lock.withLock({ self.isClosed }) else { return }
            guard !Task.isCancelled, redecoder.seamRedecodeEngine == engine,
                  let text = await redecoder.redecodeSeam(audio, pause: local) else { return }
            self.lock.withLock {
                self.redecodes.removeAll { $0.pause.overlaps(pause) }
                self.redecodes.append(DictationSeamRedecode(pause: pause, text: text))
            }
        }
    }
}
