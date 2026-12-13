import KeyVoxClips
import SwiftUI

/// The Clips drawer, opened from Scratch's toolbar: New Clip pinned at the top, then every clip in
/// a list that scrolls under it, the starred ones first in the user's order, a divider, and the
/// rest. A clip that is starred or unstarred fades out of its group and into the other while the
/// clips around it close and open room, and starring or unstarring one taps lightly.
/// A swipe on any clip shows Delete, which asks before it deletes the clip; one clip shows Delete
/// at a time, so a swipe on another slides the first back. It always wears the app's dark card
/// look.
struct ClipsDrawer: View {
    private static let padding: CGFloat = 12
    private static let groupSpacing: CGFloat = 10
    /// How much the drawer around a lifted clip fades while it is moved.
    private static let reorderingOpacity: Double = 0.4
    private static let starAnimation = Animation.easeInOut(duration: 0.2)

    /// Watched here rather than handed in, because the drawer is hosted apart from Scratch and an
    /// animation around a change made there does not reach it.
    @ObservedObject var clipStore: ClipStore
    /// The clip the drawer scrolls to when it opens, such as one just added.
    let revealedClipID: UUID?
    let onNewClip: () -> Void
    let onOpen: (Clip) -> Void

    @State private var isReordering = false
    @State private var pendingDelete: ClipDeleteConfirmation?
    /// The clip slid aside to show Delete.
    @State private var deleteShownClipID: UUID?
    @Environment(\.appHaptics) private var appHaptics

    private var starredClips: [Clip] {
        clipStore.starredClips
    }

    private var unstarredClips: [Clip] {
        clipStore.unstarredClips
    }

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
            withAnimation {
                clipStore.delete(confirmation.clipID)
            }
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
                            showsDelete: showsDelete,
                            onOpen: onOpen,
                            onUnstar: { clip in
                                appHaptics.light()
                                withAnimation(Self.starAnimation) {
                                    clipStore.unstar(clip.id)
                                }
                            },
                            onDelete: { pendingDelete = ClipDeleteConfirmation(clipID: $0.id) },
                            onMove: clipStore.moveStarredClip,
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

    /// Whether `clipID` is slid aside to show Delete; showing it on one clip slides any other back.
    private func showsDelete(_ clipID: UUID) -> Binding<Bool> {
        Binding(
            get: { deleteShownClipID == clipID },
            set: { shows in
                if shows {
                    deleteShownClipID = clipID
                } else if deleteShownClipID == clipID {
                    deleteShownClipID = nil
                }
            }
        )
    }

    private var unstarredList: some View {
        VStack(spacing: ClipsDrawerStarredList.spacing) {
            ForEach(unstarredClips) { clip in
                ClipsDrawerRow(
                    clip: clip,
                    isStarred: false,
                    showsDelete: showsDelete(clip.id),
                    onOpen: { onOpen(clip) },
                    onToggleStar: {
                        appHaptics.light()
                        withAnimation(Self.starAnimation) {
                            clipStore.star(clip.id)
                        }
                    },
                    onDelete: { pendingDelete = ClipDeleteConfirmation(clipID: clip.id) }
                )
                .id(clip.id)
            }
        }
    }
}
