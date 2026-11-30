import SwiftUI

/// An instruction shown inside the keyboard tour's text box.
struct OnboardingKeyboardTourGuidanceText: View {
    private enum Metrics {
        static let fontSize: CGFloat = 17
        static let lineSpacing: CGFloat = 1
    }

    let text: Text

    var body: some View {
        text
            .font(.appFont(Metrics.fontSize, variant: .light))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .lineSpacing(Metrics.lineSpacing)
            .lineLimit(2)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
    }
}
