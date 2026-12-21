import CoreGraphics
import Foundation

/// How a clip is drawn as one row of a Clips drawer: its shape, the room beside it, its one line
/// of text, and how it looks while it is lifted to move. Shared by the KeyVox app's Clips drawer
/// and the keyboard extension's.
nonisolated enum ClipRowLook {
    /// The side of the square the clip's shape sits in.
    static let iconSide: CGFloat = 24
    /// The diameter of a color option in the editor and drawer.
    static let swatchSide: CGFloat = 22
    /// The drawing square shared by clip shapes and the Scratch mark.
    static let assetSide: CGFloat = 20
    /// The space between the shape and the text.
    static let iconTextSpacing: CGFloat = 10
    /// The size of the clip's line of text.
    static let textSize: CGFloat = 15
    /// How tall a clip is in the app's Clips surfaces; the keyboard's tiles are as tall as its keys.
    static let rowHeight: CGFloat = 44
    /// The side of the square a clip's star takes at its trailing edge in the app's Clips drawer.
    static let starSide: CGFloat = 44
    /// The size the star's symbol is drawn at.
    static let starSize: CGFloat = 17
    /// How long a finger rests on a starred clip before it lifts to move.
    static let liftDelay: TimeInterval = 0.35
    /// How much larger a lifted clip is drawn.
    static let liftScale: CGFloat = 1.03
    /// The shadow under a lifted clip.
    static let liftShadowOpacity: CGFloat = 0.4
    static let liftShadowRadius: CGFloat = 12
    static let liftShadowDrop: CGFloat = 10
}
