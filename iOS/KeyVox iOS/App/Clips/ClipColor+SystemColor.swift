import KeyVoxClips
import UIKit

/// The color each clip color is drawn in, wherever a clip shows. Shared by the KeyVox app and the
/// keyboard extension.
extension ClipColor {
    /// The matching iOS system color, which follows the light or dark appearance it is drawn in.
    nonisolated var systemColor: UIColor {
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
