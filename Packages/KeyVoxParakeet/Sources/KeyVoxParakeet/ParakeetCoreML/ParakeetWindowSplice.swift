#if canImport(CoreML)
import Foundation

/// Joins a decode window to a later one that repeats its last seconds of audio.
///
/// Each window decodes its own start without hearing what came before, so a word there can gain a
/// capital or repeat part of the word before it. Where both windows wrote the same token at the same
/// time, each has heard the audio around it, so the text switches windows at such a token.
enum ParakeetWindowSplice {
    /// How far apart in recording frames the windows may place the same token: three encoder steps.
    static let maximumTimeDifference = 3_840

    /// `overlap` is the recording range both windows decoded with audio on either side of it.
    static func merged(
        _ accumulated: [ParakeetCoreMLBackend.EmittedToken],
        with next: [ParakeetCoreMLBackend.EmittedToken],
        overlap: Range<Int>
    ) -> [ParakeetCoreMLBackend.EmittedToken] {
        guard let firstFrame = next.first?.startFrame else { return accumulated }
        let middle = (overlap.lowerBound + overlap.upperBound) / 2
        var splice: (accumulated: Int, next: Int, distance: Int)?
        for (index, token) in accumulated.enumerated() where overlap.contains(token.startFrame) {
            let distance = abs(token.startFrame - middle)
            guard distance < splice?.distance ?? .max,
                  let match = next.firstIndex(where: {
                      $0.tokenID == token.tokenID && abs($0.startFrame - token.startFrame) <= maximumTimeDifference
                  })
            else { continue }
            splice = (index, match, distance)
        }
        guard let splice else {
            return accumulated.filter { $0.endFrame <= firstFrame } + next
        }
        return Array(accumulated[..<splice.accumulated]) + next[splice.next...]
    }
}
#endif
