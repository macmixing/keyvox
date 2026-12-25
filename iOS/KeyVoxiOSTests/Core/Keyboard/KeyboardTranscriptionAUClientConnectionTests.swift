import Foundation
import Testing
@testable import KeyVox_iOS

struct KeyboardTranscriptionAUClientConnectionTests {
    private let transcript = UUID().uuidString
    private let audio = Data(count: MemoryLayout<Float>.size * 100)

    @Test func theNextKeyboardUsesTheConnectionTheLastOneIsDoneWith() async {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let pool = host.makePool()

        for _ in 0..<5 {
            let client = KeyboardTranscriptionAUClient(connectionPool: pool)
            client.prepare()
            #expect(await client.begin())
            #expect(host.connections.first?.hasModels == true)
            await disconnect(client)
            #expect(host.connections.first?.hasModels == false)
        }

        #expect(host.connections.count == 1)
    }

    @Test func aDictationBeginsInAnExtensionStartedAgainWhenItStoppedWhileTheKeyboardWasIdle() async throws {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let client = KeyboardTranscriptionAUClient(connectionPool: host.makePool())
        client.prepare()
        #expect(await client.begin())
        client.cancel()
        host.stop()

        // The microphone is already on while the extension starts again.
        #expect(await client.begin(appending: audio))

        try #require(host.connections.count == 2)
        host.connections[1].finishTranscribing(with: transcript)
        #expect(await client.finish() == transcript)
        #expect(host.connections[1].audio.flatMap(\.self) == [audio])
    }

    @Test func theNextKeyboardStartsAnExtensionThatStoppedWhileNoneWasShown() async {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let pool = host.makePool()
        let hidden = KeyboardTranscriptionAUClient(connectionPool: pool)
        #expect(await hidden.begin())
        await disconnect(hidden)
        host.stop()

        let shown = KeyboardTranscriptionAUClient(connectionPool: pool)
        shown.prepare()
        #expect(await shown.begin())

        #expect(host.connections.count == 2)
        #expect(host.connections.last?.count(of: .begin) == 1)
    }

    @Test func aKeptConnectionThatDoesNotAnswerInTimeIsReplaced() async throws {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let pool = host.makePool(answerTimeout: 0.01)
        let hidden = KeyboardTranscriptionAUClient(connectionPool: pool)
        #expect(await hidden.begin())
        await disconnect(hidden)
        let stalled = try #require(host.connections.first)
        stalled.stall(at: .ping)

        #expect(await KeyboardTranscriptionAUClient(connectionPool: pool).begin())

        #expect(host.connections.count == 2)
        stalled.resume()
    }

    @Test func anExtensionStartedAgainIsNotSentTheRestOfADictationItNeverHad() async {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let client = KeyboardTranscriptionAUClient(connectionPool: host.makePool())
        #expect(await client.begin())
        #expect(await client.append(audio))
        host.stop()

        #expect(await client.append(audio) == false)
        client.prepare()
        #expect(await client.append(audio) == false)
        #expect(await client.finish() == nil)
        #expect(host.connections.last?.count(of: .appendAudio) == 0)
        #expect(host.connections.last?.count(of: .finish) == 0)

        #expect(await client.begin())
        #expect(await client.append(audio))
    }

    @Test func aDictationFailsWhenTheExtensionStopsTranscribingAndTheNextOneWorks() async throws {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let client = KeyboardTranscriptionAUClient(connectionPool: host.makePool())
        #expect(await client.begin())
        async let outcome = client.finish()
        let first = try #require(host.connections.first)
        await waitForMessage(.poll, on: first)
        host.stop()
        #expect(await outcome == nil)

        #expect(await client.begin())
        host.connections.last?.finishTranscribing(with: transcript)
        #expect(await client.finish() == transcript)
    }

    @Test func aRestyleStartsAnExtensionThatStoppedAndFailsWhenItStopsMeanwhile() async throws {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let client = KeyboardTranscriptionAUClient(connectionPool: host.makePool())
        #expect(await client.begin())
        client.cancel()
        host.stop()

        async let response = client.restyle(timeout: 60)
        while host.connections.count < 2 { await Task.yield() }
        await waitForMessage(.pollRestyle, on: host.connections[1])
        #expect(host.connections[1].count(of: .restyle) == 1)
        host.stop()
        #expect(await response == nil)

        #expect(await client.begin())
        #expect(host.connections.count == 3)
    }

    @Test func aDictationFinishingInTheBackgroundAndANewKeyboardKeepToTheirOwn() async throws {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let pool = host.makePool()
        let finishing = KeyboardTranscriptionAUClient(connectionPool: pool)
        #expect(await finishing.begin())
        #expect(await finishing.append(audio))
        async let outcome = finishing.finish()
        let first = try #require(host.connections.first)
        await waitForMessage(.poll, on: first)

        let shown = KeyboardTranscriptionAUClient(connectionPool: pool)
        let otherAudio = Data(repeating: 1, count: audio.count)
        #expect(await shown.begin())
        #expect(await shown.append(otherAudio))
        try #require(host.connections.count == 2)
        let second = host.connections[1]
        #expect(first.audio.flatMap(\.self) == [audio])
        #expect(second.audio.flatMap(\.self) == [otherAudio])

        shown.cancel()
        await disconnect(shown)
        #expect(second.hasModels == false)
        #expect(first.hasModels)
        #expect(first.count(of: .cancel) == 0)

        #expect(await shown.begin())
        first.finishTranscribing(with: transcript)
        #expect(await outcome == transcript)
        await disconnect(finishing)
        #expect(first.hasModels == false)
        #expect(second.hasModels)
        #expect(host.connections.count == 2)
    }

    @Test func aKeyboardThatGoesAwayWithoutDisconnectingLeavesItsConnectionToTheNext() async throws {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let pool = host.makePool()
        var client: KeyboardTranscriptionAUClient? = KeyboardTranscriptionAUClient(connectionPool: pool)
        #expect(await client?.begin() == true)
        client = nil
        let connection = try #require(host.connections.first)
        await waitForMessage(.releaseModels, on: connection)

        #expect(connection.hasModels == false)
    }

    /// Returns once the client let go of its connection.
    private func disconnect(_ client: KeyboardTranscriptionAUClient) async {
        client.disconnect()
        // Refused without a connection, after everything asked for before it.
        _ = await client.append(audio)
    }

    private func waitForMessage(
        _ command: TranscriptionAUContract.Command,
        on connection: KeyboardTranscriptionAUExtensionStandIn.Connection
    ) async {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                connection.waitForMessage(command)
                continuation.resume()
            }
        }
    }
}
