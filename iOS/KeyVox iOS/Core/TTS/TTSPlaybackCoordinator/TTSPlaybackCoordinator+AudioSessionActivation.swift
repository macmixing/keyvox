import AVFoundation
import Foundation

extension TTSPlaybackCoordinator {
    var shouldUseAsynchronousAudioSessionActivation: Bool {
        audioSession.activatesAsynchronously
    }

    func activatePlaybackAudioSession() async throws {
        if shouldUseAsynchronousAudioSessionActivation {
            try await audioSession.activateAsynchronously()
            hasActivatedAudioSession = true
            return
        }

        try audioSession.setActive(true, options: [])
        hasActivatedAudioSession = true
    }

    func activatePlaybackAudioSessionSynchronously() throws {
        try audioSession.setActive(true, options: [])
        hasActivatedAudioSession = true
    }

    func deactivatePlaybackAudioSession(notifyOthers: Bool = false) async throws {
        if shouldUseAsynchronousAudioSessionActivation {
            try await audioSession.deactivateAsynchronously(notifyOthers: notifyOthers)
            hasActivatedAudioSession = false
            configuredAudioSessionMode = nil
            return
        }

        let options: AVAudioSession.SetActiveOptions = notifyOthers ? [.notifyOthersOnDeactivation] : []
        try audioSession.setActive(false, options: options)
        hasActivatedAudioSession = false
        configuredAudioSessionMode = nil
    }

    func deactivatePlaybackAudioSessionSynchronously(notifyOthers: Bool = false) throws {
        let options: AVAudioSession.SetActiveOptions = notifyOthers ? [.notifyOthersOnDeactivation] : []
        try audioSession.setActive(false, options: options)
        hasActivatedAudioSession = false
        configuredAudioSessionMode = nil
    }

    func configurePlaybackAudioSession(_ operation: @escaping (any TTSPlaybackAudioSessionControlling) throws -> Void) async throws {
        if let systemAudioSession = audioSession as? AVAudioSession,
           shouldUseAsynchronousAudioSessionActivation {
            try await systemAudioSession.performPlaybackConfiguration { audioSession in
                try operation(audioSession)
            }
            return
        }

        try operation(audioSession)
    }
}

extension AVAudioSession {
    var activatesAsynchronously: Bool {
        if #available(iOS 27.0, *) {
            return true
        }
        return false
    }

    func activateAsynchronously() async throws {
        guard #available(iOS 27.0, *) else {
            try setActive(true, options: [])
            return
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            activate(options: []) { activated, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if activated {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: CocoaError(.featureUnsupported))
                }
            }
        }
    }

    func deactivateAsynchronously(notifyOthers: Bool) async throws {
        guard #available(iOS 27.0, *) else {
            try setActive(false, options: notifyOthers ? [.notifyOthersOnDeactivation] : [])
            return
        }
        let options: AVAudioSessionDeactivationOptions = notifyOthers ? [.notifyOthersOnDeactivation] : []
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            deactivate(options: options) { deactivated, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if deactivated {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: CocoaError(.featureUnsupported))
                }
            }
        }
    }
}

private extension AVAudioSession {
    func performPlaybackConfiguration(_ operation: @escaping (AVAudioSession) throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try operation(self)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
