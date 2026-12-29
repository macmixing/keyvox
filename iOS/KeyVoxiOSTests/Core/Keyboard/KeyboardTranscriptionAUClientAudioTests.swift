import Foundation
import Testing
@testable import KeyVox_iOS

struct KeyboardTranscriptionAUClientAudioTests {
    private static let sampleRate: Double = 16000
    private static let chunkSampleCount = 800
    private static let chunkDuration = Double(chunkSampleCount) / sampleRate

    @Test func audioWaitingOutAStallGoesInShortMessagesInOrderBeforeTheFinish() async throws {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let client = KeyboardTranscriptionAUClient(connectionPool: host.makePool())
        #expect(await client.begin())
        let connection = try #require(host.connections.first)
        let transcript = UUID().uuidString
        connection.finishTranscribing(with: transcript)
        connection.stall(at: .appendAudio)

        let chunks = (0..<1000).map(chunk)
        for chunk in chunks {
            client.append(audio: chunk, sampleRate: Self.sampleRate) { _ in }
        }
        async let outcome = client.finish()
        connection.resume()
        #expect(await outcome == transcript)

        #expect(connection.audio.flatMap(\.self) == chunks)
        let longest = connection.audio.map { Double($0.count) * Self.chunkDuration }.max() ?? 0
        #expect(longest < 2)
        // Waiting audio still shares messages.
        #expect(connection.audio.count < chunks.count / 10)
    }

    @Test func cancelDropsAudioStillWaitingAndTheNextDictationHasOnlyItsOwn() async throws {
        let host = KeyboardTranscriptionAUExtensionStandIn()
        let client = KeyboardTranscriptionAUClient(connectionPool: host.makePool())
        #expect(await client.begin())
        let connection = try #require(host.connections.first)
        connection.stall(at: .appendAudio)
        client.append(audio: chunk(0), sampleRate: Self.sampleRate) { _ in }
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                connection.waitForMessage(.appendAudio)
                continuation.resume()
            }
        }
        for index in 1..<1000 {
            client.append(audio: chunk(index), sampleRate: Self.sampleRate) { _ in }
        }
        client.cancel()
        let next = chunk(1000)
        async let taken = client.begin(appending: next, sampleRate: Self.sampleRate)
        connection.resume()
        #expect(await taken)

        // The one being sent when the dictation was cancelled, and the next dictation's.
        #expect(connection.count(of: .appendAudio) == 2)
        #expect(connection.audio.flatMap(\.self) == [next])
    }

    private func chunk(_ index: Int) -> Data {
        Data(repeating: UInt8(truncatingIfNeeded: index), count: Self.chunkSampleCount * MemoryLayout<Float>.size)
            + withUnsafeBytes(of: Float(index)) { Data($0) }
    }
}
