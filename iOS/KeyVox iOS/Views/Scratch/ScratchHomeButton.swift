import SwiftUI

struct ScratchHomeButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(ScratchCopy.toolbarName)
            } icon: {
                HomeToolbarIcon.scratch
            }
        }
    }
}
