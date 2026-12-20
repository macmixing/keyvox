import SwiftUI

extension View {
    /// Leaves `length` of space under a sheet's bottom buttons where no home indicator space sits
    /// below them: in a sheet on iPad, and on an iPhone with a Home button. Other devices keep
    /// their layout.
    func appSheetBottomPadding(_ length: CGFloat) -> some View {
        padding(.bottom, AppDevice.isPad || AppHomeIndicatorPresence.hasHomeIndicator == false ? length : 0)
    }
}
