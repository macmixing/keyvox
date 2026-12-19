import Combine
import Foundation

/// The three things this device remembers about guiding someone through Scratch and Clips: that
/// the introduction is done with, that Add on the Scratch page has saved a page as a clip, and
/// that the clip saved card has shown. Each is set once and never cleared, and none is synced.
/// Everything else the guidance shows follows what is true at the moment.
@MainActor
final class ScratchClipsGuidanceStore: ObservableObject {
    /// The introduction was closed on purpose, or Scratch was opened.
    @Published private(set) var hasCompletedDiscovery: Bool
    /// Add on the Scratch page has saved the page as a clip.
    @Published private(set) var hasSavedPageAsClip: Bool
    @Published private(set) var hasShownClipSavedCard: Bool

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        hasCompletedDiscovery = defaults.bool(forKey: UserDefaultsKeys.App.hasCompletedScratchClipsDiscovery)
        hasSavedPageAsClip = defaults.bool(forKey: UserDefaultsKeys.App.hasSavedScratchPageAsClip)
        hasShownClipSavedCard = defaults.bool(forKey: UserDefaultsKeys.App.hasShownClipSavedCard)
    }

    func completeDiscovery() {
        guard hasCompletedDiscovery == false else { return }
        defaults.set(true, forKey: UserDefaultsKeys.App.hasCompletedScratchClipsDiscovery)
        hasCompletedDiscovery = true
    }

    func recordPageSavedAsClip() {
        guard hasSavedPageAsClip == false else { return }
        defaults.set(true, forKey: UserDefaultsKeys.App.hasSavedScratchPageAsClip)
        hasSavedPageAsClip = true
    }

    func recordClipSavedCardShown() {
        guard hasShownClipSavedCard == false else { return }
        defaults.set(true, forKey: UserDefaultsKeys.App.hasShownClipSavedCard)
        hasShownClipSavedCard = true
    }
}
