struct KeyboardToolbarResetConfirmation: DeletionConfirmationItem {
    var title: String { KeyboardToolbarCopy.resetConfirmationTitle }
    var message: String { KeyboardToolbarCopy.resetConfirmationMessage }
    var confirmTitle: String { DeletionConfirmationButtonTitle.reset }
}
