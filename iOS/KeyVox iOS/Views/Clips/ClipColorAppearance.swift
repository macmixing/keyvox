import KeyVoxClips
import SwiftUI
import UIKit

extension ClipColor {
    /// The matching iOS system color in its dark appearance. Every Clips surface is drawn on the
    /// app's dark card, so a clip's color always uses the dark value.
    var darkColor: Color {
        Color(uiColor: systemColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)))
    }

    private var systemColor: UIColor {
        switch self {
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .brown: return .systemBrown
        case .green: return .systemGreen
        case .mint: return .systemMint
        case .cyan: return .systemCyan
        case .blue: return .systemBlue
        case .purple: return .systemPurple
        }
    }
}
