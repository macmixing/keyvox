import SwiftUI

struct ScratchHomeButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image("keyvox-scratch-mark")
                .resizable()
                .scaledToFit()
                .frame(width: 25, height: 25)
                .foregroundStyle(.white)
        }
        .accessibilityLabel(ScratchCopy.toolbarName)
    }
}
