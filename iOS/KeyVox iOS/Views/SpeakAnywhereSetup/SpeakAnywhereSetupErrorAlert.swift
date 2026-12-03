import SwiftUI

extension View {
    /// Shows the alert for a Speak Anywhere shortcut step that could not be carried out.
    func speakAnywhereSetupErrorAlert(_ controller: SpeakAnywhereSetupController) -> some View {
        alert(
            SpeakAnywhereSetupCopy.errorAlertTitle,
            isPresented: Binding(
                get: { controller.errorMessage != nil },
                set: { isPresented in
                    if isPresented == false {
                        controller.errorMessage = nil
                    }
                }
            )
        ) {
            Button(SpeakAnywhereSetupCopy.errorAlertDismiss, role: .cancel) {
                controller.errorMessage = nil
            }
        } message: {
            Text(controller.errorMessage ?? "")
        }
    }
}
