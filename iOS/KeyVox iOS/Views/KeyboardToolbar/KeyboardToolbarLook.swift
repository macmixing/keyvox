import KeyVoxKeyboardThemes
import SwiftUI
import UIKit

/// The colors the KeyVox keyboard draws its toolbar in for a theme and a light or dark appearance,
/// for the app's pictures of the toolbar. Key colors come from the keyboard's own style
/// (`KeyboardStyle`) resolved for the theme and appearance, so a picture matches the keyboard.
struct KeyboardToolbarLook: Equatable {
    let theme: KeyboardThemeID
    let isDark: Bool

    private var traits: UITraitCollection {
        UITraitCollection { traits in
            traits.userInterfaceStyle = isDark ? .dark : .light
            traits.keyboardTheme = theme
        }
    }

    private func color(_ color: UIColor) -> Color {
        Color(uiColor: color.resolvedColor(with: traits))
    }

    /// Stands in for the backdrop the system draws behind the keyboard, which no app can read.
    var backdrop: Color {
        isDark
            ? Color(.sRGB, red: 0x23 / 255, green: 0x23 / 255, blue: 0x26 / 255, opacity: 1)
            : Color(.sRGB, red: 0xE6 / 255, green: 0xE7 / 255, blue: 0xEC / 255, opacity: 1)
    }

    var keyFill: Color { color(KeyboardStyle.keyTintColor(KeyboardStyle.keyFillColor)) }
    var keyBorder: Color { color(KeyboardStyle.keyBorderColor) }
    var keyLabel: Color { color(KeyboardStyle.keyLabelColor) }

    /// The color of a toolbar key that is on, used for everything the editor draws over the
    /// keyboard: every plus, rings, target outlines, glows, and pulses.
    var accent: Color { Color(uiColor: KeyboardStyle.activeForegroundColor(for: traits)) }
    /// Text on the accent.
    var onAccent: Color { isDark ? .black : .white }
    /// The keyboard's secondary label color, for an empty space's outline and the microphone's lock.
    var neutral: Color { color(KeyboardStyle.secondaryLabelColor) }

    var microphoneBackground: Color { color(KeyboardStyle.microphoneBackgroundColor) }
    var microphoneForeground: Color { color(KeyboardStyle.microphoneForegroundColor) }
    var microphoneRing: Color { color(UIColor.systemYellow.withAlphaComponent(0.6)) }
    /// The faint line inside the microphone's ring, which only a light keyboard draws.
    var microphoneInnerBorder: Color {
        isDark ? .clear : color(KeyboardStyle.keyBorderColor).opacity(0.42)
    }
}
