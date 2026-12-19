import Foundation
import KeyVoxStyleRewrite
import UIKit

final class KeyboardRootView: UIView {
    private enum Metrics {
        static let infoButtonSize: CGFloat = 44
        static let warningLabelHorizontalInset: CGFloat = 12
    }

    let cancelButton = KeyboardCancelButton()
    let settingsButton = KeyboardSettingsToggleButton()
    let capsLockButton = KeyboardCapsLockButton()
    let speakButton = KeyboardSpeakButton()
    let paragraphButton = KeyboardSettingsToggleButton()
    let listsButton = KeyboardSettingsToggleButton()
    let dictionaryButton = KeyboardSettingsToggleButton()
    let autoCapitalizationButton = KeyboardSettingsToggleButton()
    let autoCorrectionButton = KeyboardSettingsToggleButton()
    let clipsButton = KeyboardSettingsToggleButton()
    let vibesButton = KeyboardVibesButton()
    let logoBarView = KeyboardLogoBarView()
    let keyGridView = KeyboardKeyGridView()
    /// Shown over the key grid, in its place, while the emoji page is open.
    let emojiPageView = KeyboardEmojiPageView()
    /// Shown beneath the keys, in their place, while the Clips drawer is open
    /// (`KeyboardRootView+ClipsDrawer`).
    let clipsDrawerView = KeyboardClipsDrawerView()
    lazy var clipsDrawerReveal = KeyboardDrawerWaveReveal(view: clipsDrawerView)
    /// Whether the Clips drawer is open, from the moment the keys start to turn away until they
    /// start to turn back.
    var isClipsDrawerOpen = false
    /// Whether the keys have turned away and the Clips drawer shows alone in their place.
    var clipsDrawerHidesKeys = false
    /// Shown in the toolbar's place while the emoji page or its search is open.
    let emojiSearchFieldView = KeyboardEmojiSearchFieldView()
    /// Shown above the keys while searching emoji, across the keyboard.
    let emojiSearchResultsView = KeyboardEmojiSearchResultsView()
    let suggestionBarView = KeyboardSuggestionBarView()
    let fullAccessInfoButton = KeyboardHitTargetButton(type: .system)

    private let leadingControlsStack = UIView()
    private let trailingControlsStack = UIView()
    private let centerContainerView = UIView()
    private let contentStack = UIStackView()
    private let mainStack = UIStackView()
    private var mainStackTopConstraint: NSLayoutConstraint?
    /// Constraints whose constants shrink by the Display Zoom, with their constants without it.
    private var zoomScaledConstraints: [(constraint: NSLayoutConstraint, constant: CGFloat)] = []
    /// The search field sits at the top of the keyboard on the emoji page, and over the results
    /// while searching.
    private var emojiSearchFieldAtTopConstraint: NSLayoutConstraint?
    private var emojiSearchFieldOverResultsConstraint: NSLayoutConstraint?
    private let fullAccessWarningContainer = UIView()
    private let fullAccessWarningLabel = UILabel()
    private var leadingControlsWidthConstraint: NSLayoutConstraint?
    private var trailingControlsWidthConstraint: NSLayoutConstraint?
    private var settingsButtonWidthConstraint: NSLayoutConstraint?
    private var settingsButtonHeightConstraint: NSLayoutConstraint?
    private var cancelButtonWidthConstraint: NSLayoutConstraint?
    private var cancelButtonHeightConstraint: NSLayoutConstraint?
    private var capsLockButtonWidthConstraint: NSLayoutConstraint?
    private var capsLockButtonHeightConstraint: NSLayoutConstraint?
    private var keyGridHeightConstraint: NSLayoutConstraint?
    private var topRowAccessoryLayoutGeometry: KeyboardLayoutGeometry.TopRowAccessoryLayout?
    private var suggestionBarHorizontalConstraints: [NSLayoutConstraint] = []
    private var suggestionBarPlacement: SuggestionBarPlacement?
    private var isLeftHandedLayoutEnabled = false
    /// Which buttons the user's toolbar shows and where.
    private(set) var toolbarLayout = KeyboardToolbarLayout.default
    /// Whether the keys and the toolbar are split into two halves.
    private var isSplit = false
    private var displayZoom = KeyboardDisplayZoom.none

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureView()
        configureSubviews()
        configureLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Sends touches in the keyboard's outer padding, which no other view covers, to the
    /// key grid so they type the nearest key.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hitView = super.hitTest(point, with: event)
        guard hitView == nil || hitView === self || hitView === mainStack else { return hitView }
        // The Clips drawer lies beneath the keys' stack, which would take its touches.
        if isClipsDrawerOpen {
            return clipsDrawerView.hitTest(convert(point, to: clipsDrawerView), with: event) ?? hitView
        }
        let gridPoint = convert(point, to: keyGridView)
        guard keyGridView.isHidden == false,
              emojiPageView.isHidden,
              keyGridView.point(inside: gridPoint, with: event) else {
            return hitView
        }
        return keyGridView
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let slotPlan = KeyboardToolbarSlotPlan(layout: toolbarLayout)
        let leadingPlaceholderSlot = slotPlan.microphoneLeadingSlot
        let trailingPlaceholderSlot = slotPlan.settingsSlot

