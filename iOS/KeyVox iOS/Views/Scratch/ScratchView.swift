import KeyVoxClips
import SwiftUI

struct ScratchView: View {
    /// The Clips mark's square, in which the mark looks as large as Close's symbol.
    private static let clipsMarkSide: CGFloat = 27

    let onClose: () -> Void

    @EnvironmentObject private var lookStore: PageLookStore
    @EnvironmentObject private var store: ScratchStore
    @EnvironmentObject private var clipStore: ClipStore
    @EnvironmentObject private var settingsStore: AppSettingsStore
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var keyboardObserver = KeyboardObserver()
    @State private var isLookPanelPresented = false
    @State private var isClipsDrawerPresented = false
    /// The clip the drawer scrolls to when it opens.
    @State private var revealedClipID: UUID?
    /// The clip to open in the editor once the drawer has closed.
    @State private var pendingEditorItem: ClipEditorItem?
    @State private var editorItem: ClipEditorItem?
    @State private var pendingClear: ScratchClearConfirmation?
    /// The clip Add is making from the page's text, while its shape and color pickers are open.
    @State private var newClip: Clip?

    @ToolbarContentBuilder
    private var clearToolbarItems: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            Spacer()

            PageToolbarButton(
                systemImage: "trash",
                isEnabled: !store.text.isEmpty,
                accessibilityLabel: ScratchCopy.clear
            ) {
                pendingClear = ScratchClearConfirmation()
            }
            .environment(\.pageToolbarTint, lookStore.theme.textColor)
        }
    }

    var body: some View {
        NavigationStack {
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(lookStore.theme.pageColor.ignoresSafeArea())
                .pageToolbar(
                    tint: lookStore.theme.textColor,
                    isLookPanelPresented: $isLookPanelPresented,
                    isDrawerPresented: $isClipsDrawerPresented,
                    // The Clips drawer button, after Add.
                    drawerItemIndex: 1,
                    onDrawerDismissed: openPendingEditor,
                    showsButtons: newClip == nil,
                    onClose: {
                        store.savePendingEdits()
                        clipStore.savePendingEdits()
                        onClose()
                    }
                ) {
                    PageToolbarButton(
                        systemImage: "plus",
                        isEnabled: !store.text.isEmpty,
                        accessibilityLabel: ClipsCopy.addClip,
                        action: startNewClip
                    )

                    PageToolbarButton(
                        assetImage: "keyvox-clips-mark",
                        side: Self.clipsMarkSide,
                        isHighlighted: isClipsDrawerPresented,
                        accessibilityLabel: ClipsCopy.drawerButton
                    ) {
                        revealedClipID = nil
                        isClipsDrawerPresented = true
                    }
                } lookPanel: {
                    PageLookPanel(
                        textSize: $lookStore.textSize,
                        theme: $lookStore.theme,
                        font: $lookStore.font,
                        lineSpacing: $lookStore.lineSpacing
                    )
                } drawer: {
                    ClipsDrawer(
                        clipStore: clipStore,
                        scratchStore: store,
                        revealedClipID: revealedClipID,
                        font: lookStore.font,
                        keyboardTheme: settingsStore.keyboardTheme,
                        toolbarLayout: settingsStore.keyboardToolbarLayout,
                        onNewClip: { openEditor(ClipEditorItem(clip: clipStore.draft(), isNew: true)) },
                        onOpen: { openEditor(ClipEditorItem(clip: $0, isNew: false)) },
                        onOpenScratch: { isClipsDrawerPresented = false }
                    )
                }
                .toolbar {
                    if newClip != nil {
                        // While Add is open, the toolbar holds the clip editor's Delete and Save.
                        PageToolbarItem(placement: .topBarLeading) {
                            PageToolbarButton(
                                systemImage: "trash",
                                accessibilityLabel: ClipsCopy.deleteClip,
                                action: discardNewClip
                            )
                            .environment(\.pageToolbarTint, lookStore.theme.textColor)
                        }

                        PageToolbarItem(placement: .topBarTrailing) {
                            PageToolbarButton(
                                assetImage: "keyvox-save-disk",
                                accessibilityLabel: ClipsCopy.save,
                                action: saveNewClip
                            )
                            .environment(\.pageToolbarTint, lookStore.theme.textColor)
                        }
                    } else {
                        // Clear sits in the trailing corner of the bottom toolbar, which is hidden
                        // while the keyboard is up. Like the page's top buttons, it keeps its own
                        // plain look instead of the system's shared background.
                        if #available(iOS 26.0, *) {
                            clearToolbarItems
                                .sharedBackgroundVisibility(.hidden)
                        } else {
                            clearToolbarItems
                        }
                    }
                }
                .toolbar(keyboardObserver.isKeyboardVisible || newClip != nil ? .hidden : .visible, for: .bottomBar)
        }
        .sheet(item: $editorItem) { item in
            ClipEditorView(item: item) { editorItem = nil }
        }
        .deletionConfirmation($pendingClear) { _ in store.setText("") }
        .tint(.yellow)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(lookStore.theme.isLight ? .light : .dark)
        .task {
            store.load()
            clipStore.load()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.load()
                clipStore.load()
            } else {
                store.savePendingEdits()
                clipStore.savePendingEdits()
            }
        }
    }

    /// Opens the shape and color pickers for a new clip made from the page's text.
    private func startNewClip() {
        withAnimation {
            newClip = clipStore.draft()
        }
    }

    /// Saves the page's text exactly as written as the new clip, in its chosen shape and color,
    /// leaves the page blank once the clip is kept, and closes the pickers.
    private func saveNewClip() {
        if var clip = newClip {
            clip.text = store.text
            if clipStore.save(clip) {
                store.setText("")
            }
        }
        withAnimation {
            newClip = nil
        }
    }

    /// Closes the pickers without making a clip, leaving the page as it was.
    private func discardNewClip() {
        withAnimation {
            newClip = nil
        }
    }

    /// Closes the drawer and opens the editor once it has gone.
    private func openEditor(_ item: ClipEditorItem) {
        pendingEditorItem = item
        isClipsDrawerPresented = false
    }

    private func openPendingEditor() {
        editorItem = pendingEditorItem
        pendingEditorItem = nil
    }

    @ViewBuilder
    private var page: some View {
        if store.isLoaded {
            ScratchPage(
                text: Binding(get: { store.text }, set: { store.editText($0) }),
                newClip: $newClip,
                look: .init(
                    textSize: lookStore.textSize,
                    theme: lookStore.theme,
                    font: lookStore.font,
                    lineSpacing: lookStore.lineSpacing
                ),
                focusesOnOpen: store.text.isEmpty,
                saveFailed: store.saveFailed
            )
        } else if store.loadFailed {
            Text(ScratchCopy.loadError)
                .foregroundStyle(lookStore.theme.textColor)
        } else {
            ProgressView()
        }
    }
}
