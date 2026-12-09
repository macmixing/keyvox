import SwiftUI

extension View {
    /// Lets a swipe to the left slide a clip in the Clips drawer aside to show Delete beside it,
    /// as a row in a list does. Letting go past half of Delete keeps it shown, and a tap on the
    /// clip then slides it back. VoiceOver offers Delete as an action. `isEnabled` is false while
    /// the clip is held up to be moved.
    func clipsDrawerSwipeToDelete(isEnabled: Bool, onDelete: @escaping () -> Void) -> some View {
        modifier(ClipsDrawerSwipeToDelete(isEnabled: isEnabled, onDelete: onDelete))
    }
}

private struct ClipsDrawerSwipeToDelete: ViewModifier {
    private static let deleteWidth: CGFloat = 74
    private static let gap: CGFloat = 6
    /// How far a swipe must move before it counts, so a tap or a scroll is not taken for one.
    private static let minimumSwipeDistance: CGFloat = 16

    let isEnabled: Bool
    let onDelete: () -> Void

    /// Where the clip rests: in place, or slid aside to show Delete.
    @State private var restingOffset: CGFloat = 0
    @State private var dragOffset: CGFloat = 0
    /// Whether the touch moving now is a sideways swipe, decided on its first move.
    @State private var isSwiping: Bool?

    private static var openOffset: CGFloat {
        -(deleteWidth + gap)
    }

    private var offset: CGFloat {
        min(0, max(Self.openOffset, restingOffset + dragOffset))
    }

    func body(content: Content) -> some View {
        ZStack(alignment: .trailing) {
            deleteButton

            content
                .overlay {
                    if restingOffset != 0 {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture(perform: close)
                    }
                }
                .offset(x: offset)
                .simultaneousGesture(swipe, including: isEnabled ? .all : .subviews)
        }
        .accessibilityAction(named: DeletionConfirmationButtonTitle.delete, onDelete)
    }

    /// Delete fills the room the clip leaves as it slides aside.
    private var deleteButton: some View {
        Button {
            close()
            onDelete()
        } label: {
            Image(systemName: "trash")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: Self.deleteWidth)
                .frame(maxHeight: .infinity)
        }
        .buttonStyle(.plain)
        .frame(width: max(0, -offset - Self.gap), alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: ClipsDrawerRow.cornerRadius)
                .fill(Color.red)
        )
        .clipShape(RoundedRectangle(cornerRadius: ClipsDrawerRow.cornerRadius))
        .accessibilityHidden(true)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: Self.minimumSwipeDistance)
            .onChanged { value in
                if isSwiping == nil {
                    isSwiping = abs(value.translation.width) > abs(value.translation.height)
                }
                guard isSwiping == true else { return }
                dragOffset = value.translation.width
            }
            .onEnded { value in
                let wasSwiping = isSwiping == true
                isSwiping = nil
                guard wasSwiping else { return }
                let end = restingOffset + value.translation.width
                withAnimation(.spring(duration: 0.3)) {
                    restingOffset = end < Self.openOffset / 2 ? Self.openOffset : 0
                    dragOffset = 0
                }
            }
    }

    private func close() {
        withAnimation(.spring(duration: 0.3)) {
            restingOffset = 0
        }
    }
}
