import SwiftUI

/// The Speak card's top row: the title, then the controls at the trailing edge, which keep the
/// width they ask for. A title taller than the controls starts level with their top, and a
/// shorter one is centered beside them.
struct TTSCardHeaderLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }

        let controlsSize = subviews[1].sizeThatFits(.unspecified)
        let titleSize = subviews[0].sizeThatFits(titleProposal(rowWidth: proposal.width, controlsSize: controlsSize))
        return CGSize(
            width: proposal.width ?? titleSize.width + spacing + controlsSize.width,
            height: max(titleSize.height, controlsSize.height)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }

        let controlsSize = subviews[1].sizeThatFits(.unspecified)
        let titleProposal = titleProposal(rowWidth: bounds.width, controlsSize: controlsSize)
        let titleSize = subviews[0].sizeThatFits(titleProposal)

        subviews[0].place(
            at: CGPoint(
                x: bounds.minX,
                y: bounds.minY + max(0, (controlsSize.height - titleSize.height) / 2)
            ),
            anchor: .topLeading,
            proposal: titleProposal
        )
        subviews[1].place(
            at: CGPoint(x: bounds.maxX, y: bounds.minY),
            anchor: .topTrailing,
            proposal: .unspecified
        )
    }

    /// The title takes the width the controls and the spacing leave.
    private func titleProposal(rowWidth: CGFloat?, controlsSize: CGSize) -> ProposedViewSize {
        ProposedViewSize(
            width: rowWidth.map { max(0, $0 - spacing - controlsSize.width) },
            height: nil
        )
    }
}
