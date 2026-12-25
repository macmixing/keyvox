import AVFoundation
import KeyVoxCore
import KeyVoxEmoji
import KeyVoxKeyboardThemes
import KeyVoxPredictiveKeyboard
import KeyVoxStyleRewrite
import UIKit

final class KeyboardViewController: UIInputViewController {
    let ipcManager = KeyboardIPCManager()
    let capsLockStateStore = KeyboardCapsLockStateStore()
    let keypressHaptics = KeyboardKeypressHaptics()
    /// The tap felt on letter and character keys, the system keyboard's text input tap.
    let characterKeyHaptics = KeyboardKeypressHaptics(generator: KeyboardTextInputHapticPlayer())
    let interactionHaptics = KeyboardInteractionHaptics()
    let indicatorDriver = AudioIndicatorDriver()
    let appSettingsStore = KeyboardAppSettingsStore()
    let rescuedDictationStore = KeyboardRescuedDictationStore()
    let startRecordingURL = URL(string: "keyvoxios://record/start")
    let startTTSURL = URL(string: "keyvoxios://tts/start")
    let openDictionaryURL = URL(string: "keyvoxios://tab/dictionary")
    let openSettingsURL = URL(string: "keyvoxios://tab/settings")
    let openVibesURL = URL(string: "keyvoxios://vibes/open")
    let openVibesModelRecoveryURL = URL(string: "keyvoxios://vibes/model-recovery")
    let openSpeakSetupURL = URL(string: "keyvoxios://tts/setup")
    let delayedTranscriptionLandingHapticThreshold: TimeInterval = 1
    let dictionaryCasingStore = KeyboardDictionaryCasingStore()
    lazy var containingAppLauncher = KeyboardContainingAppLauncher(responderProvider: { [weak self] in
        self
    })
    lazy var textInputController = KeyboardTextInputController(
        documentProxy: KeyboardTextDocumentProxyAdapter(proxyProvider: { [weak self] in
            self?.textDocumentProxy
        }),
        emitKeypress: { [weak self] in
            self?.keypressHaptics.emitKeypressIfEnabled()
        },
        shouldPreserveLeadingCapitalization: { [weak self] text in
            self?.dictionaryCasingStore.shouldPreserveLeadingCapitalization(in: text) ?? false
        },
        isPeriodShortcutEnabled: { [weak self] in
            self?.typingTraits.allowsPeriodShortcut ?? true
        },
        // A swipe's word goes in before anything typed after it, and where it goes stays known.
        willEdit: { [weak self] in
            self?.finishPendingSwipe()
        },
        didEdit: { [weak self] in
            self?.predictionCoordinator.textWasEdited()
        }
    )
    /// The one connection to the Transcription AU extension, shared by dictation and by restyles
    /// made while the containing app's session is not running.
    lazy var transcriptionAUClient = KeyboardTranscriptionAUClient()
    lazy var dictationChangeController = KeyboardDictationChangeController(
        textInputController: textInputController,
        appSettingsStore: appSettingsStore,
        audioUnitClient: transcriptionAUClient
    )
    lazy var vibesHoldPreparation = KeyboardVibesHoldPreparation(
        scheduleAction: keyboardMainQueueScheduler,
        prepare: { [weak self] in
            self?.dictationChangeController.prepareLongPressChange()
        }
    )
    lazy var standaloneDictation = KeyboardStandaloneDictation(
        capture: KeyboardMicrophoneCapture(mount: { [weak self] captureView in
            guard let self else { return }
            self.view.addSubview(captureView)
            KeyboardPresentationViewRegistry.register(captureView, mountedBy: self)
        }, microphoneSelection: KeyboardMicrophoneSelection(
            prefersBuiltInMicrophone: { [appSettingsStore] in
                appSettingsStore.prefersBuiltInMicrophone
            }
        )),
        audioUnitClient: transcriptionAUClient,
        rescuedDictationStore: rescuedDictationStore,
        isAvailableProvider: { [weak self] in
            self?.hasFullAccess ?? false
        },
        selectedVibeIdentifierProvider: { [appSettingsStore] in
            appSettingsStore.selectedVibeStyle.styleIdentifier
        }
    )
    lazy var dictationController = KeyboardDictationController(
        ipcManager: ipcManager,
        standaloneDictation: standaloneDictation,
        scheduleAction: keyboardMainQueueScheduler,
        openContainingApp: { [weak self] url in
            self?.containingAppLauncher.open(url)
        },
        startRecordingURL: startRecordingURL
    )
    lazy var ttsController = KeyboardTTSController(
        ipcManager: ipcManager,
        scheduleAction: keyboardMainQueueScheduler,
        openContainingApp: { [weak self] url in
            self?.containingAppLauncher.open(url)
        },
        startTTSURL: startTTSURL,
        clipboardTextProvider: {
            UIPasteboard.general.string
        },
        selectedVoiceIDProvider: { [fileManager = FileManager.default] in
            let defaults = UserDefaults(suiteName: KeyVoxIPCBridge.appGroupID)
            let preferredVoiceID = defaults?.string(forKey: UserDefaultsKeys.ttsVoice)
            return KeyboardModelAvailability.resolvedTTSVoiceID(
                preferredVoiceID: preferredVoiceID,
                fileManager: fileManager
            ) ?? "alba"
        },
        requestWriter: { request in
            KeyVoxIPCBridge.writeTTSRequest(request)
        }
    )
    let letterCaseController = KeyboardLetterCaseController()
    var symbolPageReturnTracker = KeyboardSymbolPageReturnTracker()
    /// Whether the keyboard opened on the number page and the user has yet to tap ABC, which
    /// keeps symbols from returning to the letters.
    var holdsOpeningNumberPage = false
    /// Checked when the keyboard comes on screen; see `KeyboardInstalledModels`.
    var installedModels = KeyboardInstalledModels.check()
    lazy var predictionCoordinator = KeyboardPredictionCoordinator(
        memory: KeyboardTypingMemory.current.memory,
        textBeforeCursor: { [weak self] in self?.textDocumentProxy.documentContextBeforeInput },
        selectedText: { [weak self] in self?.textDocumentProxy.selectedText },
        textAfterCursor: { [weak self] in self?.textDocumentProxy.documentContextAfterInput },
        documentIdentifier: { [weak self] in
            self.flatMap { KeyboardDocumentIdentifier.read(from: $0.textDocumentProxy) }
        }
    )
    var typingTraits = KeyboardTypingTraits.standard
    /// Whether the keyboard appeared and has yet to read the field, which waits for the system to
    /// hand over the field's document state.
    var awaitsFieldState = false
    /// The user's KeyVox Dictionary, contact names, and text replacements, without what the
    /// keyboard learned from their typing.
    var userVocabulary = PersonalVocabulary.empty
    /// The system's names and text replacements, as last sent (`loadPersonalVocabulary`).
    var supplementaryLexicon: UILexicon?
    var primaryHeightConstraint: NSLayoutConstraint?
    var keyboardState: KeyboardState = .idle {
        didSet {
            updateTranscriptionLandingHapticStart(previousState: oldValue)
            updateUI()
        }
    }
    var symbolPage: KeyboardSymbolPage = .letters {
        didSet {
            if symbolPage.keepsToolbarRow(emojiPanel: emojiPanel)
                != oldValue.keepsToolbarRow(emojiPanel: emojiPanel) {
                updatePrimaryViewHeight()
            }
            updateUI()
        }
    }
    var keysMode: KeyboardKeysMode = .full {
        didSet {
            guard keysMode != oldValue else { return }
            updatePrimaryViewHeight()
            updateUI()
        }
    }
    /// Whether the screen is in landscape, read on each layout pass; keys are shorter there.
    var isLandscape = false {
        didSet {
            guard isLandscape != oldValue else { return }
            updatePrimaryViewHeight()
            updateUI()
        }
    }
    /// How much Display Zoom enlarges the keyboard, read on each layout pass; the keys' heights
    /// shrink by it so the keyboard takes the same part of the screen as with Display Zoom off.
    var displayZoom = KeyboardDisplayZoom.none {
        didSet {
            guard displayZoom != oldValue else { return }
            updatePrimaryViewHeight()
            updateUI()
        }
    }
    /// The kind of display the keyboard is on, read on each layout pass; keys are taller on an
    /// open foldable's inner display in landscape, and on iPad.
    var display = KeyboardDisplay.standard {
        didSet {
            guard display != oldValue else { return }
            // A numbers-only field moves between the number pad and the numbers page as the
            // keyboard moves between a display that shows the number pad and one that does not.
            if typingTraits.fieldKeys.numberPad != nil, display.showsNumberPad != oldValue.showsNumberPad {
                applyOpeningLayout(
                    prefersNumberPage: typingTraits.prefersNumberPage,
                    opensNumberPad: fieldOpensNumberPad
                )
            }
            updatePrimaryViewHeight()
            updateUI()
        }
    }
    /// The two-finger gesture whose change of split state is being shown, which the keys follow as
    /// they flip (`handleSplitGesture`).
    var splitGestureBeingShown: KeyboardSplitGesture?
    /// Whether the keys show the globe, read on each layout pass: the system shows none under the
    /// keyboard on an iPhone with a Home button.
    var showsNextKeyboardKey = false {
        didSet {
            guard showsNextKeyboardKey != oldValue else { return }
            updateUI()
        }
    }
    var isCapsLockEnabled = false {
        didSet {
            updateUI()
        }
    }
    /// Whether the focused field holds any letters, read only as the field is set up or its
    /// text changes. Until it does, the dictation tools show in place of suggestions.
    var fieldHasLetters = false {
        didSet {
            guard fieldHasLetters != oldValue else { return }
            updateUI()
        }
    }
    /// Whether the return key takes taps, read as the field is set up or its text changes: a field
    /// that turns the return key on only once it holds text greys it out while empty.
    var isReturnKeyEnabled = true {
        didSet {
            guard isReturnKeyEnabled != oldValue else { return }
            updateUI()
        }
    }
    /// What the emoji key opened: the emoji page in the key grid's place, or its search over the
    /// letter keys, which makes the keyboard taller; the toolbar offers no suggestions while either
    /// shows.
    var emojiPanel: KeyboardEmojiPanel = .closed {
        didSet {
            guard emojiPanel != oldValue else { return }
            // The emoji page shows at the full keyboard's size, even from Compact Keys.
            updatePrimaryViewHeight()
            updateUI()
        }
    }
    let starredClipsStore = KeyboardStarredClipsStore()
    /// Whether the Clips drawer shows in the keys' place (`KeyboardViewController+Clips`); the
    /// toolbar keeps its buttons, with the Clips button on, and offers no suggestions while it
    /// does.
    var isClipsDrawerOpen = false {
        didSet {
            guard isClipsDrawerOpen != oldValue else { return }
            // The drawer shows at the full keyboard's size, even from Compact Keys.
            updatePrimaryViewHeight()
            updateUI()
        }
    }
    /// What the emoji search searches for.
    var emojiSearchText = ""
    /// The emoji the search shows before anything is typed: the Frequently Used emoji as the page
    /// showed them when the search opened.
    var emojiSearchFrequentlyUsed: [Emoji] = []
    let emojiDeleteRepeatController = KeyboardDeleteRepeatController()
    let emojiFrequentlyUsedStore = KeyboardEmojiFrequentlyUsedStore()
    let emojiSkinToneStore = KeyboardEmojiSkinToneStore()
    /// Whether the last dictation is still as it landed, so the toolbar offers the dictation
    /// buttons, such as Vibes, to change it in place of suggestions.
    var isLastDictationUntouched = false {
        didSet {
            guard isLastDictationUntouched != oldValue else { return }
            updateUI()
        }
    }

