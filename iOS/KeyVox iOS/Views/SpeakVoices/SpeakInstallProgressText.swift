import Foundation

/// The percentage shown beside a KeyVox Speak download while it runs.
enum SpeakInstallProgressText {
    /// Nil unless the state is a download or an install in progress.
    static func percentage(for state: PocketTTSInstallState) -> String? {
        switch state {
        case .downloading(let progress), .installing(let progress):
            return progress.formatted(.percent.precision(.fractionLength(0)).rounded(rule: .toNearestOrAwayFromZero))
        case .notInstalled, .ready, .failed:
            return nil
        }
    }
}
