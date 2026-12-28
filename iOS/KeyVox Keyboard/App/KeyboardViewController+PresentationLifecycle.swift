import Foundation
import KeyVoxPredictiveKeyboard
import UIKit

extension KeyboardViewController {
    func preparePresentationIfNeeded() {
        KeyboardPresentationViewRegistry.removeViewsOfReleasedControllers()
        ensurePresentationViews()
        activatePresentationBindingsIfNeeded()
    }

    func ensurePresentationViews() {
        guard rootContainerView == nil else { return }

        let rootView = KeyboardRootView()
        rootView.translatesAutoresizingMaskIntoConstraints = false

        let popupOverlayView = UIView()
        popupOverlayView.translatesAutoresizingMaskIntoConstraints = false
        popupOverlayView.backgroundColor = .clear
        popupOverlayView.isUserInteractionEnabled = false
        popupOverlayView.clipsToBounds = false

        view.addSubview(rootView)
        view.addSubview(popupOverlayView)

        NSLayoutConstraint.activate([
            rootView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            rootView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            rootView.topAnchor.constraint(equalTo: view.topAnchor),
            rootView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            popupOverlayView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            popupOverlayView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            popupOverlayView.topAnchor.constraint(equalTo: view.topAnchor),
            popupOverlayView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        self.rootContainerView = rootView
        self.popupOverlayView = popupOverlayView
        KeyboardPresentationViewRegistry.register(rootView, mountedBy: self)
        KeyboardPresentationViewRegistry.register(popupOverlayView, mountedBy: self)
    }

    func activatePresentationBindingsIfNeeded() {
        guard isPresentationBound == false,
              let rootContainerView,
              let popupOverlayView else { return }

        rootContainerView.suggestionBarView.apply(.empty)
        rootContainerView.emojiPageView.resetScrollPosition()
        fullAccessView?.resetScrollPosition()

        rootContainerView.settingsButton.addTarget(self, action: #selector(handleSettingsTap), for: .touchUpInside)
        rootContainerView.cancelButton.addTarget(self, action: #selector(handleCancelTap), for: .touchUpInside)
        rootContainerView.capsLockButton.addTarget(self, action: #selector(handleCapsLockTap), for: .touchUpInside)
        let capsLongPressRecognizer = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleCapsLockLongPress(_:))
        )
        capsLongPressRecognizer.cancelsTouchesInView = true
        rootContainerView.capsLockButton.addGestureRecognizer(capsLongPressRecognizer)
        rootContainerView.paragraphButton.addTarget(self, action: #selector(handleParagraphsTap), for: .touchUpInside)
        rootContainerView.listsButton.addTarget(self, action: #selector(handleListsTap), for: .touchUpInside)
        rootContainerView.autoCapitalizationButton.addTarget(self, action: #selector(handleAutoCapitalizationTap), for: .touchUpInside)
        rootContainerView.autoCorrectionButton.addTarget(self, action: #selector(handleAutoCorrectionTap), for: .touchUpInside)
        rootContainerView.dictionaryButton.addTarget(self, action: #selector(handleDictionaryTap), for: .touchUpInside)
        rootContainerView.clipsButton.addTarget(self, action: #selector(handleClipsTap), for: .touchUpInside)
        let clipsLongPressRecognizer = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleClipsLongPress(_:))
        )
        clipsLongPressRecognizer.cancelsTouchesInView = true
        rootContainerView.clipsButton.addGestureRecognizer(clipsLongPressRecognizer)
        rootContainerView.vibesButton.addTarget(self, action: #selector(handleVibesTap), for: .touchUpInside)
        let paragraphsLongPressRecognizer = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleParagraphsLongPress(_:))
        )
        paragraphsLongPressRecognizer.cancelsTouchesInView = true
        rootContainerView.paragraphButton.addGestureRecognizer(paragraphsLongPressRecognizer)
        let listsLongPressRecognizer = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleListsLongPress(_:))
        )
        listsLongPressRecognizer.cancelsTouchesInView = true
        rootContainerView.listsButton.addGestureRecognizer(listsLongPressRecognizer)
        let vibesLongPressRecognizer = UILongPressGestureRecognizer(
            target: self,
            action: #selector(handleVibesLongPress(_:))
        )
        vibesLongPressRecognizer.cancelsTouchesInView = true
        rootContainerView.vibesButton.addGestureRecognizer(vibesLongPressRecognizer)
        rootContainerView.speakButton.addTarget(self, action: #selector(handleSpeakTap), for: .touchUpInside)
        rootContainerView.logoBarView.addTarget(self, action: #selector(handleMicTap), for: .touchUpInside)
        rootContainerView.fullAccessInfoButton.addTarget(self, action: #selector(handleFullAccessInfoTap), for: .touchUpInside)
        rootContainerView.keyGridView.onKeyActivated = { [weak self] activation in
            self?.handleKeyActivation(activation) ?? false
        }
        configureEmojiPage(in: rootContainerView)
        configureEmojiSearch(in: rootContainerView)
        configureClipsDrawer(in: rootContainerView)
        rootContainerView.keyGridView.onDeleteWords = { [weak self] count in
            self?.handleDeleteWords(count) ?? false
        }
        rootContainerView.keyGridView.onCharacterKeyTyped = { [weak self] in
            self?.characterKeyHaptics.emitKeypressIfEnabled()
        }
        rootContainerView.keyGridView.onHeldKeyPopupOpened = { [weak self] in
            self?.characterKeyHaptics.emitKeypressIfEnabled()
        }
        rootContainerView.keyGridView.onDeleteKeyUp = { [weak self] in
            self?.keypressHaptics.emitKeypressIfEnabled()
        }
        rootContainerView.keyGridView.onKeyTouchDown = { [weak self] activation in
            self?.prepareContestedTap(activation)
        }
        rootContainerView.keyGridView.onNextKeyboardTouch = { [weak self] touchView, event in
            self?.handleInputModeList(from: touchView, with: event)
        }
        rootContainerView.keyGridView.onCharacterGeometryChange = { [weak self] geometry, spaceBars, size in
            self?.predictionCoordinator.updateGeometry(geometry, spaceBars: spaceBars, keyboardSize: size)
        }
        rootContainerView.keyGridView.onSwipeEnded = { [weak self] path, heldPlace in
            self?.handleSwipe(path, heldSince: heldPlace)
        }
        rootContainerView.keyGridView.swipePlace = { [weak self] in
            self?.heldSwipePlace()
        }
        updateSwipeTyping()
        rootContainerView.suggestionBarView.onItemSelected = { [weak self] item in
            self?.handleSuggestionSelected(item)
        }
        rootContainerView.suggestionBarView.onItemLongPressed = { [weak self] item in
            self?.handleSuggestionLongPressed(item)
        }
        rootContainerView.suggestionBarView.onRescuedDictationSelected = { [weak self] in
            self?.handleRescuedDictationSelected()
        }
        predictionCoordinator.onBarChange = { [weak self] bar in
            self?.rootContainerView?.suggestionBarView.apply(bar)
        }
        rootContainerView.keyGridView.onCompactKeysRequested = { [weak self] in
            self?.handleCompactKeysRequest() ?? false
        }
        rootContainerView.keyGridView.onSplitGesture = { [weak self] gesture in
            self?.handleSplitGesture(gesture)
        }
        rootContainerView.keyGridView.onSpaceTrackpadEvent = { [weak self] event in
            self?.handleSpaceTrackpadEvent(event)
        }
        rootContainerView.keyGridView.onSpaceLanguageSlide = { [weak self] offset in
            self?.switchTypingLanguage(by: offset)
        }
        rootContainerView.keyGridView.setPopupContainerView(popupOverlayView)

        indicatorDriver.sampleProvider = { [weak self] in
            self?.standaloneDictation.currentAudioIndicatorSample
                ?? self?.ipcManager.currentAudioIndicatorSample()
        }
        indicatorDriver.onUpdate = { [weak self] timelineState in
            guard let self else { return }
            self.rootContainerView?.logoBarView.applyTimelineState(timelineState)
            self.rootContainerView?.logoBarView.applyPlaybackProgress(self.ipcManager.currentTTSPlaybackProgress())
        }
        indicatorDriver.attach(to: rootContainerView.logoBarView)

        dictationController.registerObservers()
        isPresentationBound = true
        startOfferingRescuedDictation()
        setFullAccessInstructionsPresented(false)
    }

    func deactivatePresentationBindings() {
        guard isPresentationBound else { return }
        stopOfferingRescuedDictation()

        stopPresentationUpdates()
        indicatorDriver.sampleProvider = nil
        indicatorDriver.onUpdate = nil
        predictionCoordinator.onBarChange = nil
        predictionCoordinator.clearBar()
        rootContainerView?.logoBarView.applyPlaybackProgress(0)

        if let rootContainerView {
            rootContainerView.settingsButton.removeTarget(self, action: #selector(handleSettingsTap), for: .touchUpInside)
            rootContainerView.cancelButton.removeTarget(self, action: #selector(handleCancelTap), for: .touchUpInside)
            rootContainerView.capsLockButton.removeTarget(self, action: #selector(handleCapsLockTap), for: .touchUpInside)
            rootContainerView.capsLockButton.gestureRecognizers?.forEach {
                rootContainerView.capsLockButton.removeGestureRecognizer($0)
            }
            rootContainerView.paragraphButton.removeTarget(self, action: #selector(handleParagraphsTap), for: .touchUpInside)
            rootContainerView.listsButton.removeTarget(self, action: #selector(handleListsTap), for: .touchUpInside)
            rootContainerView.paragraphButton.gestureRecognizers?.forEach {
                rootContainerView.paragraphButton.removeGestureRecognizer($0)
            }
            rootContainerView.listsButton.gestureRecognizers?.forEach {
                rootContainerView.listsButton.removeGestureRecognizer($0)
            }
            rootContainerView.autoCapitalizationButton.removeTarget(self, action: #selector(handleAutoCapitalizationTap), for: .touchUpInside)
            rootContainerView.autoCorrectionButton.removeTarget(self, action: #selector(handleAutoCorrectionTap), for: .touchUpInside)
            rootContainerView.dictionaryButton.removeTarget(self, action: #selector(handleDictionaryTap), for: .touchUpInside)
            rootContainerView.clipsButton.removeTarget(self, action: #selector(handleClipsTap), for: .touchUpInside)
            rootContainerView.clipsButton.gestureRecognizers?.forEach {
                rootContainerView.clipsButton.removeGestureRecognizer($0)
            }
            rootContainerView.vibesButton.removeTarget(self, action: #selector(handleVibesTap), for: .touchUpInside)
            rootContainerView.vibesButton.gestureRecognizers?.forEach {
                rootContainerView.vibesButton.removeGestureRecognizer($0)
            }
            rootContainerView.speakButton.removeTarget(self, action: #selector(handleSpeakTap), for: .touchUpInside)
            rootContainerView.logoBarView.removeTarget(self, action: #selector(handleMicTap), for: .touchUpInside)
            rootContainerView.fullAccessInfoButton.removeTarget(self, action: #selector(handleFullAccessInfoTap), for: .touchUpInside)
            rootContainerView.keyGridView.onKeyActivated = nil
            unconfigureEmojiPage(rootContainerView.emojiPageView)
            unconfigureEmojiSearch(in: rootContainerView)
            unconfigureClipsDrawer(rootContainerView.clipsDrawerView)
            rootContainerView.keyGridView.onDeleteWords = nil
            rootContainerView.keyGridView.onCharacterKeyTyped = nil
            rootContainerView.keyGridView.onHeldKeyPopupOpened = nil
            rootContainerView.keyGridView.onDeleteKeyUp = nil
            rootContainerView.keyGridView.onKeyTouchDown = nil
            rootContainerView.keyGridView.onNextKeyboardTouch = nil
            rootContainerView.keyGridView.onCharacterGeometryChange = nil
            rootContainerView.keyGridView.onSwipeEnded = nil
            rootContainerView.keyGridView.swipePlace = nil
            rootContainerView.suggestionBarView.onItemSelected = nil
            rootContainerView.suggestionBarView.onItemLongPressed = nil
            rootContainerView.suggestionBarView.onRescuedDictationSelected = nil
            rootContainerView.keyGridView.onCompactKeysRequested = nil
            rootContainerView.keyGridView.onSplitGesture = nil
            rootContainerView.keyGridView.onSpaceTrackpadEvent = nil
            rootContainerView.keyGridView.onSpaceLanguageSlide = nil
            rootContainerView.keyGridView.setPopupContainerView(nil)
            rootContainerView.keyGridView.resetInteractionState()
        }

        // Removing these views while the keyboard is dismissed crashed inside Auto Layout, so they
        // stay mounted through dismissal. Once this controller is released and they are off screen,
        // the next keyboard to appear removes them (`KeyboardPresentationViewRegistry`).
        isPresentationBound = false
        setFullAccessInstructionsPresented(false)
    }

    /// Lets go of the views, the microphone's web view, the prediction engines, and the vocabulary
    /// of a keyboard that is off screen. Should the system show it again, it is set up as a new one.
    func releasePresentation() {
        // The keyboard now on screen may be offering the kept dictation, which stays its to clear.
        hasShownRescuedDictation = false
        deactivatePresentationBindings()
        for presentationView in [rootContainerView, popupOverlayView, fullAccessView] {
            presentationView?.removeFromSuperview()
        }
        rootContainerView = nil
        popupOverlayView = nil
        fullAccessView = nil
        standaloneDictation.releaseCapture()
        predictionCoordinator.releaseEngines()
        userVocabulary = .empty
        supplementaryLexicon = nil
    }

    func stopPresentationUpdates() {
        guard isPresentationBound else { return }
        indicatorDriver.detach()
        dictationController.unregisterObservers()
    }

    func configureHostLifecycleObservers() {
        guard hostWillResignActiveObserver == nil, hostDidBecomeActiveObserver == nil else { return }

        hostWillResignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSExtensionHostWillResignActive,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self, self.isAboutOwnHost(notification) else { return }
            self.extensionHostIsActive = false
            self.rootContainerView?.keyGridView.resetInteractionState()
            self.dictationController.endStandaloneRecordingForHostLeaving()
        }

        hostDidBecomeActiveObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSExtensionHostDidBecomeActive,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self, self.isAboutOwnHost(notification) else { return }
            self.extensionHostIsActive = true
            KeyboardTypingMemory.current.adoptResetIfNeeded()
            self.preparePresentationIfNeeded()
            self.reloadClipsDrawerIfOpen()
            self.adoptTypingLanguageSettings()
            self.installedModels = KeyboardInstalledModels.check()
            self.configurePrimaryViewHeight()
            self.syncCapsLockState()
            // The keys were reset as the host left; a finger already back on them is a real press.
            self.dictationController.syncStateFromSharedState()
            self.ttsController.syncStateFromSharedState()
            KeyVoxIPCBridge.reportKeyboardOnboardingState(hasFullAccess: self.hasFullAccess)
            KeyVoxIPCBridge.reportKeyboardOnboardingPresentation()
            self.updateUI()
        }
    }

    /// Every app's keyboard runs in one process, where each hears about every app; the notification
    /// carries the context of the keyboard whose app it is about.
    private func isAboutOwnHost(_ notification: Notification) -> Bool {
        notification.object as AnyObject? === extensionContext
    }

    func removeHostLifecycleObservers() {
        if let hostWillResignActiveObserver {
            NotificationCenter.default.removeObserver(hostWillResignActiveObserver)
            self.hostWillResignActiveObserver = nil
        }

        if let hostDidBecomeActiveObserver {
            NotificationCenter.default.removeObserver(hostDidBecomeActiveObserver)
            self.hostDidBecomeActiveObserver = nil
        }
    }
}
