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
