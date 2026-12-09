import SwiftUI

struct ScratchCountStrip: View {
    let count: PageTextCount
    let theme: PageTheme
    let saveFailed: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { labels }
            VStack(spacing: 2) { labels }
        }
        .font(.appFont(13, variant: .light))
        .foregroundStyle(theme.textColor.opacity(0.75))
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: PageLayout.edgeFadeLength)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var labels: some View {
        if saveFailed {
            Text(ScratchCopy.saveError)
        }
        Text(ScratchCopy.words(count.words))
        Text(ScratchCopy.characters(count.characters))
    }
}
