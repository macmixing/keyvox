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
    @EnvironmentObject private var guidanceStore: ScratchClipsGuidanceStore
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
    /// The Clip saved card on the page; nil while there is none.
    @State private var savedClipCard: ClipSavedCard.Model?
    /// Whether the Toolbar screen is open over the page to put Clips on the keyboard toolbar.
    @State private var isToolbarSetupShown = false
    /// Whether the Toolbar screen opens once the drawer has closed.
    @State private var opensToolbarSetupAfterDrawer = false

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
                    onDrawerDismissed: drawerDidDismiss,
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
                        onAddToKeyboard: openToolbarSetupFromDrawer,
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
                .navigationDestination(isPresented: $isToolbarSetupShown) {
                    KeyboardToolbarScreen(guiding: .clips)
                }
        }
        .sheet(item: $editorItem) { item in
            ClipEditorView(item: item, onClose: { editorItem = nil }, onKeepNewClip: showSavedClipCard)
        }
        .deletionConfirmation($pendingClear) { _ in store.setText("") }
        .tint(.yellow)
        .environment(\.colorScheme, .dark)
        // The Toolbar screen wears the app's dark look, whatever the page's theme.
        .preferredColorScheme(lookStore.theme.isLight && !isToolbarSetupShown ? .light : .dark)
        .onChange(of: settingsStore.keyboardToolbarLayout.contains(.clips)) { _, isOnToolbar in
            // A card that offers to add Clips goes once Clips is there.
            if isOnToolbar, savedClipCard?.offersToolbarSetup == true {
                closeSavedClipCard()
            }
        }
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

    /// Opens the shape and color pickers for a new clip made from the page's text, in place of a
    /// Clip saved card.
    private func startNewClip() {
        withAnimation {
            savedClipCard = nil
            newClip = clipStore.draft()
        }
    }

    /// Saves the page's text exactly as written as the new clip, in its chosen shape and color,
    /// leaves the page blank once the clip is kept, and closes the pickers.
    private func saveNewClip() {
        var keptClip: Clip?
        if var clip = newClip {
            clip.text = store.text
            if clipStore.save(clip) {
                store.setText("")
                keptClip = clip
            }
        }
        withAnimation {
            newClip = nil
            if let keptClip {
                guidanceStore.recordPageSavedAsClip()
                showSavedClipCard(for: keptClip)
            }
        }
    }

    /// Shows the Clip saved card for a new clip that was just kept, when the guidance calls for it.
    private func showSavedClipCard(for clip: Clip) {
        let offersToolbarSetup = settingsStore.keyboardToolbarLayout.contains(.clips) == false
        guard guidanceStore.showsClipSavedCard(offeringToolbarSetup: offersToolbarSetup) else { return }
        guidanceStore.recordClipSavedCardShown()
        withAnimation {
            savedClipCard = ClipSavedCard.Model(
                shape: clip.shape,
                color: clip.color,
                offersToolbarSetup: offersToolbarSetup
            )
        }
    }

    /// Close on the Clip saved card: a card that offered to add Clips is not offered again.
    private func dismissSavedClipCard() {
        if savedClipCard?.offersToolbarSetup == true {
            guidanceStore.recordClipSavedSetupCardClosed()
        }
        closeSavedClipCard()
    }

    private func closeSavedClipCard() {
        withAnimation {
            savedClipCard = nil
        }
    }

    /// Opens the Toolbar screen over the page to put Clips on the keyboard toolbar, with the
    /// keyboard put away.
    private func openToolbarSetup() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
        isToolbarSetupShown = true
    }

    /// Closes the drawer and opens the Toolbar screen once it has gone.
    private func openToolbarSetupFromDrawer() {
        opensToolbarSetupAfterDrawer = true
        isClipsDrawerPresented = false
    }

    /// The drawer has closed and gone: what it was closed for opens.
    private func drawerDidDismiss() {
        openPendingEditor()
        if opensToolbarSetupAfterDrawer {
            opensToolbarSetupAfterDrawer = false
            openToolbarSetup()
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

    /// The empty page's placeholder, shown until the person has a clip.
    private var placeholder: PageTextEditor.Placeholder? {
        guard clipStore.isLoaded, clipStore.clips.isEmpty else { return nil }
        return PageTextEditor.Placeholder(
            text: ScratchCopy.placeholder(add: ClipsCopy.addSymbol),
            spokenText: ScratchCopy.placeholder(add: ClipsCopy.addClip)
        )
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
                saveFailed: store.saveFailed,
                placeholder: placeholder,
                showsSavingLine: guidanceStore.hasSavedPageAsClip == false,
                savedClipCard: savedClipCard,
                onAddToToolbar: {
                    closeSavedClipCard()
                    openToolbarSetup()
                },
                onCloseSavedClipCard: dismissSavedClipCard
            )
        } else if store.loadFailed {
            Text(ScratchCopy.loadError)
                .foregroundStyle(lookStore.theme.textColor)
        } else {
            ProgressView()
        }
    }
}
