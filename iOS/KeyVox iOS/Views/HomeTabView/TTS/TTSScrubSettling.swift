import Foundation

/// What counts as the same position for a released scrub, within one tolerance. The thumb stays
/// where it was dropped until playback reports a position that close to it, so a seek that lands a
/// moment later never shows the old position in between; and a scrub released that close to where
/// it began has not moved playback.
enum TTSScrubSettling {
    static let toleranceSeconds: Double = 0.5

    static func hasSettled(reportedSeconds: Double, targetSeconds: Double) -> Bool {
        abs(reportedSeconds - targetSeconds) <= toleranceSeconds
    }

    /// Whether a scrub released at `releasedSeconds` left the thumb somewhere other than
    /// `startSeconds`, where it was when the scrub began.
    static func isNewPosition(releasedSeconds: Double, startSeconds: Double) -> Bool {
        abs(releasedSeconds - startSeconds) > toleranceSeconds
    }
}
