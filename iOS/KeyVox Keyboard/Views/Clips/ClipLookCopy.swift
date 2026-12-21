import Foundation
import KeyVoxClips

/// Names shared by the clip editor and both drawer filters.
nonisolated enum ClipLookCopy {
    static func name(of shape: ClipShape) -> String {
        switch shape {
        case .circle:
            return String(localized: "Circle", comment: "VoiceOver name of the circle shape a clip can have in KeyVox Clips.")
        case .square:
            return String(localized: "Square", comment: "VoiceOver name of the square shape a clip can have in KeyVox Clips.")
        case .triangle:
            return String(localized: "Triangle", comment: "VoiceOver name of the triangle shape a clip can have in KeyVox Clips.")
        case .diamond:
            return String(localized: "Diamond", comment: "VoiceOver name of the diamond shape a clip can have in KeyVox Clips.")
        case .musicNote:
            return String(localized: "Music Note", comment: "VoiceOver name of the music note shape a clip can have in KeyVox Clips.")
        case .heart:
            return String(localized: "Heart", comment: "VoiceOver name of the heart shape a clip can have in KeyVox Clips.")
        case .moon:
            return String(localized: "Moon", comment: "VoiceOver name of the crescent moon shape a clip can have in KeyVox Clips.")
        case .bolt:
            return String(localized: "Bolt", comment: "VoiceOver name of the lightning bolt shape a clip can have in KeyVox Clips.")
        case .crown:
            return String(localized: "Crown", comment: "VoiceOver name of the crown shape a clip can have in KeyVox Clips.")
        case .ghost:
            return String(localized: "Ghost", comment: "VoiceOver name of the ghost shape a clip can have in KeyVox Clips.")
        case .flame:
            return String(localized: "Flame", comment: "VoiceOver name of the flame shape a clip can have in KeyVox Clips.")
        case .cloud:
            return String(localized: "Cloud", comment: "VoiceOver name of the cloud shape a clip can have in KeyVox Clips.")
        }
    }

    static func name(of color: ClipColor) -> String {
        switch color {
        case .red:
            return String(localized: "Red", comment: "VoiceOver name of the red color a clip can have in KeyVox Clips.")
        case .orange:
            return String(localized: "Orange", comment: "VoiceOver name of the orange color a clip can have in KeyVox Clips.")
        case .brown:
            return String(localized: "Brown", comment: "VoiceOver name of the brown color a clip can have in KeyVox Clips.")
        case .green:
            return String(localized: "Green", comment: "VoiceOver name of the green color a clip can have in KeyVox Clips.")
        case .mint:
            return String(localized: "Mint", comment: "VoiceOver name of the mint green color a clip can have in KeyVox Clips.")
        case .cyan:
            return String(localized: "Cyan", comment: "VoiceOver name of the cyan color a clip can have in KeyVox Clips.")
        case .blue:
            return String(localized: "Blue", comment: "VoiceOver name of the blue color a clip can have in KeyVox Clips.")
        case .purple:
            return String(localized: "Purple", comment: "VoiceOver name of the purple color a clip can have in KeyVox Clips.")
        }
    }
}
