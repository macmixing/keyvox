import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct ShortcutSpeakCoordinatorTests {
    @Test func withoutTextItHandsTheClipboardToTheApp() async {
        let harness = Harness()

        let outcome = await harness.coordinator.speak(text: "  \n")

        #expect(outcome == .needsApp)
        #expect(harness.handedOffRequests == [nil])
        #expect(harness.startedRequests.isEmpty)
    }

    @Test func textPlaysWithoutTheApp() async {
        let harness = Harness()
        harness.steps = [(false, .idle), (true, .preparing), (true, .generating), (true, .playing)]

        let outcome = await harness.coordinator.speak(text: " Hello ")

        #expect(outcome == .playing)
        #expect(harness.startedRequests.map(\.text) == ["Hello"])
        #expect(harness.handedOffRequests.isEmpty)
    }

    @Test func runsThatPlayWithoutTheAppAreCountedAsPlayed() async {
        let harness = Harness()
        #expect(harness.coordinator.playedRunCount == 0)

        harness.isStartingCommand = true
        _ = await harness.coordinator.speak(text: "Hello")
        harness.isStartingCommand = false
        harness.steps = [(true, .preparing), (true, .error)]
        _ = await harness.coordinator.speak(text: "Hello")
        #expect(harness.coordinator.playedRunCount == 0)

        harness.steps = [(true, .generating), (true, .playing)]
        _ = await harness.coordinator.speak(text: "Hello")
        #expect(harness.coordinator.playedRunCount == 1)

        harness.steps = [(false, .playing)]
        harness.otherRequestText = "Hello"
        _ = await harness.coordinator.speak(text: "Hello")
        #expect(harness.coordinator.playedRunCount == 2)
    }

    @Test func aRunWithoutTextIsCountedOnceTheAppPlaysIt() async {
        let harness = Harness()
        harness.steps = [(false, .idle), (false, .idle), (false, .preparing), (false, .playing)]

        let outcome = await harness.coordinator.speak(text: nil)
        await harness.coordinator.handedOffRunWatch?.value

        #expect(outcome == .needsApp)
        #expect(harness.coordinator.playedRunCount == 1)
    }

    @Test func aRunHandedToTheAppThatNeverPlaysIsNotCounted() async {
        let harness = Harness()
        harness.canStartNewSpeak = false
        harness.steps = [(false, .idle)]

        _ = await harness.coordinator.speak(text: "Hello")
        await harness.coordinator.handedOffRunWatch?.value

        #expect(harness.coordinator.playedRunCount == 0)
    }

    @Test func playbackAlreadyRunningWhenARunIsHandedOverIsNotTakenForIt() async {
        let harness = Harness()
        harness.steps = [(false, .playing)]

        _ = await harness.coordinator.speak(text: nil)
        await harness.coordinator.handedOffRunWatch?.value
        #expect(harness.coordinator.playedRunCount == 0)

        // The app stops what was playing and then plays the run.
        harness.steps = [(false, .playing), (false, .idle), (false, .preparing), (false, .playing)]
        _ = await harness.coordinator.speak(text: nil)
        await harness.coordinator.handedOffRunWatch?.value
        #expect(harness.coordinator.playedRunCount == 1)
    }

    @Test func textGoesToTheAppWhenSpeakCannotStartANewSpeak() async {
        let harness = Harness()
        harness.canStartNewSpeak = false

        let outcome = await harness.coordinator.speak(text: "Hello")

        #expect(outcome == .needsApp)
        #expect(harness.handedOffRequests.map { $0?.text } == ["Hello"])
        #expect(harness.startedRequests.isEmpty)
    }

    @Test func aCommandStillStartingMakesTheRunBusy() async {
        let harness = Harness()
        harness.isStartingCommand = true

        let outcome = await harness.coordinator.speak(text: "Hello")

        #expect(outcome == .busy)
        #expect(harness.startedRequests.isEmpty)
        #expect(harness.handedOffRequests.isEmpty)
    }

    @Test func aRunThatWouldGoToTheAppWhileACommandIsStillStartingIsBusyAndNeverCounted() async {
        let harness = Harness()
        harness.isStartingCommand = true
        harness.steps = [(false, .preparing), (false, .playing)]

        let withoutText = await harness.coordinator.speak(text: nil)
        harness.canStartNewSpeak = false
        let cannotStartYet = await harness.coordinator.speak(text: "Hello")

        #expect(withoutText == .busy)
        #expect(cannotStartYet == .busy)
        #expect(harness.handedOffRequests.isEmpty)
        #expect(harness.coordinator.handedOffRunWatch == nil)
        #expect(harness.coordinator.playedRunCount == 0)
    }

    @Test func anotherRequestPlayingIsNotTakenForThisOne() async {
        let harness = Harness()
        harness.steps = [(false, .preparing), (false, .playing)]

        let outcome = await harness.coordinator.speak(text: "Hello")

        #expect(outcome == .failed(nil))
    }

    @Test func aReplayOfTheSameTextUnderTheEarlierRequestCountsAsPlayed() async {
        let harness = Harness()
        harness.steps = [(false, .idle), (false, .playing)]
        harness.otherRequestText = "Hello"

        let outcome = await harness.coordinator.speak(text: "Hello")

        #expect(outcome == .playing)
    }

    @Test func anEarlierSpeakOfTheSameTextThatFinishedIsNotTakenForThisOne() async {
        let harness = Harness()
        harness.steps = [(false, .finished)]
        harness.otherRequestText = "Hello"

        let outcome = await harness.coordinator.speak(text: "Hello")

        #expect(outcome == .failed(nil))
    }

    @Test func thisRequestFailingReportsSpeaksError() async {
        let harness = Harness()
        harness.steps = [(true, .preparing), (true, .error)]
        harness.errorMessage = "Speak error"

        let outcome = await harness.coordinator.speak(text: "Hello")

        #expect(outcome == .failed("Speak error"))
    }

    @Test func thisRequestFinishingBetweenChecksCountsAsPlayed() async {
        let harness = Harness()
        harness.steps = [(true, .generating), (true, .finished)]

        let outcome = await harness.coordinator.speak(text: "Hi")

        #expect(outcome == .playing)
    }
}