    var rootContainerView: KeyboardRootView?
    var popupOverlayView: UIView?
    var fullAccessView: FullAccessView?
    var cursorTrackpadInteractor = KeyboardCursorTrackpadInteractor()
    /// The key grid owns whether the space bar is a trackpad, so the toolbar can never outlive it.
    var isTrackpadModeActive: Bool {
        rootContainerView?.keyGridView.spaceTrackpadController.isActive ?? false
    }
    var extensionHostIsActive = true
    var hostWillResignActiveObserver: NSObjectProtocol?
    var hostDidBecomeActiveObserver: NSObjectProtocol?
    var hasConfiguredControllerBindings = false
    var isPresentationBound = false
    /// Whether the suggestion bar is offering a rescued dictation in this presentation.
    var isShowingRescuedDictation = false
    /// Whether the offered rescued dictation has been on screen, which it must have been before
    /// typing or dismissing the keyboard stops offering it.
    var hasShownRescuedDictation = false
    var rescuedDictationObserver: NSObjectProtocol?
    var transcriptionLandingStartedAt: Date?

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        configureDictationBehavior()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureDictationBehavior()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        KeyboardEmojiGlyphRenderer.shared.purge()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.clipsToBounds = true
        configureTraitChangeObservation()
        configureHostLifecycleObservers()
        configureControllerBindingsIfNeeded()
        KeyboardTypingMemory.onCurrentLearnedVocabularyChange = { [weak self] in
            self?.learnedVocabularyDidChange()
        }
        KeyVoxIPCBridge.reportKeyboardOnboardingState(hasFullAccess: hasFullAccess)
        appSettingsStore.normalizeSelectedVibeIfNeeded()
        syncCapsLockState()
        dictationController.syncStateFromSharedState()
        ttsController.syncStateFromSharedState()
        updateUI()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        isLandscape = KeyboardScreenShape.isWide(view)
        display = KeyboardDisplay.resolve(in: traitCollection)
        displayZoom = KeyboardDisplayZoom.resolve(for: view.window?.windowScene?.screen)
        showsNextKeyboardKey = needsInputModeSwitchKey
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        extensionHostIsActive = true
        KeyboardTypingMemory.current.adoptResetIfNeeded()
        // Opens as the user's settings say until the field is read, which can still ask for 123.
        applyOpeningLayout(prefersNumberPage: appSettingsStore.opensOnNumberPage)
        // The field is read once the system hands over its document state, which it ends with
        // `textDidChange(_:)`: as a field connects, the system replaces the document state off
        // the main thread, frees the old one, and waits on the main thread to hand over the
        // new one, so a read before then, even on a later main-thread turn, can reach freed
        // memory.
        awaitsFieldState = true
        predictionCoordinator.leaveField()
        preparePresentationIfNeeded()
        adoptTypingLanguageSettings()
        installedModels = KeyboardInstalledModels.check()
        KeyVoxIPCBridge.reportKeyboardOnboardingState(hasFullAccess: hasFullAccess)
        configureDictationBehavior()
        rootContainerView?.keyGridView.resetInteractionState()
        appSettingsStore.normalizeSelectedVibeIfNeeded()
        configurePrimaryViewHeight()
        syncCapsLockState()
        dictationController.syncStateFromSharedState()
        ttsController.syncStateFromSharedState()
        updateUI()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        KeyVoxIPCBridge.reportKeyboardOnboardingPresentation()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        if awaitsFieldState, isPresentationBound {
            awaitsFieldState = false
            prepareTypingForCurrentField()
            return
        }
        handleTypingContextChange()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        handleTypingContextChange()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // The system keyboard ends its emoji search when it goes away.
        leaveEmojiSearch()
        leaveClipsDrawer()
        guard extensionHostIsActive else { return }
        // The field is read again only once the next appearance's field state is handed over.
        predictionCoordinator.leaveField()
        deactivatePresentationBindings()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        rootContainerView?.keyGridView.resetInteractionState()
        if extensionHostIsActive {
            resetCapsLockStateIfNeeded()
            deactivatePresentationBindings()
        }
    }

    deinit {
        removeRescuedDictationObserver()
        stopPresentationUpdates()
        emojiDeleteRepeatController.cancel()
        removeHostLifecycleObservers()
    }

    private func configureDictationBehavior() {
        hasDictationKey = true
    }

    func configurePrimaryViewHeight() {
        primaryHeightConstraint?.isActive = false
        primaryHeightConstraint = nil

        for constraint in view.constraints where constraint.firstAttribute == .height {
            view.removeConstraint(constraint)
        }

        let heightConstraint = view.heightAnchor.constraint(equalToConstant: keyboardHeight)
        heightConstraint.priority = .required - 1
        heightConstraint.isActive = true
        primaryHeightConstraint = heightConstraint
    }

    private func updatePrimaryViewHeight() {
        guard let primaryHeightConstraint else { return }
        primaryHeightConstraint.constant = keyboardHeight
        view.setNeedsLayout()
    }

    /// The keys mode the keyboard lays out in: full while the emoji page, its search, or the Clips
    /// drawer shows, Compact Keys staying the user's mode underneath to return to.
    private var layoutKeysMode: KeyboardKeysMode {
        emojiPanel == .closed && isClipsDrawerOpen == false ? keysMode : .full
    }

    /// The keyboard's height, taller by the search results while searching emoji, and shorter by
    /// the toolbar's row on the number pad while the emoji page is closed.
    private var keyboardHeight: CGFloat {
        layoutKeysMode.keyboardHeight(
            isLandscape: isLandscape,
            display: display,
            zoom: displayZoom,
            showsToolbar: symbolPage.keepsToolbarRow(emojiPanel: emojiPanel)
        )
            + (emojiPanel == .searching ? KeyboardEmojiSearchGeometry.addedKeyboardHeight(sizeScale: displayZoom.sizeScale) : 0)
    }

    private func configureTraitChangeObservation() {
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _: UITraitCollection) in
            self.updateUI()
        }
    }

    private func configureControllerBindingsIfNeeded() {
        guard hasConfiguredControllerBindings == false else { return }
        hasConfiguredControllerBindings = true

        dictationController.onStateChange = { [weak self] state in
            self?.keyboardState = state
        }
        ttsController.onStateChange = { [weak self] state in
            guard let self else { return }
            let isPresentingTTS = state == .preparingPlayback || state.isTTSPlaybackActive
            let wasPresentingTTS = self.keyboardState == .preparingPlayback
                || self.keyboardState.isTTSPlaybackActive
            guard isPresentingTTS || wasPresentingTTS else { return }
            self.keyboardState = state
        }
        dictationController.onTranscriptionReady = { [weak self] text in
            self?.handleTranscriptionReady(text)
        }
    }

    func updateUI() {
        applyKeyboardTheme()
        if appSettingsStore.isCompactKeysEnabled == false {
            if appSettingsStore.isCompactKeysActive {
                appSettingsStore.setCompactKeysActive(false)
            }
            if keysMode == .compact {
                keysMode = .full
                return
            }
        }
        if appSettingsStore.isEmojiKeyboardEnabled == false, emojiPanel != .closed {
            emojiPanel = .closed
            return
        }

        defer {
            indicatorDriver.phase = keyboardState.indicatorPhase
            indicatorDriver.isPlaybackActive = keyboardState.isTTSPlaybackActive
        }
        guard isPresentationBound else { return }
        let toolbarMode = currentToolbarMode()
        rootContainerView?.emojiPageView.returnKey = emojiPageReturnKey
        updateSwipeTyping()
        rootContainerView?.apply(
            state: keyboardState,
            symbolPage: symbolPage,
            keysMode: layoutKeysMode,
            isLandscape: isLandscape,
            display: display,
            displayZoom: displayZoom,
            split: splitState,
            splitGesture: splitGestureBeingShown,
            offersPredictions: typingTraits.showsSuggestions && fieldHasLetters && isLastDictationUntouched == false
                && emojiPanel == .closed && isClipsDrawerOpen == false,
            showsRescuedDictation: isShowingRescuedDictation && emojiPanel == .closed && isClipsDrawerOpen == false,
            isCapsLockEnabled: isCapsLockEnabled,
            isDictationCapsApplied: dictationChangeController.displayedCapsTransformApplied,
            isDictationCapsUppercase: dictationChangeController.displayedCapsTextIsUppercase,
            displayedVibeTitle: dictationChangeController.displayedVibeTitle,
            displayedVibeStyle: dictationChangeController.displayedVibeStyle,
            isDisplayedVibeApplied: dictationChangeController.isDisplayedVibeAppliedToCurrentInsertion,
            isVibesAvailable: appSettingsStore.isVibesAvailable,
            isAutoParagraphsEnabled: dictationChangeController.displayedAutoParagraphsEnabled,
            isListFormattingEnabled: dictationChangeController.displayedListFormattingEnabled,
            isAutoCapitalizationEnabled: appSettingsStore.isAutoCapitalizationEnabled,
            isAutoCorrectionEnabled: appSettingsStore.isAutoCorrectionEnabled,
            isLeftHandedLayoutEnabled: appSettingsStore.isLeftHandedKeyboardLayoutEnabled,
            toolbarLayout: appSettingsStore.toolbarLayout,
            toolbarMode: toolbarMode,
            emojiPanel: emojiPanel,
            isClipsDrawerOpen: isClipsDrawerOpen,
            // Compact Keys change to the full keyboard's layout under the drawer, which a flip
            // cannot follow.
            flipsKeysForClipsDrawer: keysMode == .full,
            showsEmojiKey: appSettingsStore.isEmojiKeyboardEnabled,
            showsNextKeyboardKey: showsNextKeyboardKey,
            fieldKeys: typingTraits.fieldKeys,
            isReturnKeyEnabled: isReturnKeyEnabled,
            hasCompletedOnboarding: appSettingsStore.hasCompletedOnboarding,
            isTrackpadModeActive: isTrackpadModeActive
        )
        applyLetterCase()
        noteRescuedDictationVisibility()
        if toolbarMode != .fullAccessWarning {
            setFullAccessInstructionsPresented(false)
        }
    }

    /// Hands the chosen theme to every view below the keyboard, which recolor themselves with it.
    private func applyKeyboardTheme() {
        let theme = appSettingsStore.keyboardTheme
        guard traitCollection.keyboardTheme != theme else { return }
        traitOverrides.keyboardTheme = theme
    }

    private func currentToolbarMode() -> KeyboardToolbarMode {
        KeyboardToolbarMode.resolve(
            modelAvailability: installedModels.dictation,
            hasFullAccess: hasFullAccess,
            hasMicrophonePermission: hasMicrophonePermission
        )
    }

    func ensureFullAccessView() -> FullAccessView {
        if let fullAccessView {
            return fullAccessView
        }

        let fullAccessView = FullAccessView()
        fullAccessView.translatesAutoresizingMaskIntoConstraints = false
        fullAccessView.isHidden = true
        fullAccessView.onBack = { [weak self] in
            self?.setFullAccessInstructionsPresented(false)
        }

        view.addSubview(fullAccessView)
        NSLayoutConstraint.activate([
            fullAccessView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            fullAccessView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            fullAccessView.topAnchor.constraint(equalTo: view.topAnchor),
            fullAccessView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        self.fullAccessView = fullAccessView
        KeyboardPresentationViewRegistry.register(fullAccessView, mountedBy: self)
        return fullAccessView
    }

    private var hasMicrophonePermission: Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return true
        case .undetermined, .denied:
            return false
        @unknown default:
            return false
        }
    }

    func setFullAccessInstructionsPresented(_ isPresented: Bool) {
        let showsInstructions = isPresentationBound && isPresented
        if showsInstructions {
            ensureFullAccessView().isHidden = false
        } else {
            fullAccessView?.isHidden = true
        }
        let hidesKeyboard = !isPresentationBound || showsInstructions
        rootContainerView?.isHidden = hidesKeyboard
        popupOverlayView?.isHidden = hidesKeyboard
    }

    @objc
    func handleCancelTap() {
        interactionHaptics.emitWarningIfEnabled()
        if keyboardState.isTTSPlaybackActive {
            ttsController.handleStopPlaybackTap()
            return
        }

        dictationController.handleCancelTap()
    }

    @objc
    func handleCapsLockTap() {
        isCapsLockEnabled = capsLockStateStore.toggle()
        interactionHaptics.emitLightIfEnabled()
    }

    @objc
    func handleCapsLockLongPress(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        handleDictationChangeResult(dictationChangeController.applyCapsLongPressChange())
    }

    @objc
    func handleMicTap() {
        // A dictation waits until a restyle or other change to the latest one has landed.
        guard !dictationChangeController.isApplyingChange else { return }
        finishPendingSwipe()
        endSwipedWordDeletion()
        interactionHaptics.emitMediumIfEnabled()
        switch keyboardState {
        case .speaking, .pausedSpeaking:
            ttsController.handlePlaybackControlTap()
        case .idle, .waitingForApp, .startingDictation, .dictationStartFailed, .preparingPlayback, .recording, .transcribing:
            dictationController.handleMicTap()
        }
    }

    @objc
    func handleSpeakTap() {
        guard keyboardState != .waitingForApp,
              keyboardState != .startingDictation,
              keyboardState != .recording,
              keyboardState != .transcribing else { return }
        interactionHaptics.emitMediumIfEnabled()
        guard installedModels.isTTSReady else {
            containingAppLauncher.open(openSpeakSetupURL)
            return
        }
        ttsController.handleSpeakTap()
    }

    @objc
    func handleVibesTap() {
        guard appSettingsStore.isVibesAvailable else { return }
        guard appSettingsStore.isVibesAIInstalled else {
            _ = appSettingsStore.advanceSelectedVibe()
            interactionHaptics.emitMediumIfEnabled()
            containingAppLauncher.open(openVibesModelRecoveryURL)
            updateUI()
            return
        }

        guard appSettingsStore.canUseVibes else {
            interactionHaptics.emitMediumIfEnabled()
            containingAppLauncher.open(openVibesURL)
            return
        }

        _ = appSettingsStore.advanceSelectedVibe()
        dictationChangeController.showSelectedVibePreference()
        interactionHaptics.emitLightIfEnabled()
        updateUI()
    }

    @objc
    func handleParagraphsTap() {
        guard dictationChangeController.hasActiveDeterministicTransform(.paragraphs) == false else {
            updateUI()
            return
        }

        _ = appSettingsStore.toggleAutoParagraphs()
        interactionHaptics.emitLightIfEnabled()
        updateUI()
    }

    @objc
    func handleListsTap() {
        guard dictationChangeController.hasActiveDeterministicTransform(.lists) == false else {
            updateUI()
            return
        }

        _ = appSettingsStore.toggleListFormatting()
        interactionHaptics.emitLightIfEnabled()
        updateUI()
    }

    @objc
    func handleAutoCapitalizationTap() {
        _ = appSettingsStore.toggleAutoCapitalization()
        interactionHaptics.emitLightIfEnabled()
        refreshTypingTraitsForSettingChange()
        updateUI()
    }

    @objc
    func handleAutoCorrectionTap() {
        _ = appSettingsStore.toggleAutoCorrection()
        interactionHaptics.emitLightIfEnabled()
        refreshTypingTraitsForSettingChange()
        updateUI()
    }

    @objc
    func handleDictionaryTap() {
        interactionHaptics.emitMediumIfEnabled()
        containingAppLauncher.open(openDictionaryURL)
    }

    @objc
    func handleSettingsTap() {
        interactionHaptics.emitMediumIfEnabled()
        containingAppLauncher.open(openSettingsURL)
    }

    @objc
    func handleVibesTouchBegan() {
        vibesHoldPreparation.touchBegan()
    }

    @objc
    func handleVibesTouchEnded() {
        vibesHoldPreparation.touchEnded()
    }

    @objc
    func handleVibesLongPress(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let didApply = await self.dictationChangeController.applyLongPressChange(
                onProcessingStart: { [weak self] in
                    self?.handleDictationChangeProcessingStart()
                },
                onProcessingEnd: { [weak self] in
                    self?.handleDictationChangeProcessingEnd()
                }
            )
            self.handleDictationChangeResult(didApply)
        }
    }

    @objc
    func handleParagraphsLongPress(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let didApply = await self.dictationChangeController.applyDeterministicLongPressChange(
                .paragraphs,
                onProcessingStart: { [weak self] in
                    self?.handleDictationChangeProcessingStart()
                },
                onProcessingEnd: { [weak self] in
                    self?.handleDictationChangeProcessingEnd()
                }
            )
            self.handleDictationChangeResult(didApply)
        }
    }

    @objc
    func handleListsLongPress(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let didApply = await self.dictationChangeController.applyDeterministicLongPressChange(
                .lists,
                onProcessingStart: { [weak self] in
                    self?.handleDictationChangeProcessingStart()
                },
                onProcessingEnd: { [weak self] in
                    self?.handleDictationChangeProcessingEnd()
                }
            )
            self.handleDictationChangeResult(didApply)
        }
    }

    @objc
    func handleFullAccessInfoTap() {
        setFullAccessInstructionsPresented(true)
    }

    @discardableResult
    func handleCompactKeysRequest() -> Bool {
        guard appSettingsStore.isCompactKeysEnabled,
              keysMode == .full,
              symbolPage == .primary,
              emojiPanel != .searching else {
            return false
        }

        appSettingsStore.setCompactKeysActive(true)
        keysMode = .compact
        interactionHaptics.emitSuccessIfEnabled()
        return true
    }

    @discardableResult
    func handleKeyActivation(_ keyActivation: KeyboardKeyActivation) -> Bool {
        finishPendingSwipe()
        if emojiPanel == .searching, let handled = handleEmojiSearchActivation(keyActivation) {
            return handled
        }
        let activation = resolveContestedTap(keyActivation)
        let kind = activation.kind
        if kind != .delete {
            endSwipedWordDeletion()
        }
        if kind.editsText {
            dismissRescuedDictation()
        }
        if kind == .emoji {
            openEmojiPage()
            return true
        }
        if kind == .restoreFullKeyboard {
            guard keysMode == .compact else { return false }
            appSettingsStore.setCompactKeysActive(false)
            keysMode = .full
            interactionHaptics.emitMediumIfEnabled()
            return true
        }
        // ABC shows the full letter keys without turning Compact Keys off, so 123 returns to them.
        if kind == .abc, keysMode == .compact {
            keysMode = .full
        }
        if kind == .abc {
            holdsOpeningNumberPage = false
        }
        if kind == .numberSymbols, symbolPage == .letters, emojiPanel != .searching,
           KeyboardKeysMode.resolve(
               isCompactKeysEnabled: appSettingsStore.isCompactKeysEnabled,
               isCompactKeysActive: appSettingsStore.isCompactKeysActive
           ) == .compact {
            keysMode = .compact
        }
        updateSymbolPage(for: kind)
        if let handled = handleTypingActivation(activation) {
            return handled
        }

        var updatedSymbolPage = symbolPage
        let didHandle = textInputController.handleKeyActivation(
            kind,
            typesExactly: activation.isHeldKeyChoice,
            // The delete key's press plays its haptic when the finger lifts; repeats play theirs now.
            emitsKeypress: kind != .delete || activation.isRepeat,
            symbolPage: &updatedSymbolPage
        )
        // Setting the page redraws the whole keyboard, so only a key that changed it sets it.
        if updatedSymbolPage != symbolPage {
            symbolPage = updatedSymbolPage
        }
        if didHandle {
            recordTypedCharacter(activation)
            handleTypingContextChange()
        }
        return didHandle
    }

    func handleSpaceTrackpadEvent(_ event: KeyboardSpaceTrackpadEvent) {
        switch event {
        case .began:
            cursorTrackpadInteractor.begin()
            updateUI()
        case let .moved(delta, timestamp):
            cursorTrackpadInteractor.handleMovement(
                delta: delta,
                timestamp: timestamp,
                adjustCursor: { [weak self] offset in
                    self?.textInputController.adjustCursorPosition(by: offset)
                }
            )
            handleTypingContextChange()
        case .ended, .cancelled:
            cursorTrackpadInteractor.end()
            updateUI()
        }
    }

    func syncCapsLockState() {
        isCapsLockEnabled = capsLockStateStore.isEnabled
    }

    private func resetCapsLockStateIfNeeded() {
        guard isCapsLockEnabled else { return }
        capsLockStateStore.setEnabled(false)
        isCapsLockEnabled = false
    }

    private func handleTranscriptionReady(_ text: String) {
        insertDictation(
            text,
            artifactID: KeyVoxIPCBridge.latestTranscriptionID(),
            styleIdentifier: KeyVoxIPCBridge.latestTranscriptionStyleIdentifier()
        )
    }

    /// Inserts a dictation's transcript and records it for the keyboard's dictation controls.
    func insertDictation(_ text: String, artifactID: UUID?, styleIdentifier: String?) {
        guard let insertion = textInputController.insertTranscriptionWithResult(text) else {
            return
        }

        dictationChangeController.recordInsertedDictation(
            insertion,
            artifactID: artifactID,
            styleIdentifier: styleIdentifier
        )
        handleTypingContextChange()
        emitDelayedTranscriptionLandingHapticIfNeeded()
    }

    func updateActiveInsertionVisualState() {
        rootContainerView?.vibesButton.title = dictationChangeController.displayedVibeTitle
        rootContainerView?.vibesButton.displayedVibeStyle = dictationChangeController.displayedVibeStyle
        rootContainerView?.vibesButton.isDisplayedVibeApplied = dictationChangeController.isDisplayedVibeAppliedToCurrentInsertion
        rootContainerView?.capsLockButton.isDictationCapsApplied = dictationChangeController.displayedCapsTransformApplied
        rootContainerView?.capsLockButton.isDictationCapsUppercase = dictationChangeController.displayedCapsTextIsUppercase
        rootContainerView?.paragraphButton.isOn = dictationChangeController.displayedAutoParagraphsEnabled
        rootContainerView?.listsButton.isOn = dictationChangeController.displayedListFormattingEnabled
    }

    private func handleDictationChangeProcessingStart() {
        interactionHaptics.emitMediumIfEnabled()
        indicatorDriver.phase = .processing
        rootContainerView?.logoBarView.applyIndicatorPhase(.processing)
    }

    private func handleDictationChangeProcessingEnd() {
        let phase = keyboardState.indicatorPhase
        indicatorDriver.phase = phase
        rootContainerView?.logoBarView.applyIndicatorPhase(phase)
    }

    private func handleDictationChangeResult(_ didApply: Bool) {
        if didApply {
            updateUI()
            interactionHaptics.emitSuccessIfEnabled()
        } else {
            interactionHaptics.emitMediumIfEnabled()
        }
        // A change that could not apply stops tracking the dictation.
        isLastDictationUntouched = dictationChangeController.hasActiveUntouchedInsertion
    }

    private func updateTranscriptionLandingHapticStart(previousState: KeyboardState) {
        if keyboardState == .transcribing {
            if previousState != .transcribing {
                transcriptionLandingStartedAt = Date()
            }
            return
        }

        if previousState == .transcribing {
            transcriptionLandingStartedAt = nil
        }
    }

    private func emitDelayedTranscriptionLandingHapticIfNeeded() {
        guard let transcriptionLandingStartedAt else { return }
        self.transcriptionLandingStartedAt = nil

        guard Date().timeIntervalSince(transcriptionLandingStartedAt) > delayedTranscriptionLandingHapticThreshold else {
            return
        }

        interactionHaptics.emitMediumIfEnabled()
    }
}