        let cancelReferenceWidth = keyGridView.topRowKeyView(for: leadingPlaceholderSlot)?.bounds.width ?? KeyboardStyle.cancelButtonSize
        if cancelReferenceWidth > 0,
           let leadingControlsWidthConstraint,
           let settingsButtonWidthConstraint,
           let settingsButtonHeightConstraint,
           let cancelButtonWidthConstraint,
           let cancelButtonHeightConstraint {
            let buttonHeight = min(cancelReferenceWidth, KeyboardStyle.buttonSize)
            if abs(leadingControlsWidthConstraint.constant - cancelReferenceWidth) > 0.5 ||
                abs(settingsButtonWidthConstraint.constant - cancelReferenceWidth) > 0.5 ||
                abs(settingsButtonHeightConstraint.constant - buttonHeight) > 0.5 ||
                abs(cancelButtonWidthConstraint.constant - cancelReferenceWidth) > 0.5 ||
                abs(cancelButtonHeightConstraint.constant - buttonHeight) > 0.5 {
                leadingControlsWidthConstraint.constant = cancelReferenceWidth
                settingsButtonWidthConstraint.constant = cancelReferenceWidth
                settingsButtonHeightConstraint.constant = buttonHeight
                cancelButtonWidthConstraint.constant = cancelReferenceWidth
                cancelButtonHeightConstraint.constant = buttonHeight
                leadingControlsStack.setNeedsLayout()
                leadingControlsStack.layoutIfNeeded()
                settingsButton.setNeedsLayout()
                settingsButton.layoutIfNeeded()
                cancelButton.setNeedsLayout()
                cancelButton.layoutIfNeeded()
            }
        }

        let capsReferenceWidth = keyGridView.topRowKeyView(for: trailingPlaceholderSlot)?.bounds.width ?? KeyboardStyle.cancelButtonSize
        if capsReferenceWidth > 0,
           let trailingControlsWidthConstraint,
           let capsLockButtonWidthConstraint,
           let capsLockButtonHeightConstraint {
            let buttonHeight = min(capsReferenceWidth, KeyboardStyle.buttonSize)
            if abs(trailingControlsWidthConstraint.constant - capsReferenceWidth) > 0.5 ||
                abs(capsLockButtonWidthConstraint.constant - capsReferenceWidth) > 0.5 ||
                abs(capsLockButtonHeightConstraint.constant - buttonHeight) > 0.5 {
                trailingControlsWidthConstraint.constant = capsReferenceWidth
                capsLockButtonWidthConstraint.constant = capsReferenceWidth
                capsLockButtonHeightConstraint.constant = buttonHeight
                trailingControlsStack.setNeedsLayout()
                trailingControlsStack.layoutIfNeeded()
                capsLockButton.setNeedsLayout()
                capsLockButton.layoutIfNeeded()
            }
        }

