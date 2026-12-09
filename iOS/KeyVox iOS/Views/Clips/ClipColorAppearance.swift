import KeyVoxClips
import SwiftUI
import UIKit

extension ClipColor {
    /// The clip's system color (`systemColor`) in its dark appearance. Every Clips surface in the
    /// app is drawn on the app's dark card, so a clip's color always uses the dark value there.
    var darkColor: Color {
        Color(uiColor: systemColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)))
    }
}
