import KeyVoxClips
import KeyVoxKeyboardThemes
import SwiftUI

/// The Clips drawer, opened from Scratch's toolbar: New Clip pinned at the top, under it Add Clips
/// to Your Keyboard while Clips is off the keyboard toolbar, then every clip
/// and Scratch under it (`ClipsDrawerGrid`), drawn and laid out as the keyboard's Clips drawer
/// draws them: the starred ones and Scratch first in the user's order, a divider, and the rest. A clip that is starred or
/// unstarred fades out of its group and into the other while the clips around it close and open
/// room, and starring or unstarring one taps lightly. A swipe on any clip shows Delete, which asks
/// before it deletes the clip. The drawer always wears the app's dark card look; its clips wear
/// the keyboard's.
struct ClipsDrawer: View {
    private static let padding: CGFloat = 12
    private static let groupSpacing: CGFloat = 10
    /// How much the drawer around a lifted clip fades while it is moved.
    private static let reorderingOpacity: Double = 0.4

    /// Watched here rather than handed in, because the drawer is hosted apart from Scratch and an
    /// animation around a change made there does not reach it.
    @ObservedObject var clipStore: ClipStore
    @ObservedObject var scratchStore: ScratchStore
    /// The clip the drawer scrolls to when it opens, such as one just added.
    let revealedClipID: UUID?
    /// The typeface chosen for pages, which the clips are set in, as on the keyboard.
    let font: PageFont
    let keyboardTheme: KeyboardThemeID
    let toolbarLayout: KeyboardToolbarLayout
    let onNewClip: () -> Void
    /// Opens the Toolbar screen to put Clips on the keyboard toolbar.
    let onAddToKeyboard: () -> Void
    let onOpen: (Clip) -> Void
    /// Closes the drawer, back to Scratch.
    let onOpenScratch: () -> Void

    @State private var isReordering = false
    @State private var pendingDelete: ClipDeleteConfirmation?
    @Environment(\.appHaptics) private var appHaptics
    @Environment(PagePanelCorners.self) private var corners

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

            if toolbarLayout.contains(.clips) == false {
                AddClipsToKeyboardButton(action: onAddToKeyboard)
                    .opacity(isReordering ? Self.reorderingOpacity : 1)
                    .padding(.horizontal, Self.padding)
            }

            grid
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

    private var grid: some View {
        ClipsDrawerGrid(
            starredClips: starredClips,
            unstarredClips: unstarredClips,
            scratchText: scratchStore.text,
            scratchPlace: clipStore.scratchPlace,
            font: font,
            keyboardTheme: keyboardTheme,
            toolbarLayout: toolbarLayout,
            revealedClipID: revealedClipID,
            horizontalInset: Self.padding,
            sectionSpacing: 2 * Self.groupSpacing + 1,
            onOpen: onOpen,
            onOpenScratch: onOpenScratch,
            onToggleStar: { clipID in
                appHaptics.light()
                if clipStore.starredOrder.isStarred(clipID) {
                    clipStore.unstar(clipID)
                } else {
                    clipStore.star(clipID)
                }
            },
            onDelete: { pendingDelete = ClipDeleteConfirmation(clipID: $0) },
            onMove: clipStore.moveStarredClip,
            onReorderStep: { appHaptics.selection() },
            onReorderingChange: { isReordering = $0 }
        )
        .padding(.bottom, Self.padding + corners.bottomContentInset)
    }
}
