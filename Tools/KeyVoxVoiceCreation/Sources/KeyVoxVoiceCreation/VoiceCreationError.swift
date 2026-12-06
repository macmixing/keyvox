import Foundation

/// A failure the tool reports to the person running it, in words they can act on.
struct VoiceCreationError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
