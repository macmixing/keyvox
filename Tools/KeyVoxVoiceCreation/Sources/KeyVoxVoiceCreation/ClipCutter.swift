import Foundation

/// Cuts a fixed-length clip out of a recording, padding with silence past the recording's end.
enum ClipCutter {
    static func clip(_ samples: [Float], startSample: Int, length: Int) -> [Float] {
        var clip = [Float](repeating: 0, count: length)
        let start = max(0, startSample)
        let available = max(0, min(length, samples.count - start))
        if available > 0 {
            clip.replaceSubrange(0..<available, with: samples[start..<(start + available)])
        }
        return clip
    }
}
