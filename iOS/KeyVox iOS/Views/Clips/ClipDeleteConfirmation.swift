import Foundation

struct ClipDeleteConfirmation: DeletionConfirmationItem {
    /// The clip the confirmation deletes.
    let clipID: UUID

    var title: String { ClipsCopy.deleteTitle }

    var message: String { ClipsCopy.deleteMessage }

    var confirmTitle: String { DeletionConfirmationButtonTitle.delete }
}
