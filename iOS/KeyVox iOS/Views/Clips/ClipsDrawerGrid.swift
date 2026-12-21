import KeyVoxClips
import KeyVoxKeyboardThemes
import SwiftUI
import UIKit

/// The clips in the app's Clips drawer, drawn, laid out, and moved by the keyboard's own Clips
/// drawer (`KeyboardClipsDrawerView`), so each clip sits, looks, and behaves as it does on the
/// keyboard, in the keyboard theme the user chose and the light or dark look of its color scheme,
/// which the page's editor gives the keyboard too (`PageTextEditor`): the starred clips and Scratch
/// in the user's order, the first on a row of its own, which a long press and a drag reorder; a
/// line; then the rest. Each clip shows its star; a tap opens the clip, and a swipe shows Delete.
/// Scratch has neither; a tap on it goes back to Scratch.
struct ClipsDrawerGrid: UIViewRepresentable {
    final class Coordinator {
        /// Whether the clips were shown once, after which a change to them is animated.
        var hasShown = false
    }

    let starredClips: [Clip]
    let unstarredClips: [Clip]
    let scratchText: String
    /// Where Scratch sits among the starred clips (`ClipStore.scratchPlace`).
    let scratchPlace: Int
    let font: PageFont
    let keyboardTheme: KeyboardThemeID
    let toolbarLayout: KeyboardToolbarLayout
    /// The clip the drawer scrolls to when it opens.
    let revealedClipID: UUID?
    /// The room between the drawer's sides and the clips.
    let horizontalInset: CGFloat
    /// The room between the starred clips and the rest, where the line sits.
    let sectionSpacing: CGFloat
    let onOpen: (Clip) -> Void
    let onOpenScratch: () -> Void
    let onToggleStar: (UUID) -> Void
    let onDelete: (UUID) -> Void
    let onMove: (UUID, Int) -> Void
    let onReorderStep: () -> Void
    let onReorderingChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> KeyboardClipsDrawerView {
        let view = KeyboardClipsDrawerView()
        view.tileHeight = ClipRowLook.rowHeight
        view.tileBackdropColor = KeyboardStyle.appBackdropStandInColor
        view.dividerColor = UIColor(AppTheme.secondaryButtonStroke)
        view.starActionTitles = (star: ClipsCopy.star, unstar: ClipsCopy.unstar)
        return view
    }

    func updateUIView(_ view: KeyboardClipsDrawerView, context: Context) {
        view.toolbarLayout = toolbarLayout
        view.horizontalInset = horizontalInset
        view.sectionSpacing = sectionSpacing
        view.overrideUserInterfaceStyle = context.environment.colorScheme == .dark ? .dark : .light
        view.traitOverrides.keyboardTheme = keyboardTheme
        let clips = starredClips + unstarredClips
        view.onTap = { [onOpen, onOpenScratch] model in
            guard let clipID = model.clipID else { return onOpenScratch() }
            clips.first { $0.id == clipID }.map(onOpen)
        }
        view.emptyText = clips.isEmpty ? ClipsCopy.emptyDrawer : nil
        view.onToggleStar = onToggleStar
        view.onMove = onMove
        view.onReorderStep = onReorderStep
        view.onReorderingChange = onReorderingChange
        view.swipeAction = KeyboardClipsDrawerView.SwipeAction(
            title: DeletionConfirmationButtonTitle.delete,
            systemImage: "trash",
            color: .systemRed,
            onAction: onDelete
        )

        let hasShown = context.coordinator.hasShown
        view.show(content, font: font, animated: hasShown)
        guard hasShown == false else { return }
        context.coordinator.hasShown = true
        if let revealedClipID {
            // Once the drawer has its size.
            DispatchQueue.main.async { [weak view] in
                view?.reveal(revealedClipID)
            }
        }
    }

    private var content: KeyboardClipsDrawerView.Content {
        var starredTiles = starredClips.map { Self.tile(for: $0, isStarred: true) }
        starredTiles.insert(.scratch(name: ClipsCopy.scratch, text: scratchText), at: scratchPlace)
        return KeyboardClipsDrawerView.Content(sections: [
            .init(tiles: starredTiles, leadsFullWidth: true, isReorderable: true),
            .init(tiles: unstarredClips.map { Self.tile(for: $0, isStarred: false) }, leadsFullWidth: false, isReorderable: false),
        ])
    }

    private static func tile(for clip: Clip, isStarred: Bool) -> KeyboardClipsDrawerTileView.Model {
        KeyboardClipsDrawerTileView.Model(
            clipID: clip.id,
            icon: .clip(ClipLook(shape: clip.shape, color: clip.color)),
            name: nil,
            text: clip.text,
            isStarred: isStarred
        )
    }
}
