import SwiftUI

extension View {
    /// Vibes' large page titles stop growing at the largest standard text size, where the
    /// longest translated title word still fits a phone's width on its own line, so a word never
    /// breaks across lines. Other text keeps growing with the setting.
    func keyVoxVibesPageTitleTextSize() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