        let isLandscape = KeyboardScreenShape.isWide(self)
        topRowAccessoryLayoutGeometry?.update(
            isLandscape: isLandscape,
            displayZoom: displayZoom,
            slotPlan: slotPlan
        )
        updateSuggestionBarHorizontalConstraints(
            microphoneSlots: slotPlan.microphoneLeadingSlot...slotPlan.microphoneTrailingSlot
        )
    }

    /// Spans the top-row slots from the keyboard's edge to the mic, on whichever side of the mic
    /// has more of them; the toolbar's buttons hide while the bar shows. While split the bar keeps
    /// beside the mic and is as wide as four and a half of the split's slots, which makes each of
    /// its three suggestions as wide as one and a half of the split's letter keys; it reaches
    /// toward the empty middle rather than stretching across it.
    private func updateSuggestionBarHorizontalConstraints(microphoneSlots: ClosedRange<KeyboardTopRowAccessorySlot>) {
        let placement = SuggestionBarPlacement(isSplit: isSplit, microphoneSlots: microphoneSlots)
        guard placement != suggestionBarPlacement,
              let leadingReference = keyGridView.topRowKeyView(for: placement.leadingSlot),
              let trailingReference = keyGridView.topRowKeyView(for: placement.trailingSlot) else {
            return
        }
        NSLayoutConstraint.deactivate(suggestionBarHorizontalConstraints)
        let leading = suggestionBarView.leadingAnchor.constraint(equalTo: leadingReference.leadingAnchor)
        let trailing = suggestionBarView.trailingAnchor.constraint(equalTo: trailingReference.trailingAnchor)
        if placement.isSplit {
            let slotCount = SuggestionBarPlacement.splitSlotCount
            suggestionBarHorizontalConstraints = [
                // Beside the mic, on whichever side the bar is.
                placement.isRightOfMicrophone ? leading : trailing,
                suggestionBarView.widthAnchor.constraint(
                    equalTo: leadingReference.widthAnchor,
                    multiplier: slotCount,
                    constant: KeyboardStyle.keySpacing * (slotCount - 1)
                ),
            ]
        } else {
            suggestionBarHorizontalConstraints = [leading, trailing]
        }
        NSLayoutConstraint.activate(suggestionBarHorizontalConstraints)
        suggestionBarPlacement = placement
    }

    /// Where the suggestion bar sits in the toolbar's row.
    private struct SuggestionBarPlacement: Equatable {
        /// How many of the split's slots wide the bar is while split, the gaps between them
        /// counted in: one and a half for each of its three suggestions.
        static let splitSlotCount: CGFloat = 4.5

        let isSplit: Bool
        /// Whether the bar sits to the mic's right, where more slots are than to its left.
        let isRightOfMicrophone: Bool
        /// The slot the bar starts at.
        let leadingSlot: KeyboardTopRowAccessorySlot
        /// The slot the bar ends at.
        let trailingSlot: KeyboardTopRowAccessorySlot

        init(isSplit: Bool, microphoneSlots: ClosedRange<KeyboardTopRowAccessorySlot>) {
            let slotIndices = microphoneSlots.lowerBound.rawValue...microphoneSlots.upperBound.rawValue
            let slotsLeftOfMicrophone = slotIndices.lowerBound
            let slotsRightOfMicrophone = KeyboardTopRowAccessorySlot.allCases.count - 1 - slotIndices.upperBound
            self.isSplit = isSplit
            isRightOfMicrophone = slotsRightOfMicrophone > slotsLeftOfMicrophone
            leadingSlot = isRightOfMicrophone
                ? KeyboardTopRowAccessorySlot(rawValue: slotIndices.upperBound + 1) ?? .one
                : .one
            trailingSlot = isRightOfMicrophone
                ? .zero
                : KeyboardTopRowAccessorySlot(rawValue: slotIndices.lowerBound - 1) ?? .zero
        }
    }

    /// Splits the keys, the toolbar's buttons, and the suggestion bar into two halves or joins
    /// them, as `state` says. A change the user made with two fingers on the keys (`gesture`)
    /// flips there, following the fingers (`KeyboardKeyGridView+SplitFlip`); any other, as when the
    /// keyboard turns or the display folds, shows at once.
    private func applySplit(_ state: KeyboardSplitState, following gesture: KeyboardSplitGesture?) {
        guard state != keyGridView.splitState else { return }
        let layout = {
            self.isSplit = state.isSplit
            self.keyGridView.setSplitState(state)
            self.setNeedsLayout()
        }
        // Only a change between joined and split on the same page has two layouts to flip between.
        guard let gesture, state.canSplit, keyGridView.splitState.canSplit, window != nil else {
            layout()
            return
        }
        let toolbarViews: [UIView] = [
            settingsButton, cancelButton, speakButton, dictionaryButton, paragraphButton, listsButton,
            capsLockButton, autoCapitalizationButton, autoCorrectionButton, clipsButton, vibesButton, logoBarView,
            suggestionBarView,
        ]
        keyGridView.flip(
            toSplitState: state,
            following: gesture,
            alongside: toolbarViews.filter { $0.isHidden == false },
            in: self,
            layout: layout
        )
    }

    /// Shows the emoji page from under the search field to the key grid's bottom, the field at the
    /// keyboard's top in the toolbar's place, so the keyboard keeps its height; or, while searching,
    /// the field and the results
    /// above the keys, in the room the taller keyboard makes above the toolbar's row, which keeps its
    /// place over the keys.
    private func applyEmojiPanel(_ panel: KeyboardEmojiPanel) {
        let isSearching = panel == .searching
        emojiPageView.isHidden = panel != .browsing
        keyGridView.isContentHidden = panel == .browsing || clipsDrawerHidesKeys
        keyGridView.allowsSpaceTrackpad = isSearching == false
        emojiSearchFieldView.isHidden = panel == .closed
        emojiSearchFieldView.isSearching = isSearching
        emojiSearchResultsView.isHidden = isSearching == false
        emojiSearchFieldAtTopConstraint?.isActive = isSearching == false
        emojiSearchFieldOverResultsConstraint?.isActive = isSearching
    }

    /// How far below the keyboard's top the toolbar's row sits: lower by the search results while
    /// searching emoji, or above the keyboard's top, out of sight, on a page without the toolbar,
    /// so the keys sit where the row would. The row stays in the stack, as hiding it would ask its
    /// fixed-height controls to fit a row of no height. Under Display Zoom the padding and the row
    /// shrink by the zoom.
    private func mainStackTopInset(emojiPanel: KeyboardEmojiPanel, showsToolbarRow: Bool) -> CGFloat {
        (KeyboardStyle.topPadding - (showsToolbarRow ? 0 : KeyboardStyle.toolbarRowHeight))
            * displayZoom.sizeScale
            + (emojiPanel == .searching ? KeyboardEmojiSearchGeometry.addedKeyboardHeight(sizeScale: displayZoom.sizeScale) : 0)
    }

    /// Keeps `constraint` shrinking its constant by the Display Zoom.
    private func scalesWithZoom(_ constraint: NSLayoutConstraint) -> NSLayoutConstraint {
        zoomScaledConstraints.append((constraint, constraint.constant))
        return constraint
    }

    /// Shrinks the toolbar's row, the space under it, the keyboard's bottom padding, the emoji
    /// page, the emoji search's field and results and the gaps around them, the toolbar buttons'
    /// icons, and the number pad's letters rule by the Display Zoom, as the keys shrink.
    private func applyDisplayZoom() {
        let sizeScale = displayZoom.sizeScale
        mainStack.spacing = KeyboardStyle.sectionSpacing * sizeScale
        for (constraint, constant) in zoomScaledConstraints {
            constraint.constant = constant * sizeScale
        }
        keyGridView.setDisplayZoomScale(sizeScale)
        emojiPageView.sizeScale = sizeScale
        emojiSearchFieldView.sizeScale = sizeScale
        emojiSearchResultsView.sizeScale = sizeScale
        cancelButton.symbolScale = sizeScale
        settingsButton.symbolScale = sizeScale
        capsLockButton.symbolScale = sizeScale
        speakButton.symbolScale = sizeScale
        paragraphButton.symbolScale = sizeScale
        listsButton.symbolScale = sizeScale
        dictionaryButton.symbolScale = sizeScale
        autoCapitalizationButton.symbolScale = sizeScale
        autoCorrectionButton.symbolScale = sizeScale
        clipsButton.symbolScale = sizeScale
        clipsDrawerView.sizeScale = sizeScale
    }

    func apply(
        state: KeyboardState,
        symbolPage: KeyboardSymbolPage,
        keysMode: KeyboardKeysMode,
        isLandscape: Bool,
        display: KeyboardDisplay,
        displayZoom: KeyboardDisplayZoom,
        split: KeyboardSplitState,
        splitGesture: KeyboardSplitGesture?,
        offersPredictions: Bool,
        showsRescuedDictation: Bool,
        isCapsLockEnabled: Bool,
        isDictationCapsApplied: Bool,
        isDictationCapsUppercase: Bool,
        displayedVibeTitle: String,
        displayedVibeStyle: StyleRewriteStyle,
        isDisplayedVibeApplied: Bool,
        isVibesAvailable: Bool,
        isAutoParagraphsEnabled: Bool,
        isListFormattingEnabled: Bool,
        isAutoCapitalizationEnabled: Bool,
        isAutoCorrectionEnabled: Bool,
        isLeftHandedLayoutEnabled: Bool,
        toolbarLayout: KeyboardToolbarLayout,
        toolbarMode: KeyboardToolbarMode,
        emojiPanel: KeyboardEmojiPanel,
        isClipsDrawerOpen: Bool,
        flipsKeysForClipsDrawer: Bool,
        showsEmojiKey: Bool,
        showsNextKeyboardKey: Bool,
        fieldKeys: KeyboardFieldKeys,
        isReturnKeyEnabled: Bool,
        hasCompletedOnboarding: Bool,
        isTrackpadModeActive: Bool
    ) {
        // The emoji search field takes the toolbar's place, and the number pad shows none.
        let showsToolbar = emojiPanel == .closed && symbolPage.showsToolbar
        let showsBrandedToolbar = showsToolbar && toolbarMode == .branded
        let warningText = showsToolbar ? toolbarMode.warningText : nil
        let showsToolbarWarning = warningText != nil
        let shouldShowCancel = showsBrandedToolbar && state.showsCancelButton
        // The full keyboard's letter page shows its suggestion bar while predictions are
        // offered (the field allows them and holds letters, and no dictation is still as it
        // landed); the dictation buttons show on the number and symbol pages, in a field without
        // letters or predictions, in Compact Keys, while dictating, and until the user changes
        // the text after a dictation. A rescued dictation shows the bar in their place on any
        // page that shows the toolbar, Compact Keys included, whatever the field holds; off the
        // full keyboard's letter page the bar shows only the rescued dictation, never predictions.
        let showsPredictions = keysMode == .full && symbolPage == .letters && offersPredictions
        let showsSuggestionBar = showsBrandedToolbar
            && !shouldShowCancel
            && (showsPredictions || showsRescuedDictation)
        let showsToolbarAccessories = showsBrandedToolbar && !showsSuggestionBar
        let shouldShowVibes = showsToolbarAccessories && isVibesAvailable && toolbarLayout.contains(.vibes)
        let wasVibesButtonHidden = vibesButton.isHidden
        let shouldEnableSpeak = showsToolbarAccessories
            && hasCompletedOnboarding
            && state != .waitingForApp
            && state != .startingDictation
            && state != .recording
            && state != .transcribing
        if self.isLeftHandedLayoutEnabled != isLeftHandedLayoutEnabled {
            self.isLeftHandedLayoutEnabled = isLeftHandedLayoutEnabled
            keyGridView.isLeftHandedLayoutEnabled = isLeftHandedLayoutEnabled
            setNeedsLayout()
        }
        if self.toolbarLayout != toolbarLayout {
            self.toolbarLayout = toolbarLayout
            clipsDrawerView.toolbarLayout = toolbarLayout
            setNeedsLayout()
        }
        if self.displayZoom != displayZoom {
            self.displayZoom = displayZoom
            applyDisplayZoom()
            setNeedsLayout()
        }

        settingsButton.isTrackpadModeActive = isTrackpadModeActive
        settingsButton.isEnabled = showsToolbarAccessories
            && !shouldShowCancel
            && hasCompletedOnboarding
            && !isTrackpadModeActive
        settingsButton.isHidden = !showsToolbarAccessories || shouldShowCancel
        speakButton.isHidden = !showsToolbarAccessories || !toolbarLayout.contains(.speak)
        speakButton.alpha = 1
        speakButton.transform = .identity
        
        cancelButton.isEnabled = shouldShowCancel && !isTrackpadModeActive
        cancelButton.isTrackpadModeActive = isTrackpadModeActive
        cancelButton.isHidden = !showsBrandedToolbar || !shouldShowCancel
        cancelButton.alpha = 1
        cancelButton.transform = .identity
        capsLockButton.isLocked = isCapsLockEnabled
        capsLockButton.isDictationCapsApplied = isDictationCapsApplied
        capsLockButton.isDictationCapsUppercase = isDictationCapsUppercase
        capsLockButton.isTrackpadModeActive = isTrackpadModeActive
        capsLockButton.isEnabled = showsToolbarAccessories && !isTrackpadModeActive
        capsLockButton.isHidden = !showsToolbarAccessories || !toolbarLayout.contains(.capsLock)
        paragraphButton.isOn = isAutoParagraphsEnabled
        paragraphButton.isTrackpadModeActive = isTrackpadModeActive
        paragraphButton.isEnabled = showsToolbarAccessories && !isTrackpadModeActive
        paragraphButton.isHidden = !showsToolbarAccessories || !toolbarLayout.contains(.paragraphs)
        listsButton.isOn = isListFormattingEnabled
        listsButton.isTrackpadModeActive = isTrackpadModeActive
        listsButton.isEnabled = showsToolbarAccessories && !isTrackpadModeActive
        listsButton.isHidden = !showsToolbarAccessories || !toolbarLayout.contains(.lists)
        autoCapitalizationButton.isOn = isAutoCapitalizationEnabled
        autoCapitalizationButton.isTrackpadModeActive = isTrackpadModeActive
        autoCapitalizationButton.isEnabled = showsToolbarAccessories && !isTrackpadModeActive
        autoCapitalizationButton.isHidden = !showsToolbarAccessories || !toolbarLayout.contains(.autoCapitalization)
        autoCorrectionButton.isOn = isAutoCorrectionEnabled
        autoCorrectionButton.isTrackpadModeActive = isTrackpadModeActive
        autoCorrectionButton.isEnabled = showsToolbarAccessories && !isTrackpadModeActive
        autoCorrectionButton.isHidden = !showsToolbarAccessories || !toolbarLayout.contains(.autoCorrection)
        clipsButton.isOn = isClipsDrawerOpen
        clipsButton.isTrackpadModeActive = isTrackpadModeActive
        clipsButton.isEnabled = showsToolbarAccessories && !isTrackpadModeActive
        clipsButton.isHidden = !showsToolbarAccessories || !toolbarLayout.contains(.clips)
        dictionaryButton.isTrackpadModeActive = isTrackpadModeActive
        dictionaryButton.isEnabled = showsToolbarAccessories && hasCompletedOnboarding && !isTrackpadModeActive
        dictionaryButton.isHidden = !showsToolbarAccessories || !toolbarLayout.contains(.dictionary)
        suggestionBarView.isHidden = !showsSuggestionBar
        suggestionBarView.isUserInteractionEnabled = showsSuggestionBar && !isTrackpadModeActive
        suggestionBarView.isTrackpadModeActive = isTrackpadModeActive
        vibesButton.isTrackpadModeActive = isTrackpadModeActive
        vibesButton.isEnabled = shouldShowVibes && !isTrackpadModeActive
        vibesButton.isHidden = !shouldShowVibes
        vibesButton.title = displayedVibeTitle
        vibesButton.displayedVibeStyle = displayedVibeStyle
        vibesButton.isDisplayedVibeApplied = isDisplayedVibeApplied
        speakButton.isSpeaking = state.isTTSPlaybackActive
        speakButton.isTrackpadModeActive = isTrackpadModeActive
        speakButton.isEnabled = shouldEnableSpeak && !isTrackpadModeActive

        // Keep the toolbar row containers visible even when the toolbar content is hidden.
        // Hiding the arranged containers causes the top row to collapse and the key grid to
        // jump, which shows up as a flash in the unconfigured keyboard state.
        leadingControlsStack.isHidden = false
        trailingControlsStack.isHidden = false
        centerContainerView.isHidden = false

        logoBarView.isHidden = !showsBrandedToolbar
        fullAccessWarningLabel.text = warningText
        fullAccessWarningContainer.isHidden = !showsToolbarWarning
        fullAccessInfoButton.isHidden = !showsToolbar || !toolbarMode.showsWarningInfoButton
        fullAccessInfoButton.isEnabled = showsToolbar && toolbarMode.showsWarningInfoButton
        logoBarView.applyKeyboardState(state)
        logoBarView.isEnabled = showsBrandedToolbar && state.isIndicatorEnabled

        applyEmojiPanel(emojiPanel)
        mainStackTopConstraint?.constant = mainStackTopInset(
            emojiPanel: emojiPanel,
            showsToolbarRow: symbolPage.keepsToolbarRow(emojiPanel: emojiPanel)
        )
        applySplit(split.showing(emojiPanel: emojiPanel), following: splitGesture)
        clipsDrawerView.tileHeight = keysMode.keyHeight(isLandscape: isLandscape, display: display, zoom: displayZoom)
        applyClipsDrawer(isOpen: isClipsDrawerOpen, flipsKeys: flipsKeysForClipsDrawer)
        keyGridView.setLayout(
            symbolPage: symbolPage,
            keysMode: keysMode,
            isEmojiSearch: emojiPanel == .searching,
            showsEmojiKey: showsEmojiKey,
            showsNextKeyboardKey: showsNextKeyboardKey,
            fieldKeys: fieldKeys
        )
        keyGridView.setReturnKeyEnabled(isReturnKeyEnabled)
        keyGridView.setRowSpacing(
            keysMode.rowSpacing(isLandscape: isLandscape, display: display, zoom: displayZoom)
        )
        keyGridHeightConstraint?.constant = keysMode.keyGridHeight(
            isLandscape: isLandscape,
            display: display,
            zoom: displayZoom
        )
        keyGridView.setTopRowKeyHeight(
            keysMode.toolbarButtonHeight(isLandscape: isLandscape, display: display, zoom: displayZoom)
        )
        keyGridView.setKeyboardEnabled(true)
        keyGridView.refreshAppearance()

        if vibesButton.isHidden != wasVibesButtonHidden {
            setNeedsLayout()
        }
    }

    private func configureView() {
        backgroundColor = KeyboardStyle.touchableClearColor
        clipsToBounds = true
        translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureSubviews() {
        cancelButton.isHidden = true
        cancelButton.alpha = 1
        cancelButton.transform = .identity
        settingsButton.symbolName = "gearshape.fill"
        settingsButton.accessibilityTitle = String(localized: "Settings", comment: "VoiceOver label for the keyboard toolbar button that opens KeyVox settings.")
        settingsButton.showsStateValue = false
        settingsButton.isHidden = true
        speakButton.isHidden = true
        speakButton.alpha = 1
        speakButton.transform = .identity
        vibesButton.isHidden = true
        paragraphButton.symbolName = "text.alignleft"
        paragraphButton.accessibilityTitle = String(localized: "Paragraphs", comment: "VoiceOver label for the keyboard toolbar toggle that turns automatic paragraphs in dictation on or off.")
        paragraphButton.isHidden = true
        listsButton.symbolName = "list.number"
        listsButton.accessibilityTitle = String(localized: "Lists", comment: "VoiceOver label for the keyboard toolbar toggle that turns automatic lists in dictation on or off.")
        listsButton.isHidden = true
        autoCapitalizationButton.symbolName = "textformat"
        autoCapitalizationButton.accessibilityTitle = String(localized: "Auto-Capitalization", comment: "VoiceOver label for the keyboard toolbar toggle that turns automatic capitalization while typing on or off.")
        autoCapitalizationButton.isHidden = true
        autoCorrectionButton.symbolName = "text.badge.checkmark"
        autoCorrectionButton.accessibilityTitle = String(localized: "Auto-Correction", comment: "VoiceOver label for the keyboard toolbar toggle that turns automatic spelling correction while typing on or off.")
        autoCorrectionButton.isHidden = true
        clipsButton.assetIcon = KeyboardSettingsToggleButton.AssetIcon(name: "keyvox-clips-mark", side: 21)
        clipsButton.accessibilityTitle = String(localized: "Clips", comment: "VoiceOver label for the keyboard toolbar button that opens the user's starred clips and Scratch in the keys' place. Clip and Clips are KeyVox brand names, like Scratch, and stay in English.")
        clipsButton.isHidden = true
        dictionaryButton.symbolName = "text.book.closed.fill"
        dictionaryButton.accessibilityTitle = String(localized: "Dictionary", comment: "VoiceOver label for the keyboard toolbar button that opens the KeyVox dictionary of custom words.")
        dictionaryButton.showsStateValue = false
        dictionaryButton.isHidden = true
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        capsLockButton.translatesAutoresizingMaskIntoConstraints = false
        speakButton.translatesAutoresizingMaskIntoConstraints = false
        paragraphButton.translatesAutoresizingMaskIntoConstraints = false
        listsButton.translatesAutoresizingMaskIntoConstraints = false
        autoCapitalizationButton.translatesAutoresizingMaskIntoConstraints = false
        autoCorrectionButton.translatesAutoresizingMaskIntoConstraints = false
        clipsButton.translatesAutoresizingMaskIntoConstraints = false
        dictionaryButton.translatesAutoresizingMaskIntoConstraints = false
        vibesButton.translatesAutoresizingMaskIntoConstraints = false

        logoBarView.translatesAutoresizingMaskIntoConstraints = false

        fullAccessWarningContainer.translatesAutoresizingMaskIntoConstraints = false
        fullAccessWarningContainer.isHidden = true

        fullAccessWarningLabel.translatesAutoresizingMaskIntoConstraints = false
        fullAccessWarningLabel.font = UIFont.systemFont(ofSize: 15, weight: .heavy)
        fullAccessWarningLabel.textColor = .systemRed
        fullAccessWarningLabel.textAlignment = .center
        fullAccessWarningLabel.numberOfLines = 1
        fullAccessWarningLabel.text = String(localized: "Allow Full Access for dictation", comment: "Warning shown in the keyboard toolbar when Full Access is off. Use Apple's official name for Full Access in this language.")
        fullAccessWarningLabel.adjustsFontSizeToFitWidth = true
        fullAccessWarningLabel.minimumScaleFactor = 0.8
        fullAccessWarningLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        fullAccessInfoButton.translatesAutoresizingMaskIntoConstraints = false
        fullAccessInfoButton.backgroundColor = UIColor.white.withAlphaComponent(0.001)
        fullAccessInfoButton.tintColor = .label
        fullAccessInfoButton.setImage(
            UIImage(
                systemName: "info.circle",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
            ),
            for: .normal
        )
        fullAccessInfoButton.accessibilityLabel = String(localized: "Full Access instructions", comment: "VoiceOver label for the info button that opens the keyboard's Full Access instructions. Use Apple's official name for Full Access in this language.")
        fullAccessInfoButton.isHidden = true

        centerContainerView.translatesAutoresizingMaskIntoConstraints = false

        leadingControlsStack.translatesAutoresizingMaskIntoConstraints = false
        trailingControlsStack.translatesAutoresizingMaskIntoConstraints = false

        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.distribution = .fill
        contentStack.spacing = KeyboardStyle.stackSpacing

        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.axis = .vertical
        mainStack.alignment = .fill
        mainStack.distribution = .fill
        mainStack.spacing = KeyboardStyle.sectionSpacing
        mainStack.clipsToBounds = false

        // Beneath the keys, which turn away to show it.
        clipsDrawerView.translatesAutoresizingMaskIntoConstraints = false
        clipsDrawerView.emptyText = KeyboardClipsCopy.emptyDrawer
        clipsDrawerView.noClipsText = KeyboardClipsCopy.noStarredClips
        clipsDrawerView.isHidden = true
        addSubview(clipsDrawerView)
        addSubview(mainStack)
        emojiPageView.translatesAutoresizingMaskIntoConstraints = false
        emojiPageView.isHidden = true
        addSubview(emojiPageView)
        addSubview(capsLockButton)
        addSubview(paragraphButton)
        addSubview(listsButton)
        addSubview(autoCapitalizationButton)
        addSubview(autoCorrectionButton)
        addSubview(clipsButton)
        addSubview(dictionaryButton)
        addSubview(vibesButton)
        addSubview(speakButton)
        suggestionBarView.isHidden = true
        addSubview(suggestionBarView)
        addSubview(logoBarView)
        addSubview(settingsButton)
        addSubview(cancelButton)

        addSubview(fullAccessWarningContainer)
        emojiSearchFieldView.translatesAutoresizingMaskIntoConstraints = false
        emojiSearchFieldView.isHidden = true
        addSubview(emojiSearchFieldView)
        emojiSearchResultsView.translatesAutoresizingMaskIntoConstraints = false
        emojiSearchResultsView.isHidden = true
        addSubview(emojiSearchResultsView)

        fullAccessWarningContainer.addSubview(fullAccessWarningLabel)
        fullAccessWarningContainer.addSubview(fullAccessInfoButton)

        contentStack.addArrangedSubview(leadingControlsStack)
        contentStack.addArrangedSubview(centerContainerView)
        contentStack.addArrangedSubview(trailingControlsStack)

        mainStack.addArrangedSubview(contentStack)
        mainStack.addArrangedSubview(keyGridView)

        keyGridView.clipsToBounds = false
    }

    private func configureLayout() {
        leadingControlsWidthConstraint = leadingControlsStack.widthAnchor.constraint(equalToConstant: KeyboardStyle.buttonSize)
        trailingControlsWidthConstraint = trailingControlsStack.widthAnchor.constraint(equalToConstant: KeyboardStyle.buttonSize)
        let cancelButtonLeadingConstraint = cancelButton.leadingAnchor.constraint(equalTo: leadingControlsStack.leadingAnchor)
        let cancelButtonCenterYConstraint = cancelButton.centerYAnchor.constraint(
            equalTo: leadingControlsStack.centerYAnchor
        )
        let settingsButtonLeadingConstraint = settingsButton.leadingAnchor.constraint(equalTo: leadingControlsStack.leadingAnchor)
        let settingsButtonCenterYConstraint = settingsButton.centerYAnchor.constraint(
            equalTo: leadingControlsStack.centerYAnchor
        )
        settingsButtonWidthConstraint = settingsButton.widthAnchor.constraint(equalToConstant: KeyboardStyle.cancelButtonSize)
        settingsButtonHeightConstraint = settingsButton.heightAnchor.constraint(equalToConstant: KeyboardStyle.cancelButtonSize)
        cancelButtonWidthConstraint = cancelButton.widthAnchor.constraint(equalToConstant: KeyboardStyle.cancelButtonSize)
        cancelButtonHeightConstraint = cancelButton.heightAnchor.constraint(equalToConstant: KeyboardStyle.cancelButtonSize)
        let capsLockButtonTrailingConstraint = capsLockButton.trailingAnchor.constraint(equalTo: trailingControlsStack.trailingAnchor)
        let capsLockButtonCenterYConstraint = capsLockButton.centerYAnchor.constraint(
            equalTo: trailingControlsStack.centerYAnchor
        )
        capsLockButtonWidthConstraint = capsLockButton.widthAnchor.constraint(equalToConstant: KeyboardStyle.cancelButtonSize)
        capsLockButtonHeightConstraint = capsLockButton.heightAnchor.constraint(equalToConstant: KeyboardStyle.cancelButtonSize)

        keyGridHeightConstraint = keyGridView.heightAnchor.constraint(
            equalToConstant: KeyboardKeysMode.full.keyGridHeight(isLandscape: false)
        )
        // The height follows the keyboard's shape only once the keyboard lays out, so while it
        // sizes up it can ask for more than the keyboard holds. Just below required, it gives way
        // then instead of forcing Auto Layout to break the toolbar's constraints.
        keyGridHeightConstraint?.priority = .required - 1

        NSLayoutConstraint.activate([
            // Fixed width for both control containers ensures the logo stays perfectly centered
            // regardless of button visibility or individual button sizes.
            leadingControlsWidthConstraint!,
            trailingControlsWidthConstraint!,
            scalesWithZoom(leadingControlsStack.heightAnchor.constraint(equalToConstant: KeyboardStyle.buttonSize)),
            scalesWithZoom(trailingControlsStack.heightAnchor.constraint(equalToConstant: KeyboardStyle.buttonSize)),

            // Leading action buttons are flush with the left edge of their container.
            settingsButtonWidthConstraint!,
            settingsButtonHeightConstraint!,
            settingsButtonLeadingConstraint,
            settingsButtonCenterYConstraint,
            cancelButtonWidthConstraint!,
            cancelButtonHeightConstraint!,
            cancelButtonLeadingConstraint,
            cancelButtonCenterYConstraint,

            fullAccessWarningContainer.leadingAnchor.constraint(equalTo: contentStack.leadingAnchor),
            fullAccessWarningContainer.trailingAnchor.constraint(equalTo: contentStack.trailingAnchor),
            fullAccessWarningContainer.topAnchor.constraint(equalTo: contentStack.topAnchor),
            fullAccessWarningContainer.bottomAnchor.constraint(equalTo: contentStack.bottomAnchor),

            fullAccessInfoButton.widthAnchor.constraint(equalToConstant: Metrics.infoButtonSize),
            fullAccessInfoButton.heightAnchor.constraint(equalTo: fullAccessInfoButton.widthAnchor),
            fullAccessInfoButton.trailingAnchor.constraint(equalTo: fullAccessWarningContainer.trailingAnchor),
            fullAccessInfoButton.centerYAnchor.constraint(equalTo: fullAccessWarningContainer.centerYAnchor),

            fullAccessWarningLabel.leadingAnchor.constraint(
                greaterThanOrEqualTo: fullAccessWarningContainer.leadingAnchor,
                constant: Metrics.warningLabelHorizontalInset
            ),
            fullAccessWarningLabel.trailingAnchor.constraint(
                lessThanOrEqualTo: fullAccessInfoButton.leadingAnchor,
                constant: -Metrics.warningLabelHorizontalInset
            ),
            fullAccessWarningLabel.centerXAnchor.constraint(equalTo: fullAccessWarningContainer.centerXAnchor),
            fullAccessWarningLabel.centerYAnchor.constraint(equalTo: fullAccessWarningContainer.centerYAnchor),
            suggestionBarView.centerYAnchor.constraint(equalTo: capsLockButton.centerYAnchor),
            suggestionBarView.heightAnchor.constraint(equalTo: capsLockButton.heightAnchor),
            centerContainerView.widthAnchor.constraint(greaterThanOrEqualTo: logoBarView.widthAnchor),
            centerContainerView.heightAnchor.constraint(greaterThanOrEqualTo: logoBarView.heightAnchor),

            keyGridHeightConstraint!,

            scalesWithZoom(emojiSearchFieldView.leadingAnchor.constraint(
                equalTo: leadingAnchor,
                constant: KeyboardEmojiSearchGeometry.Measured.fieldInset
            )),
            scalesWithZoom(emojiSearchFieldView.trailingAnchor.constraint(
                equalTo: trailingAnchor,
                constant: -KeyboardEmojiSearchGeometry.Measured.fieldInset
            )),
            scalesWithZoom(emojiSearchFieldView.heightAnchor.constraint(equalToConstant: KeyboardEmojiSearchGeometry.Measured.fieldHeight)),

            emojiSearchResultsView.leadingAnchor.constraint(equalTo: leadingAnchor),
            emojiSearchResultsView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scalesWithZoom(emojiSearchResultsView.bottomAnchor.constraint(
                equalTo: keyGridView.topAnchor,
                constant: -KeyboardEmojiSearchGeometry.Measured.resultsGapAboveKeys
            )),
            scalesWithZoom(emojiSearchResultsView.heightAnchor.constraint(equalToConstant: KeyboardEmojiSearchGeometry.Measured.resultsHeight)),

            emojiPageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            emojiPageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scalesWithZoom(emojiPageView.topAnchor.constraint(
                equalTo: emojiSearchFieldView.bottomAnchor,
                constant: KeyboardEmojiSearchGeometry.Measured.pageGapBelowField
            )),
            emojiPageView.bottomAnchor.constraint(equalTo: keyGridView.bottomAnchor),

            clipsDrawerView.leadingAnchor.constraint(equalTo: keyGridView.leadingAnchor),
            clipsDrawerView.trailingAnchor.constraint(equalTo: keyGridView.trailingAnchor),
            clipsDrawerView.topAnchor.constraint(equalTo: keyGridView.topAnchor),
            clipsDrawerView.bottomAnchor.constraint(equalTo: keyGridView.bottomAnchor),

            mainStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: KeyboardStyle.horizontalPadding),
            mainStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -KeyboardStyle.horizontalPadding),
        ])

        scalesWithZoom(mainStack.bottomAnchor.constraint(
            equalTo: bottomAnchor,
            constant: -KeyboardStyle.bottomPadding
        )).isActive = true

        let mainStackTopConstraint = mainStack.topAnchor.constraint(equalTo: topAnchor, constant: KeyboardStyle.topPadding)
        mainStackTopConstraint.isActive = true
        self.mainStackTopConstraint = mainStackTopConstraint
        // As far from the keyboard's top as the toolbar's row sits.
        let fieldAtTop = scalesWithZoom(
            emojiSearchFieldView.topAnchor.constraint(equalTo: topAnchor, constant: KeyboardStyle.topPadding)
        )
        fieldAtTop.isActive = true
        emojiSearchFieldAtTopConstraint = fieldAtTop
        emojiSearchFieldOverResultsConstraint = scalesWithZoom(emojiSearchFieldView.bottomAnchor.constraint(
            equalTo: emojiSearchResultsView.topAnchor,
            constant: -KeyboardEmojiSearchGeometry.Measured.resultsGapBelowField
        ))

        if let cancelButtonWidthConstraint,
           let cancelButtonHeightConstraint,
           let settingsButtonWidthConstraint,
           let settingsButtonHeightConstraint,
           let capsLockButtonWidthConstraint,
           let capsLockButtonHeightConstraint {
            topRowAccessoryLayoutGeometry = KeyboardLayoutGeometry.TopRowAccessoryLayout(
                cancelButton: cancelButton,
                settingsButton: settingsButton,
                capsLockButton: capsLockButton,
                speakButton: speakButton,
                paragraphButton: paragraphButton,
                listsButton: listsButton,
                dictionaryButton: dictionaryButton,
                autoCapitalizationButton: autoCapitalizationButton,
                autoCorrectionButton: autoCorrectionButton,
                clipsButton: clipsButton,
                vibesButton: vibesButton,
                logoBarView: logoBarView,
                keyGridView: keyGridView,
                cancelButtonLeadingConstraint: cancelButtonLeadingConstraint,
                settingsButtonLeadingConstraint: settingsButtonLeadingConstraint,
                capsLockButtonTrailingConstraint: capsLockButtonTrailingConstraint,
                cancelButtonCenterYConstraint: cancelButtonCenterYConstraint,
                settingsButtonCenterYConstraint: settingsButtonCenterYConstraint,
                capsLockButtonCenterYConstraint: capsLockButtonCenterYConstraint,
                cancelButtonWidthConstraint: cancelButtonWidthConstraint,
                cancelButtonHeightConstraint: cancelButtonHeightConstraint,
                settingsButtonWidthConstraint: settingsButtonWidthConstraint,
                settingsButtonHeightConstraint: settingsButtonHeightConstraint,
                capsLockButtonWidthConstraint: capsLockButtonWidthConstraint,
                capsLockButtonHeightConstraint: capsLockButtonHeightConstraint
            )
        }
    }

}
