import Foundation
import KeyVoxClips

/// The clip the clip editor opens with, and whether it is a blank new one.
struct ClipEditorItem: Identifiable {
    let clip: Clip
    let isNew: Bool

    var id: UUID { clip.id }
}
