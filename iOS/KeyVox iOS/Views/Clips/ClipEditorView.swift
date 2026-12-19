import KeyVoxClips
import SwiftUI

/// Edits one clip, layered over Scratch: its shape and color above its plain text, with Delete on
/// the leading side of the toolbar and Close on the trailing side, which turns into Save once
/// there is something to keep: an edit to a clip, or text in a new one. A blank new clip shows no
/// Close, since its Delete already closes the editor. Typing is saved once it
/// pauses and a shape or color as it is picked, and what is left unsaved is saved when the editor
/// goes away; a blank new clip is not kept, and a new clip that is kept is reported as the editor
/// goes away. The editor opens with the keyboard
/// up. The editor owns its Delete confirmation. It wears the page's
/// own look: its page and text colors, typeface, text size, and line spacing.
struct ClipEditorView: View {
    private let isNew: Bool
    private let originalClip: Clip
    private let onClose: () -> Void
    /// Called as the editor goes away with the new clip it made, when that clip is stored.
    private let onKeepNewClip: (Clip) -> Void

    @EnvironmentObject private var store: ClipStore
    @EnvironmentObject private var lookStore: PageLookStore
    @State private var clip: Clip
    @State private var pendingDelete: ClipDeleteConfirmation?

    init(item: ClipEditorItem, onClose: @escaping () -> Void, onKeepNewClip: @escaping (Clip) -> Void = { _ in }) {
        isNew = item.isNew
        originalClip = item.clip
        self.onClose = onClose
        self.onKeepNewClip = onKeepNewClip
        _clip = State(initialValue: item.clip)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    ClipLookPickers(clip: $clip, theme: lookStore.theme)

                    PageTextEditor(
                        text: $clip.text,
                        look: look,
                        accessibilityLabel: ClipsCopy.clipText,
                        bottomInset: PageLayout.edgeFadeLength,
                        focusesOnOpen: true
                    )
                }
                .frame(maxWidth: PageLayout.columnWidth(for: lookStore.textSize))
                .padding(.horizontal, PageLayout.pageMargin(forPageWidth: geometry.size.width))
                .frame(maxWidth: .infinity)
            }
            .background(lookStore.theme.pageColor.ignoresSafeArea())
            .background {
                PageToolbarIconTintMarker()
            }
            .toolbar {
                PageToolbarItem(placement: .topBarLeading) {
                    PageToolbarButton(systemImage: "trash", accessibilityLabel: ClipsCopy.deleteClip) {
                        // A blank new clip is never kept, so Delete closes the editor at once,
                        // with no confirmation.
                        if isNew, clip.text.isEmpty {
                            onClose()
                        } else {
                            pendingDelete = ClipDeleteConfirmation(clipID: clip.id)
                        }
                    }
                }

                // The editor closes with a save disk once it has something to keep, which says the
                // clip is kept, and with an X until then; a blank new clip closes with Delete alone.
                if hasChangesToKeep || !isNew {
                    PageToolbarItem(placement: .topBarTrailing) {
                        if hasChangesToKeep {
                            PageToolbarButton(
                                assetImage: "keyvox-save-disk",
                                accessibilityLabel: ClipsCopy.save,
                                action: onClose
                            )
                        } else {
                            PageToolbarButton(
                                systemImage: "xmark",
                                weight: .semibold,
                                accessibilityLabel: PageCopy.close,
                                action: onClose
                            )
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .environment(\.pageToolbarTint, lookStore.theme.textColor)
        }
        .deletionConfirmation($pendingDelete) { _ in
            store.delete(clip.id)
            onClose()
        }
        .tint(.yellow)
        .environment(\.colorScheme, .dark)
        .presentationBackground(lookStore.theme.pageColor)
        .onChange(of: clip) { oldClip, clip in
            if oldClip.text != clip.text {
                store.edit(clip)
            } else {
                store.save(clip)
            }
        }
        .onDisappear {
            // A new clip is saved once it has text, so one emptied again is removed on the way out;
            // any other clip's typing not yet saved is saved.
            if isNew, clip.text.isEmpty {
                store.delete(clip.id)
            } else {
                store.savePendingEdits()
                if isNew, store.hasSaved(clip.id) {
                    onKeepNewClip(clip)
                }
            }
        }
    }

    /// Whether closing keeps something: text in a new clip, or any edit to a clip.
    private var hasChangesToKeep: Bool {
        isNew ? !clip.text.isEmpty : clip != originalClip
    }

    private var look: PageTextEditor.Look {
        .init(
            textSize: lookStore.textSize,
            theme: lookStore.theme,
            font: lookStore.font,
            lineSpacing: lookStore.lineSpacing
        )
    }
}
