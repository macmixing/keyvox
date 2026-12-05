import SwiftUI

/// The Add a Button sheet: every button KeyVox offers, found and added in one place. It opens at a
/// resting height that leaves the toolbar's preview in view and tappable above it, and rises to its
/// large height when dragged up or searched. Its header, hint, search field, and chips stay put
/// while the grid scrolls.
struct KeyboardToolbarGallerySheet: View {
    private static let topID = "KeyboardToolbarGalleryTop"
    private static let largeDetent = PresentationDetent.fraction(0.92)

    @ObservedObject var editor: KeyboardToolbarEditor
    let look: KeyboardToolbarLook
    let vibe: KeyboardToolbarVibeTitle
    /// The height that puts the sheet's top just under the preview's tray.
    let restingHeight: CGFloat

    @State private var detent: PresentationDetent
    @FocusState private var isSearchFocused: Bool

    init(editor: KeyboardToolbarEditor, look: KeyboardToolbarLook, vibe: KeyboardToolbarVibeTitle, restingHeight: CGFloat) {
        self.editor = editor
        self.look = look
        self.vibe = vibe
        self.restingHeight = restingHeight
        _detent = State(initialValue: .height(restingHeight))
    }

    var body: some View {
        VStack(spacing: 10) {
            header

            KeyboardToolbarGallerySearchField(text: $editor.gallerySearchText, isFocused: $isSearchFocused)
                .padding(.horizontal, AppTheme.screenPadding)

            KeyboardToolbarGalleryChips(
                selection: editor.galleryFilter,
                showsNew: editor.newButtons.isEmpty == false,
                isSearching: isSearching,
                onChoose: editor.chooseGalleryFilter
            )

            grid
        }
        .appReadableWidth()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.screenBackground.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationDetents([.height(restingHeight), Self.largeDetent], selection: $detent)
        .presentationBackgroundInteraction(.enabled(upThrough: .height(restingHeight)))
        .presentationContentInteraction(.scrolls)
        .presentationCornerRadius(28)
        .presentationDragIndicator(.visible)
        .presentationBackground(AppTheme.screenBackground)
        // Searching raises the sheet, so results stay in view above the system keyboard.
        .onChange(of: isSearchFocused) { _, isFocused in
            if isFocused {
                detent = Self.largeDetent
            }
        }
    }

    private var isSearching: Bool {
        editor.gallerySearchText.isEmpty == false
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text(KeyboardToolbarCopy.addButtonTitle)
                .font(.appFont(18))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) {
                    Button(KeyboardToolbarCopy.doneTitle) {
                        editor.closeGallery()
                    }
                    .font(.appFont(17))
                    .foregroundStyle(.yellow)
                    .buttonStyle(.plain)
                }
                .accessibilityAddTraits(.isHeader)

            Text(editor.highlightedSpace == nil ? KeyboardToolbarCopy.galleryFullHint : KeyboardToolbarCopy.galleryHint)
                .font(.appFont(14, variant: .light))
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, AppTheme.screenPadding)
        .padding(.top, 24)
    }

    private var grid: some View {
        ScrollViewReader { scroller in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    Color.clear
                        .frame(height: 0)
                        .id(Self.topID)

                    if isSearching {
                        let results = KeyboardToolbarGallerySearch.results(for: editor.gallerySearchText)
                        card {
                            if results.isEmpty {
                                Text(KeyboardToolbarCopy.noResults)
                                    .font(.appFont(15, variant: .light))
                                    .foregroundStyle(.white.opacity(0.7))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            } else {
                                tiles(results)
                            }
                        }
                    } else {
                        switch editor.galleryFilter {
                        case .all:
                            // New buttons come first, and also show in their own group.
                            let newButtons = editor.newGalleryButtons
                            if newButtons.isEmpty == false {
                                section(KeyboardToolbarCopy.newTitle, buttons: newButtons)
                            }
                            ForEach(KeyboardToolbarButtonGroup.shown, id: \.self) { group in
                                section(group.name, buttons: group.buttons, detailsShownAbove: editor.newButtons)
                            }
                        case .new:
                            card { tiles(editor.newGalleryButtons) }
                        case .group(let group):
                            card { tiles(group.buttons) }
                        }
                    }
                }
                .padding(.horizontal, AppTheme.screenPadding)
                .padding(.bottom, 30)
            }
            .onChange(of: editor.gallerySearchText) {
                editor.gallerySearchChanged()
                scroller.scrollTo(Self.topID, anchor: .top)
            }
            .onChange(of: editor.galleryFilter) {
                scroller.scrollTo(Self.topID, anchor: .top)
            }
            // Scrolls just enough to show all of the details that opened.
            .onChange(of: editor.galleryDetails) { _, details in
                guard details != nil else { return }
                DispatchQueue.main.async {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        scroller.scrollTo(KeyboardToolbarGalleryGrid.detailsID)
                    }
                }
            }
        }
    }

    /// A heading over a card of tiles. `detailsShownAbove` are buttons whose details open in an
    /// earlier section instead of this one.
    private func section(
        _ title: String,
        buttons: [KeyboardToolbarButton],
        detailsShownAbove: Set<KeyboardToolbarButton> = []
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.appFont(15, variant: .light))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.horizontal, AppTheme.cardPadding)
                .accessibilityAddTraits(.isHeader)
            card { tiles(buttons, detailsShownElsewhere: detailsShownAbove) }
        }
    }

    private func tiles(
        _ buttons: [KeyboardToolbarButton],
        detailsShownElsewhere: Set<KeyboardToolbarButton> = []
    ) -> some View {
        KeyboardToolbarGalleryGrid(
            buttons: buttons,
            editor: editor,
            look: look,
            vibe: vibe,
            detailsShownElsewhere: detailsShownElsewhere
        )
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        AppCard(contentInsets: EdgeInsets(top: 14, leading: 12, bottom: 14, trailing: 12)) {
            content()
                .frame(maxWidth: .infinity)
        }
    }
}
