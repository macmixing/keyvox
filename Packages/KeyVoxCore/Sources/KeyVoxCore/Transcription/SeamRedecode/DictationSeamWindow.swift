import Foundation

/// The audio a seam re-decode hears: about 3 s of speech on each side of a long pause.
public enum DictationSeamWindow {
    static let sampleRate = 16_000
    /// Speech kept on each side of the pause.
    static let contextFrames = 3 * sampleRate
    /// Audio before the pause handed to the engine, so gaps can be shortened and 3 s of speech remain.
    static let leadingRegionFrames = 8 * sampleRate

    /// Contiguous audio from 3 s before the pause to 3 s after it, with the whole pause. Parakeet
    /// decodes chunks as raw audio, so its window does too.
    public static func contiguousRange(around pause: Range<Int>, frameCount: Int) -> Range<Int> {
        max(0, pause.lowerBound - contextFrames)..<min(frameCount, pause.upperBound + contextFrames)
    }

    /// From speech ranges a detector selected, 3 s of speech before the pause, the speech inside it
    /// and 3 s after it. Whisper decodes chunks from selected speech, so its window does too.
    public static func speechRanges(_ selected: [Range<Int>], around pause: Range<Int>) -> [Range<Int>] {
        var before: [Range<Int>] = []
        var need = contextFrames
        for range in selected.reversed() where need > 0 {
            let end = min(range.upperBound, pause.lowerBound)
            guard end > range.lowerBound else { continue }
            let start = max(range.lowerBound, end - need)
            before.insert(start..<end, at: 0)
            need -= end - start
        }
        let inside = selected.compactMap { range -> Range<Int>? in
            let start = max(range.lowerBound, pause.lowerBound), end = min(range.upperBound, pause.upperBound)
            return start < end ? start..<end : nil
        }
        var after: [Range<Int>] = []
        need = contextFrames
        for range in selected where need > 0 {
            let start = max(range.lowerBound, pause.upperBound)
            guard range.upperBound > start else { continue }
            let end = min(range.upperBound, start + need)
            after.append(start..<end)
            need -= end - start
        }
        return before + inside + after
    }
}
