import Foundation

protocol DeletionConfirmationItem: Equatable {
    var title: String { get }
    var message: String { get }
    var confirmTitle: String { get }
}

enum DeletionConfirmationButtonTitle {
    static var delete: String {
        return String(localized: "Delete", comment: "Destructive button in a confirmation that deletes a downloaded model or voice, or a clip in KeyVox Clips.")
    }

    static var reset: String {
        return String(localized: "Reset", comment: "Destructive button in the confirmation that clears the keyboard's learned words, and in the one that resets the keyboard toolbar.")
    }
}
