import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct ShortcutSpeakCoordinatorTests {
    @Test func withoutTextItHandsTheClipboardToTheApp() async {
        let harness = Harness()

        let outcome = await harness.coordinator.speak(text: "  \n", canRunWithoutApp: true)

        #expect(outcome == .needsApp)
        #expect(harness.handedOffRequests == [nil])
        #expect(harness.startedRequests.isEmpty)
    }

    @Test func textPlaysWithoutTheApp() async {
        let harness = Harness()
        harness.states = [.idle, .preparing, .generating, .playing]

        let outcome = await harness.coordinator.speak(text: " Hello ", canRunWithoutApp: true)

        #expect(outcome == .playing)
        #expect(harness.startedRequests.map(\.text) == ["Hello"])
        #expect(harness.handedOffRequests.isEmpty)
    }

    @Test func textGoesToTheAppWhenTheSystemCannotRunItWithoutTheApp() async {
        let harness = Harness()

        let outcome = await harness.coordinator.speak(text: "Hello", canRunWithoutApp: false)

        #expect(outcome == .needsApp)
        #expect(harness.handedOffRequests.map { $0?.text } == ["Hello"])
        #expect(harness.startedRequests.isEmpty)
    }

    @Test func textGoesToTheAppWhenSpeakCannotStartANewSpeak() async {
        let harness = Harness()
        harness.canStartNewSpeak = false

        let outcome = await harness.coordinator.speak(text: "Hello", canRunWithoutApp: true)

        #expect(outcome == .needsApp)
        #expect(harness.handedOffRequests.map { $0?.text } == ["Hello"])
        #expect(harness.startedRequests.isEmpty)
    }

    @Test func playbackStillGoingFromAnEarlierSpeakIsNotTakenForThisOne() async {
        let harness = Harness()
        harness.states = [.playing, .playing, .preparing, .error]

        let outcome = await harness.coordinator.speak(text: "Hello", canRunWithoutApp: true)

        #expect(outcome == .failed)
    }

    @Test func anEarlierSpeakThatFinishedIsNotTakenAsThisOneFailing() async {
        let harness = Harness()
        harness.states = [.finished, .finished, .generating, .playing]

        let outcome = await harness.coordinator.speak(text: "Hello", canRunWithoutApp: true)

        #expect(outcome == .playing)
    }
}

@MainActor
private final class Harness {
    var canStartNewSpeak = true
    /// Each read takes the next state; the last one repeats.
    var states: [KeyVox_iOS.KeyVoxTTSState] = [.idle]
    private(set) var startedRequests: [KeyVox_iOS.KeyVoxTTSRequest] = []
    private(set) var handedOffRequests: [KeyVox_iOS.KeyVoxTTSRequest?] = []

    lazy var coordinator = ShortcutSpeakCoordinator(
        canStartNewSpeak: { [unowned self] in canStartNewSpeak },
        voiceID: { "alba" },
        startSpeaking: { [unowned self] in startedRequests.append($0) },
        handOffToApp: { [unowned self] in handedOffRequests.append($0) },
        playbackState: { [unowned self] in
            states.count > 1 ? states.removeFirst() : states[0]
        },
        sleep: { _ in }
    )
}
