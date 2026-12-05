import SwiftUI

/// The Toolbar screen, opened from the Toolbar card of Keyboard settings: one page that scrolls as a
/// whole, with the picture of the user's keyboard toolbar, which is the editor, then the note, the
/// card that opens the button gallery, and Reset to Default. Every change saves as it happens.
struct KeyboardToolbarScreen: View {
    @EnvironmentObject private var settingsStore: AppSettingsStore
    @Environment(\.appHaptics) private var appHaptics

    var body: some View {
        KeyboardToolbarScreenContent(settingsStore: settingsStore, haptics: appHaptics)
    }
}

private struct KeyboardToolbarScreenContent: View {
    private static let coordinateSpace = "KeyboardToolbarScreen"
    /// The gap between the preview's tray and the top of the gallery at its resting height.
    private static let galleryGapBelowTray: CGFloat = 14

    @ObservedObject private var settingsStore: AppSettingsStore
    @StateObject private var editor: KeyboardToolbarEditor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @AppStorage(UserDefaultsKeys.keyboardActiveTypingLanguage, store: SharedPaths.appGroupUserDefaults())
    private var lastTypingLanguage: String?
    @State private var isPhoneDark = true
    @State private var pendingReset: SettingsPendingDeletionConfirmation?
    @State private var nudgeCount = 0
    /// Where the preview sits on screen (left uncovered by the dismissal overlay) and where its
    /// tray and the screen's safe area end in the window, which set the gallery's resting height.
    @State private var previewFrame: CGRect = .zero
    @State private var trayBottom: CGFloat = 0
    @State private var screenBottom: CGFloat = 0

    init(settingsStore: AppSettingsStore, haptics: AppHaptics) {
        self.settingsStore = settingsStore
        _editor = StateObject(wrappedValue: KeyboardToolbarEditor(
            settingsStore: settingsStore,
            defaults: SharedPaths.appGroupUserDefaults() ?? .standard,
            haptics: haptics,
            motion: { KeyboardToolbarMotion(reduceMotion: UIAccessibility.isReduceMotionEnabled) }
        ))
    }

    var body: some View {
        AppScrollScreen(additionalTopContentInset: AppScreenContentInset.tabPageTop) {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                yourToolbar
                notes
                KeyboardToolbarAddButtonCard(hasNewButtons: editor.newButtons.isEmpty == false) {
                    editor.openGallery()
                }
                resetButton
            }
        }
        // While the gallery is open or a button is being replaced, a tap anywhere outside the
        // preview ends it while keeping the preview interactive underneath.
        .overlay {
            if editor.isGalleryPresented || editor.isReplacing {
                Color.clear
                    .contentShape(
                        KeyboardToolbarDismissalCutout(excludedRect: previewFrame),
                        eoFill: true
                    )
                    .onTapGesture { editor.tapBackground() }
                    .accessibilityHidden(true)
            }
        }
        .coordinateSpace(.named(Self.coordinateSpace))
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { screenBottom = $0 }
        .navigationTitle(KeyboardToolbarCopy.screenTitle)
        .navigationBarTitleDisplayMode(.inline)
        .readsPhoneAppearance(isDark: $isPhoneDark)
        .sheet(isPresented: $editor.isGalleryPresented, onDismiss: editor.galleryDidClose) {
            KeyboardToolbarGallerySheet(
                editor: editor,
                look: picture.look,
                vibe: picture.vibe,
                restingHeight: max(screenBottom - trayBottom - Self.galleryGapBelowTray, 240)
            )
        }
        .settingsDeletionConfirmation($pendingReset) { _ in editor.reset() }
        .task { await showMoveHint() }
        .onAppear { editor.screenDidAppear() }
        .onDisappear { editor.screenDidDisappear() }
    }

    private var picture: KeyboardToolbarPicture {
        KeyboardToolbarPicture(settingsStore: settingsStore, isPhoneDark: isPhoneDark, lastTypingLanguage: lastTypingLanguage)
    }

    private var motion: KeyboardToolbarMotion {
        KeyboardToolbarMotion(reduceMotion: reduceMotion)
    }

    private var yourToolbar: some View {
        let picture = picture
        return VStack(alignment: .leading, spacing: 8) {
            Text(KeyboardToolbarCopy.previewHeading)
                .font(.appFont(15, variant: .light))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.horizontal, AppTheme.cardPadding)

            AppCard(contentInsets: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)) {
                VStack(spacing: 0) {
                    KeyboardToolbarPreview(
                        editor: editor,
                        look: picture.look,
                        vibe: picture.vibe,
                        motion: motion,
                        letterRow: picture.letterRow,
                        nudgeCount: nudgeCount
                    )
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.coordinateSpace)) } action: { previewFrame = $0 }
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { trayBottom = $0 }
                    // Above the panel, so a lifted key is never under it.
                    .zIndex(1)

                    Divider()
                        .overlay(.white.opacity(0.22))
                        .padding(.horizontal, 8)
                        .padding(.top, 12)

                    KeyboardToolbarPanel(editor: editor, look: picture.look)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if editor.isGalleryPresented || editor.isReplacing {
                    editor.tapBackground()
                }
            }
        }
    }

    @ViewBuilder
    private var notes: some View {
        if settingsStore.predictiveTextEnabled {
            note(KeyboardToolbarCopy.suggestionsNote)
                .padding(.horizontal, AppTheme.cardPadding)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.appFont(15, variant: .light))
            .foregroundStyle(.white.opacity(0.7))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var resetButton: some View {
        AppActionButton(
            title: KeyboardToolbarCopy.resetTitle,
            style: .secondary,
            fillsWidth: true,
            size: .regular,
            fontSize: 16,
            isEnabled: editor.isDefaultLayout == false,
            action: { pendingReset = .keyboardToolbar }
        )
    }

    /// Half a second after the screen appears, each time it is entered, the leftmost button slides
    /// a little to the side and back to show that it moves; not with Reduce Motion or VoiceOver.
    private func showMoveHint() async {
        guard reduceMotion == false, isVoiceOverOn == false else { return }
        try? await Task.sleep(for: .milliseconds(500))
        guard Task.isCancelled == false else { return }
        nudgeCount += 1
    }
}

/// The screen area outside the toolbar preview, so the dismissal layer intercepts taps everywhere
/// else while leaving the preview itself interactive underneath.
private struct KeyboardToolbarDismissalCutout: Shape {
    let excludedRect: CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        let cutout = excludedRect.intersection(rect)
        if cutout.isNull == false, cutout.isEmpty == false {
            path.addRect(cutout)
        }
        return path
    }
}
