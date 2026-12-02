import Foundation

/// How a released scrub hands the thumb back to playback: the thumb stays where it was dropped
/// until playback reports a position this close to it, so a seek that lands a moment later
/// never shows the old position in between.
enum TTSScrubSettling {
    static let toleranceSeconds: Double = 0.5

    static func hasSettled(reportedSeconds: Double, targetSeconds: Double) -> Bool {
        abs(reportedSeconds - targetSeconds) <= toleranceSeconds
    }
}
