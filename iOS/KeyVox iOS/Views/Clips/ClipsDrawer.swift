import KeyVoxClips
import SwiftUI

/// The Clips drawer, opened from Scratch's toolbar: New Clip pinned at the top, then every clip in
/// a list that scrolls under it, the starred ones first in the user's order, a divider, and the
/// rest. A clip that is starred or unstarred moves to its new place, and starring one taps lightly.
/// A swipe on any clip shows Delete, which asks before it deletes the clip. It always wears the
/// app's dark card look.
struct ClipsDrawer: View {
    private static let padding: CGFloat = 12
    private static let groupSpacing: CGFloat = 10
    /// How much the drawer around a lifted clip fades while it is moved.
    private static let reorderingOpacity: Double = 0.4

    let starredClips: [Clip]
    let unstarredClips: [Clip]
    /// The clip the drawer scrolls to when it opens, such as one just added.
    let revealedClipID: UUID?
    let onNewClip: () -> Void
    let onOpen: (Clip) -> Void
    let onStar: (Clip) -> Void
    let onUnstar: (Clip) -> Void
    let onDelete: (Clip) -> Void
    let onMoveStarred: (UUID, Int) -> Void

    @State private var isReordering = false
    @State private var pendingDelete: ClipDeleteConfirmation?
    /// Matches a clip's row in one list with its row in the other, so a clip moves between them.
    @Namespace private var rows
    @Environment(\.appHaptics) private var appHaptics

    var body: some View {
        VStack(spacing: Self.groupSpacing) {
            AppActionButton(
                title: ClipsCopy.newClip,
                systemImage: "plus",
                style: .primary,
                fillsWidth: true,
                action: onNewClip
            )
            .opacity(isReordering ? Self.reorderingOpacity : 1)
            .padding(.horizontal, Self.padding)

            if starredClips.isEmpty && unstarredClips.isEmpty {
                emptyLine
            } else {
                list
            }
        }
        .padding(.top, Self.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .background {
            AppTheme.screenBackground
                .overlay(AppTheme.cardFill)
        }
        .pageLookPanelEdge()
        .deletionConfirmation($pendingDelete) { confirmation in
            guard let clip = (starredClips + unstarredClips).first(where: { $0.id == confirmation.clipID }) else { return }
            onDelete(clip)
        }
    }

    private var emptyLine: some View {
        Text(ClipsCopy.emptyDrawer)
            .font(.appFont(15, variant: .light))
            .foregroundStyle(.white.opacity(0.6))
            .multilineTextAlignment(.center)
            .padding(.horizontal, Self.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, Self.padding)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            AppTintedScrollView(
                contentInsets: EdgeInsets(top: 0, leading: Self.padding, bottom: Self.padding, trailing: Self.padding),
                minimumHeight: 0,
                maximumHeight: .infinity,
                edgeFadeLength: PageLayout.edgeFadeLength
            ) {
                VStack(spacing: Self.groupSpacing) {
                    if !starredClips.isEmpty {
                        ClipsDrawerStarredList(
                            clips: starredClips,
                            rows: rows,
                            onOpen: onOpen,
                            onUnstar: onUnstar,
                            onDelete: { pendingDelete = ClipDeleteConfirmation(clipID: $0.id) },
                            onMove: onMoveStarred,
                            onReorderingChange: { isReordering = $0 }
                        )
                    }

                    if !starredClips.isEmpty && !unstarredClips.isEmpty {
                        Rectangle()
                            .fill(AppTheme.secondaryButtonFill)
                            .frame(height: 1)
                            .padding(.horizontal, 4)
                            .opacity(isReordering ? Self.reorderingOpacity : 1)
                    }

                    if !unstarredClips.isEmpty {
                        unstarredList
                            .opacity(isReordering ? Self.reorderingOpacity : 1)
                    }
                }
            }
            .onAppear {
                if let revealedClipID {
                    proxy.scrollTo(revealedClipID, anchor: .center)
                }
            }
        }
    }

    private var unstarredList: some View {
        VStack(spacing: ClipsDrawerStarredList.spacing) {
            ForEach(unstarredClips) { clip in
                ClipsDrawerRow(
                    clip: clip,
                    isStarred: false,
                    onOpen: { onOpen(clip) },
                    onToggleStar: {
                        appHaptics.light()
                        onStar(clip)
                    },
                    onDelete: { pendingDelete = ClipDeleteConfirmation(clipID: clip.id) }
                )
                .matchedGeometryEffect(id: clip.id, in: rows)
                .id(clip.id)
            }
        }
    }
}
