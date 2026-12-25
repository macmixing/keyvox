import AudioToolbox
import Foundation

/// Turns the keyboard's messages into dictation session and restyle calls and answers with their
/// results.
final class TranscriptionAUMessageChannel: NSObject, AUMessageChannel {
    private typealias Key = TranscriptionAUContract.Key

    private enum Request: Sendable {
        case begin(styleIdentifier: String?)
        case appendAudio([Data], sampleRate: Double)
        case finish(styleIdentifier: String?)
        case poll
        case cancel
        case releaseModels
        case prepareRestyle(KeyVoxStyleRewriteIPCPreparation)
        case restyle(KeyVoxStyleRewriteIPCRequest)
        case pollRestyle
    }

    private enum Reply: Sendable {
        case accepted(Bool)
        case meter(level: Float, signalState: KeyVoxIPCLiveMeterSignalState)
        case outcome(TranscriptionAUContract.Outcome, text: String?)
        case restyleResponse(Data)
    }

    var callHostBlock: CallHostBlock?

    @MainActor private lazy var services = TranscriptionAUServiceRegistry()
    @MainActor private lazy var session = TranscriptionAUSession(services: services)
    @MainActor private lazy var restyle = TranscriptionAURestyle(
        coordinator: services.styleRewritePipelineCoordinator
    )

    func callAudioUnit(_ message: [AnyHashable: Any]) -> [AnyHashable: Any] {
        guard let request = request(from: message) else { return [:] }
        return dictionary(for: reply(to: request))
    }

    private func request(from message: [AnyHashable: Any]) -> Request? {
        guard let rawCommand = message[Key.command] as? String,
              let command = TranscriptionAUContract.Command(rawValue: rawCommand) else {
            return nil
        }

        switch command {
        case .begin:
            return .begin(styleIdentifier: message[Key.styleIdentifier] as? String)
        case .appendAudio:
            guard let chunks = message[Key.audio] as? [Data], !chunks.isEmpty,
                  let sampleRate = message[Key.sampleRate] as? Double else {
                return nil
            }
            return .appendAudio(chunks, sampleRate: sampleRate)
        case .finish:
            return .finish(styleIdentifier: message[Key.styleIdentifier] as? String)
        case .poll:
            return .poll
        case .cancel:
            return .cancel
        case .releaseModels:
            return .releaseModels
        case .prepareRestyle:
            guard let data = message[Key.restylePreparation] as? Data,
                  let preparation = try? JSONDecoder().decode(KeyVoxStyleRewriteIPCPreparation.self, from: data) else {
                return nil
            }
            return .prepareRestyle(preparation)
        case .restyle:
            guard let data = message[Key.restyleRequest] as? Data,
                  let request = try? JSONDecoder().decode(KeyVoxStyleRewriteIPCRequest.self, from: data) else {
                return nil
            }
            return .restyle(request)
        case .pollRestyle:
            return .pollRestyle
        }
    }

    /// Messages arrive off the main thread; the session, like the app's dictation, runs on it.
    private func reply(to request: Request) -> Reply {
        if Thread.isMainThread {
            return MainActor.assumeIsolated { handle(request) }
        }
        return DispatchQueue.main.sync {
            MainActor.assumeIsolated { handle(request) }
        }
    }

    @MainActor
    private func handle(_ request: Request) -> Reply {
        switch request {
        case .begin(let styleIdentifier):
            return .accepted(session.begin(styleIdentifier: styleIdentifier))
        case .appendAudio(let chunks, let sampleRate):
            // Chunk by chunk, as captured, so the session measures each one on its own.
            var meter: CaptureMeterUpdate?
            for chunk in chunks {
                guard let chunkMeter = session.append(audio: chunk, sampleRate: sampleRate) else {
                    return .accepted(false)
                }
                meter = chunkMeter
            }
            guard let meter else { return .accepted(false) }
            return .meter(level: meter.level, signalState: meter.signalState.ipcSignalState)
        case .finish(let styleIdentifier):
            session.finish(styleIdentifier: styleIdentifier)
            return .accepted(true)
        case .poll:
            switch session.outcome {
            case .pending:
                return .outcome(.pending, text: nil)
            case .transcript(let text):
                return .outcome(.transcript, text: text)
            case .noSpeech:
                return .outcome(.noSpeech, text: nil)
            case .failed:
                return .outcome(.failed, text: nil)
            }
        case .cancel:
            session.cancel()
            return .accepted(true)
        case .releaseModels:
            restyle.cancel()
            session.releaseModels()
            return .accepted(true)
        case .prepareRestyle(let preparation):
            services.styleRewritePipelineCoordinator.prepareForKeyboardStyleRewrite(preparation)
            return .accepted(true)
        case .restyle(let request):
            restyle.begin(request)
            return .accepted(true)
        case .pollRestyle:
            guard let response = restyle.response,
                  let data = try? JSONEncoder().encode(response) else {
                return .accepted(false)
            }
            return .restyleResponse(data)
        }
    }

    private func dictionary(for reply: Reply) -> [AnyHashable: Any] {
        switch reply {
        case .accepted(let accepted):
            return [Key.accepted: accepted]
        case .meter(let level, let signalState):
            return [
                Key.accepted: true,
                Key.meterLevel: level,
                Key.meterSignalState: Int(signalState.rawValue),
            ]
        case .outcome(let outcome, let text):
            var dictionary: [AnyHashable: Any] = [Key.outcome: outcome.rawValue]
            if let text {
                dictionary[Key.text] = text
            }
            return dictionary
        case .restyleResponse(let data):
            return [Key.restyleResponse: data]
        }
    }
}
