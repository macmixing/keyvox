import Combine
import Foundation

/// Whether a Speak Anywhere setup is on screen: the steps opened from Speak settings, or a Speak
/// sheet that includes them. While one is, a run of the Speak Anywhere action leaves the person
/// where they are instead of taking them to Home.
@MainActor
final class SpeakAnywhereSetupPresence: ObservableObject {
    private var showingCount = 0

    var isShowing: Bool {
        showingCount > 0
    }

    func setupDidAppear() {
        showingCount += 1
    }

    func setupDidDisappear() {
        showingCount = max(0, showingCount - 1)
    }
}
