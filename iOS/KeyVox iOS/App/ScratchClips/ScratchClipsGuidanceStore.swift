import Combine
import Foundation

/// The four things this device remembers about guiding someone through Scratch and Clips: that
/// the introduction is done with, that Add on the Scratch page has saved a page as a clip, that
/// the clip saved card has shown, and that the card was closed while it offered to put Clips on
/// the keyboard toolbar. Each is set once and never cleared, and none is synced. Everything else
/// the guidance shows follows what is true at the moment.
@MainActor
final class ScratchClipsGuidanceStore: ObservableObject {
    /// The introduction was closed on purpose, or Scratch was opened.
    @Published private(set) var hasCompletedDiscovery: Bool
    /// Add on the Scratch page has saved the page as a clip.
    @Published private(set) var hasSavedPageAsClip: Bool
    @Published private(set) var hasShownClipSavedCard: Bool
    /// Close was tapped on a clip saved card that offered to put Clips on the keyboard toolbar.
    @Published private(set) var hasClosedClipSavedSetupCard: Bool

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        hasCompletedDiscovery = defaults.bool(forKey: UserDefaultsKeys.App.hasCompletedScratchClipsDiscovery)
        hasSavedPageAsClip = defaults.bool(forKey: UserDefaultsKeys.App.hasSavedScratchPageAsClip)
        hasShownClipSavedCard = defaults.bool(forKey: UserDefaultsKeys.App.hasShownClipSavedCard)
        hasClosedClipSavedSetupCard = defaults.bool(forKey: UserDefaultsKeys.App.hasClosedClipSavedSetupCard)
    }

    /// Whether a new clip that was just kept shows the clip saved card. While Clips is off the
    /// keyboard toolbar the card offers to add it after every new clip, until Close is tapped on
    /// one. While Clips is on the toolbar the card shows only if it never has.
    func showsClipSavedCard(offeringToolbarSetup: Bool) -> Bool {
        offeringToolbarSetup ? hasClosedClipSavedSetupCard == false : hasShownClipSavedCard == false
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

    func recordClipSavedSetupCardClosed() {
        guard hasClosedClipSavedSetupCard == false else { return }
        defaults.set(true, forKey: UserDefaultsKeys.App.hasClosedClipSavedSetupCard)
        hasClosedClipSavedSetupCard = true
    }
}
