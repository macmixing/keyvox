import Foundation
import KeyVoxClips

/// The wording of the Clips drawer, the clip editor, and Scratch's Add button.
enum ClipsCopy {
    static var drawerButton: String {
        String(localized: "Clips", comment: "VoiceOver label for the KeyVox Scratch toolbar button that opens the KeyVox Clips drawer. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var newClip: String {
        String(localized: "New Clip", comment: "Button at the top of the KeyVox Clips drawer that opens a blank clip to write. A clip is one saved piece of text in KeyVox Clips. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var emptyDrawer: String {
        String(localized: "Scratch it. Clip it. Use it.", comment: "Shown in the KeyVox Clips drawer when there are no clips yet: a short slogan for writing in KeyVox Scratch, saving the text as a clip, and using it. Scratch, Clip, and Clips are KeyVox brand names and stay in English.")
    }

    static var addClip: String {
        String(localized: "Add to Clips", comment: "VoiceOver label for the button on the KeyVox Scratch page that saves the page's text as a new clip in KeyVox Clips. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var star: String {
        String(localized: "Star", comment: "VoiceOver label for the button in the KeyVox Clips drawer that stars a clip, which puts it with the starred clips at the top.")
    }

    static var unstar: String {
        String(localized: "Unstar", comment: "VoiceOver label for the button in the KeyVox Clips drawer that removes the star from a starred clip.")
    }

    static var clipText: String {
        String(localized: "Clip Text", comment: "VoiceOver name of the text editor in the KeyVox Clips clip editor. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var deleteClip: String {
        String(localized: "Delete Clip", comment: "VoiceOver label for the toolbar button in the KeyVox Clips clip editor that deletes the clip. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var save: String {
        String(localized: "Save", comment: "Button that saves: the changes to an entry in the Dictionary word sheet, and a new clip in the KeyVox Clips new clip sheet.")
    }

    static var deleteTitle: String {
        String(localized: "Delete Clip?", comment: "Title of the confirmation shown before deleting a clip from KeyVox Clips. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var deleteMessage: String {
        String(localized: "This will delete the clip and its text.", comment: "Message in the confirmation shown before deleting a clip from KeyVox Clips. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
    }

    static var shape: String {
        String(localized: "Shape", comment: "VoiceOver label for the row of shapes in the KeyVox Clips clip editor that picks the clip's shape.")
    }

    static var color: String {
        String(localized: "Color", comment: "VoiceOver label for the row of colors in the KeyVox Clips clip editor that picks the clip's color.")
    }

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
        case .hexagon:
            return String(localized: "Hexagon", comment: "VoiceOver name of the hexagon shape a clip can have in KeyVox Clips.")
        case .heart:
            return String(localized: "Heart", comment: "VoiceOver name of the heart shape a clip can have in KeyVox Clips.")
        case .moon:
            return String(localized: "Moon", comment: "VoiceOver name of the crescent moon shape a clip can have in KeyVox Clips.")
        case .bolt:
            return String(localized: "Bolt", comment: "VoiceOver name of the lightning bolt shape a clip can have in KeyVox Clips.")
        case .drop:
            return String(localized: "Drop", comment: "VoiceOver name of the water drop shape a clip can have in KeyVox Clips.")
        case .leaf:
            return String(localized: "Leaf", comment: "VoiceOver name of the leaf shape a clip can have in KeyVox Clips.")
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