@MainActor
private final class Harness {
    var canStartNewSpeak = true
    var isStartingCommand = false
    var errorMessage: String?
    var otherRequestText = "Earlier text"
    /// Each read takes the next step, whether it belongs to the started request and its state;
    /// the last step repeats.
    var steps: [(isStartedRequest: Bool, state: KeyVox_iOS.KeyVoxTTSState)] = [(false, .idle)]
    private(set) var startedRequests: [KeyVox_iOS.KeyVoxTTSRequest] = []
    private(set) var handedOffRequests: [KeyVox_iOS.KeyVoxTTSRequest?] = []
    private let otherRequestID = UUID()

    lazy var coordinator = ShortcutSpeakCoordinator(
        canStartNewSpeak: { [unowned self] in canStartNewSpeak },
        isStartingCommand: { [unowned self] in isStartingCommand },
        voiceID: { "alba" },
        startSpeaking: { [unowned self] in startedRequests.append($0) },
        handOffToApp: { [unowned self] in handedOffRequests.append($0) },
        playback: { [unowned self] in
            let step = steps.count > 1 ? steps.removeFirst() : steps[0]
            let started = startedRequests.last
            return ShortcutSpeakPlayback(
                activeRequestID: step.isStartedRequest ? started?.id : otherRequestID,
                activeRequestText: step.isStartedRequest ? started?.trimmedText : otherRequestText,
                activeRequestVoiceID: "alba",
                state: step.state,
                errorMessage: errorMessage
            )
        },
        sleep: { _ in }
    )
}
