import Foundation

/// What the button gallery shows while its search field is empty, chosen with its chips: every
/// button, the new ones, or one group's.
enum KeyboardToolbarGalleryFilter: Hashable {
    case all
    case new
    case group(KeyboardToolbarButtonGroup)
}
