import SwiftUI

extension View {
    /// Counts this view as a Speak Anywhere setup on screen for as long as it shows.
    func showsSpeakAnywhereSetup(_ isSetup: Bool = true) -> some View {
        modifier(SpeakAnywhereSetupPresenceModifier(isSetup: isSetup))
    }
}

private struct SpeakAnywhereSetupPresenceModifier: ViewModifier {
    let isSetup: Bool

    @EnvironmentObject private var presence: SpeakAnywhereSetupPresence
    @State private var isCounted = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard isSetup, isCounted == false else { return }
                isCounted = true
                presence.setupDidAppear()
            }
            .onDisappear {
                guard isCounted else { return }
                isCounted = false
                presence.setupDidDisappear()
            }
    }
}
