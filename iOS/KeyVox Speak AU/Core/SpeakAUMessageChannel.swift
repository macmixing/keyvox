import AudioToolbox
import Foundation

/// Turns the app's messages into synthesis service calls and answers with their results.
/// Messages arrive on the message channel's own threads, and a long poll holds its thread.
final class SpeakAUMessageChannel: NSObject, AUMessageChannel {
    private typealias Key = SpeakAUContract.Key

    var callHostBlock: CallHostBlock?
    private let service: SpeakAUSynthesisService

    init(service: SpeakAUSynthesisService) {
        self.service = service
    }

    func callAudioUnit(_ message: [AnyHashable: Any]) -> [AnyHashable: Any] {
        guard let rawCommand = message[Key.command] as? String,
              let command = SpeakAUContract.Command(rawValue: rawCommand) else {
            return [:]
        }

        switch command {
        case .prepare:
            guard let assetRootPath = message[Key.assetRootPath] as? String else { return [:] }
            let preparation = service.prepare(
                assetRootURL: URL(fileURLWithPath: assetRootPath, isDirectory: true),
                voiceID: message[Key.voice] as? String,
                waitMilliseconds: SpeakAUContract.longPollMilliseconds
            )
            var reply: [AnyHashable: Any] = [Key.preparationState: preparation.state.rawValue]
            if let secondsPerFrame = preparation.secondsPerFrame {
                reply[Key.secondsPerFrame] = secondsPerFrame
            }
            if let failure = preparation.failure {
                reply[Key.failure] = failure.rawValue
            }
            if let failureMessage = preparation.failureMessage {
                reply[Key.failureMessage] = failureMessage
            }
            return reply
        case .synthesize:
            guard let assetRootPath = message[Key.assetRootPath] as? String,
                  let requestID = message[Key.requestID] as? String,
                  let text = message[Key.text] as? String,
                  let voiceID = message[Key.voice] as? String,
                  let fastModeEnabled = message[Key.fastMode] as? Bool else {
                return [:]
            }
            let accepted = service.synthesize(
                assetRootURL: URL(fileURLWithPath: assetRootPath, isDirectory: true),
                requestID: requestID,
                text: text,
                voiceID: voiceID,
                fastModeEnabled: fastModeEnabled,
                startingChunkIndex: message[Key.startingChunkIndex] as? Int ?? 0
            )
            return [Key.accepted: accepted]
        case .poll:
            guard let requestID = message[Key.requestID] as? String else { return [:] }
            let result = service.poll(
                requestID: requestID,
                waitMilliseconds: SpeakAUContract.longPollMilliseconds
            )
            var reply: [AnyHashable: Any] = [
                Key.frames: result.frames.map(SpeakAUFrameCoding.encode),
                Key.isDone: result.isDone,
            ]
            if let failure = result.failure {
                reply[Key.failure] = failure.rawValue
            }
            if let failureMessage = result.failureMessage {
                reply[Key.failureMessage] = failureMessage
            }
            return reply
        case .cancel:
            guard let requestID = message[Key.requestID] as? String else { return [:] }
            service.cancel(requestID: requestID)
            return [Key.accepted: true]
        case .unload:
            service.unload()
            return [Key.accepted: true]
        }
    }
}
