import SwiftUI

extension View {
    /// Speak's large page titles grow with the person's text size only up to an accessibility
    /// size where each title word still fits a phone's width on its own line, so a word never
    /// breaks across lines. Other text keeps growing with the setting.
    func keyVoxSpeakPageTitleTextSize() -> some View {
        dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}
