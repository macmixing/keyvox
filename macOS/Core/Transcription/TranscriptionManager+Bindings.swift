import Combine
import Foundation
import KeyVoxCore

extension TranscriptionManager {
    func setupBindings() {
        _ = formattingShortcutMonitor

        keyboardMonitor.$triggerKeyEvent
            .compactMap { $0 }
            .sink { [weak self] event in
                self?.triggerController.handleTriggerKey(
                    isPressed: event.isPressed,
                    timestamp: event.timestamp
                )
            }
            .store(in: &cancellables)

        keyboardMonitor.$isShiftPressed
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateOverlayHandsFreeVisualState()
            }
            .store(in: &cancellables)

        keyboardMonitor.$escapePressedSignal
            .dropFirst()
            .sink { [weak self] _ in
                self?.triggerController.abortRecording()
            }
            .store(in: &cancellables)

        keyboardMonitor.$isCapsLockOn
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isOn in
                self?.cachedCapsLockIsOn = isOn
            }
            .store(in: &cancellables)

        // Dictations, installs, and provider switches are what load a speech model.
        Publishers.Merge3(
            $state.removeDuplicates().map { _ in },
            modelDownloader.$modelStates
                .map { $0.mapValues { [$0.isReady, $0.isDownloading] } }
                .removeDuplicates()
                .map { _ in },
            appSettings.$activeDictationProvider.removeDuplicates().map { _ in }
        )
        .sink { [weak self] in
            self?.speechModelIdleRelease.restartCountdown()
        }
        .store(in: &cancellables)

        $state
            .removeDuplicates()
            .sink { [weak self] state in
                self?.formattingShortcutMonitor.setRuntimeEnabled(
                    state == .idle || state == .recording
                )
            }
            .store(in: &cancellables)

        $state
            .removeDuplicates()
            .dropFirst()
            .filter { $0 == .idle }
            .sink { [weak self] _ in
                self?.vibesCoordinator.endDictation()
            }
            .store(in: &cancellables)

        SpeechModelReadinessBinding.bind(
            modelDownloader.$modelReady,
            provider: whisperService,
            activeProvider: provider
        )
        .store(in: &cancellables)

        SpeechModelReadinessBinding.bind(
            modelDownloader.$parakeetModelReady,
            provider: parakeetService,
            activeProvider: provider
        )
        .store(in: &cancellables)
    }
}
