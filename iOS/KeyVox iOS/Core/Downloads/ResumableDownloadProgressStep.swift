import Foundation

/// How far a download must move before its progress is worth saving and showing again.
enum ResumableDownloadProgressStep {
    static let minimumFraction = 0.01

    static func isReached(from savedFraction: Double, to fraction: Double) -> Bool {
        fraction - savedFraction >= minimumFraction
    }
}
