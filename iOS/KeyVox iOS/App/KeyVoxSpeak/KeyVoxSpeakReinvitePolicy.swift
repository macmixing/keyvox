import Foundation

/// Who the one-time Speak re-invite is for: people who went through the Speak intro, have had
/// KeyVox long enough that it would not feel like the same pitch again, and do not have Speak
/// set up.
nonisolated enum KeyVoxSpeakReinvitePolicy {
    static let minimumAppAge: TimeInterval = 28 * 24 * 60 * 60

    static func isInAudience(
        hasSeenIntro: Bool,
        isSharedModelInstalled: Bool,
        firstLaunchAt: Date?,
        now: Date
    ) -> Bool {
        guard hasSeenIntro, isSharedModelInstalled == false else { return false }
        guard let firstLaunchAt else { return false }
        return now.timeIntervalSince(firstLaunchAt) >= minimumAppAge
    }
}
