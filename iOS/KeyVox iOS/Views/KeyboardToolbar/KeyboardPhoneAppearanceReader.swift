import SwiftUI
import UIKit

extension View {
    /// Keeps `isDark` in step with the phone's own light or dark appearance, which the keyboard
    /// follows. The app's screens are always dark, so their own color scheme never says; the
    /// screen's does. It is read when the view appears and whenever the app becomes active again,
    /// which every way of changing the appearance leads to.
    func readsPhoneAppearance(isDark: Binding<Bool>) -> some View {
        modifier(KeyboardPhoneAppearanceReader(isDark: isDark))
    }
}

private struct KeyboardPhoneAppearanceReader: ViewModifier {
    @Binding var isDark: Bool

    func body(content: Content) -> some View {
        content
            .onAppear(perform: read)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                read()
            }
    }

    private func read() {
        let isPhoneDark = UIScreen.main.traitCollection.userInterfaceStyle == .dark
        if isDark != isPhoneDark {
            isDark = isPhoneDark
        }
    }
}
