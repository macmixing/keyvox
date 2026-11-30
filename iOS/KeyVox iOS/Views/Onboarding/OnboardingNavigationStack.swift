import SwiftUI

/// The navigation stack for an onboarding screen. The onboarding flow slides screens in and out,
/// and a sliding navigation stack works out its side safe areas from where it sits on screen at
/// that moment, so on a display with a side safe area its content would re-wrap while it moves.
/// The content is laid out at the width the screen settles at instead, which stays the same for
/// the whole slide.
struct OnboardingNavigationStack<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        GeometryReader { geometry in
            NavigationStack {
                content
                    .frame(width: geometry.size.width)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .ignoresSafeArea(.container, edges: .horizontal)
            }
        }
    }
}
