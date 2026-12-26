import SwiftUI

struct KeyVoxVibesIntroSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var keyVoxVibesIntroController: KeyVoxVibesIntroController
    @EnvironmentObject private var keyVoxVibesSheetController: KeyVoxVibesSheetController

    var body: some View {
        KeyVoxVibesSheetView(
            mode: .intro(
                presentation: keyVoxVibesIntroController.introPresentation,
                onTryNow: startUsingVibes,
                onDismiss: dismissIntro
            )
        )
    }

    private func startUsingVibes() {
        keyVoxVibesIntroController.dismiss()
        keyVoxVibesSheetController.startUsingVibes()
        dismiss()
    }

    private func dismissIntro() {
        keyVoxVibesIntroController.dismiss()
        dismiss()
    }
}
