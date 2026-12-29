import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct InterruptedCaptureRecoveryStoreTests {
    @Test(arguments: [
        [],
        [Float(0.25)],
        [0, -0.0, .infinity, -.infinity, .leastNonzeroMagnitude, .greatestFiniteMagnitude, Float(bitPattern: 0x7FC1_2345)],
        (0..<40_000).map { Float($0) / 40_000 }
    ])
    func audioIsReadBackBitForBit(audioFrames: [Float]) throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let saved = makePayload(audioFrames)

        try files.store.save(saved)

        let loaded = try #require(files.store.load())
        #expect(loaded.audioFrames.map(\.bitPattern) == audioFrames.map(\.bitPattern))
        #expect(loaded.recovery == saved.recovery)
        #expect(files.store.recovery() == saved.recovery)
    }

    @Test func nothingStoredMeansNoRecovery() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }

        #expect(files.store.recovery() == nil)
        #expect(files.store.load() == nil)
        #expect(throws: (any Error).self) { try files.store.updateStatus(.failed) }
        try files.store.clear()
    }

    @Test func statusChangeKeepsTheStoredAudioFile() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let saved = makePayload([0.1, 0.2, 0.3])
        try files.store.save(saved)
        let audioFiles = try files.audioFileNames()

        try files.store.updateStatus(.failed, failureReason: "reason")

        let loaded = try #require(files.store.load())
        #expect(loaded.recovery.status == .failed)
        #expect(loaded.recovery.failureReason == "reason")
        #expect(loaded.audioFrames == saved.audioFrames)
        #expect(try files.audioFileNames() == audioFiles)

        try files.store.updateStatus(.transcribing)
        #expect(files.store.recovery()?.status == .transcribing)
        #expect(files.store.recovery()?.failureReason == nil)
    }

    @Test func newRecoveryReplacesTheOldOneAndItsAudio() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let replacement = makePayload([0.4, 0.5])
        try files.store.save(makePayload([0.1, 0.2]))

        try files.store.save(replacement)

        #expect(files.store.load() == replacement)
        #expect(try files.audioFileNames().count == 1)
    }

    @Test func clearRemovesTheRecordAndItsAudio() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        try files.store.save(makePayload([0.1]))

        try files.store.clear()

        #expect(files.store.recovery() == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: files.rootURL.path).isEmpty)
    }

    @Test(arguments: [0, 7, 8, 16])
    func audioOfTheWrongLengthIsNotARecovery(byteCount: Int) throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        try files.store.save(makePayload([0.1, 0.2, 0.3]))

        try Data(count: byteCount).write(to: try files.audioFileURL())

        #expect(files.store.recovery() == nil)
        #expect(files.store.load() == nil)
    }

    @Test func missingAudioIsNotARecovery() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        try files.store.save(makePayload([0.1]))

        try FileManager.default.removeItem(at: try files.audioFileURL())

        #expect(files.store.recovery() == nil)
        #expect(files.store.load() == nil)
    }

    @Test func anotherRecordingsAudioIsNeverUsed() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let saved = makePayload([0.1, 0.2])
        try files.store.save(saved)
        let ownAudio = try files.audioFileURL()

        try FileManager.default.moveItem(
            at: ownAudio,
            to: files.audioDirectoryURL.appendingPathComponent("\(UUID().uuidString).\(ownAudio.pathExtension)")
        )

        #expect(files.store.recovery() == nil)
        #expect(files.store.load() == nil)
    }

    @Test func corruptRecordIsNotARecoveryAndCanBeReplaced() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let replacement = makePayload([0.4, 0.5])
        try files.store.save(makePayload([0.1]))
        let record = try Data(contentsOf: files.recordURL)
        try record.prefix(record.count / 2).write(to: files.recordURL)

        #expect(files.store.recovery() == nil)
        #expect(files.store.load() == nil)

        try files.store.save(replacement)
        #expect(files.store.load() == replacement)
        #expect(try files.audioFileNames().count == 1)
    }

    @Test func failedAudioWriteKeepsTheOldRecovery() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let original = makePayload([0.1, 0.2])
        try files.store.save(original)

        try files.withReadOnly(files.audioDirectoryURL) {
            #expect(throws: (any Error).self) { try files.store.save(makePayload([0.9])) }
        }

        #expect(files.store.load() == original)
        #expect(try files.audioFileNames().count == 1)
    }

    @Test func failedRecordWriteKeepsTheOldRecovery() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let original = makePayload([0.1, 0.2])
        try files.store.save(original)

        try files.withReadOnly(files.rootURL) {
            #expect(throws: (any Error).self) { try files.store.save(makePayload([0.9])) }
            #expect(throws: (any Error).self) { try files.store.updateStatus(.failed) }
        }

        #expect(files.store.load() == original)
        #expect(try files.audioFileNames().count == 1)
    }

    @Test func failedClearKeepsTheRecovery() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let saved = makePayload([0.1, 0.2])
        try files.store.save(saved)

        try files.withReadOnly(files.rootURL) {
            #expect(throws: (any Error).self) { try files.store.clear() }
        }

        #expect(files.store.load() == saved)
    }

    @Test func mismatchedPayloadDoesNotReplaceTheOldRecovery() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let original = makePayload([0.1, 0.2])
        try files.store.save(original)
        var mismatched = original
        mismatched.audioFrames.removeLast()

        #expect(throws: (any Error).self) { try files.store.save(mismatched) }

        #expect(files.store.load() == original)
    }

    @Test func leftoverAudioIsRemovedAndTheRecoveryKept() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let saved = makePayload([0.1, 0.2])
        try files.store.save(saved)
        let ownAudio = try files.audioFileNames()
        try Data(count: 12).write(to: files.audioDirectoryURL.appendingPathComponent("\(UUID().uuidString).pcm"))

        files.store.removeLeftoverAudio()
        #expect(try files.audioFileNames() == ownAudio)
        #expect(files.store.load() == saved)

        try FileManager.default.removeItem(at: files.recordURL)
        files.store.removeLeftoverAudio()
        #expect(!FileManager.default.fileExists(atPath: files.audioDirectoryURL.path))
    }

    @Test func unreadableRecordKeepsItsAudio() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let saved = makePayload([0.1, 0.2])
        try files.store.save(saved)

        try files.withPermissions(0o000, at: files.recordURL) {
            #expect(files.store.recovery() == nil)
            files.store.removeLeftoverAudio()
        }

        #expect(files.store.load() == saved)
    }

    @Test func unreadableAudioIsKeptUntilItCanBeRead() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let saved = makePayload([0.1, 0.2])
        try files.store.save(saved)

        try files.withPermissions(0o000, at: try files.audioFileURL()) {
            #expect(files.store.load() == nil)
            files.store.removeLeftoverAudio()
        }

        #expect(files.store.load() == saved)
    }

    @Test func unreachableFolderKeepsItsRecovery() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        let saved = makePayload([0.1, 0.2])
        try files.store.save(saved)

        try files.withPermissions(0o000, at: files.rootURL) {
            #expect(files.store.recovery() == nil)
            files.store.removeLeftoverAudio()
        }

        #expect(files.store.load() == saved)
    }

    /// The state left by a save stopped before its record, and by an earlier version saving over a current recovery.
    @Test func legacyFileWinsOverAudioItDoesNotName() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        try files.store.save(makePayload(Array(repeating: 0.9, count: LegacyFixture.audioFrames.count)))
        try LegacyFixture.data.write(to: files.recordURL, options: .atomic)

        #expect(files.store.recovery() == LegacyFixture.recovery)
        files.store.removeLeftoverAudio()

        #expect(files.store.load()?.audioFrames == LegacyFixture.audioFrames)
        #expect(try files.audioFileNames().count == 1)
    }

    @Test func legacyFileIsRecoveredAndStoredInTheCurrentFormat() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        try LegacyFixture.data.write(to: files.recordURL)

        let recovery = try #require(files.store.recovery())
        #expect(recovery == LegacyFixture.recovery)
        #expect(InterruptedCaptureLegacyFile.read(from: files.recordURL) == nil)

        let loaded = try #require(files.store.load())
        #expect(loaded.recovery == LegacyFixture.recovery)
        #expect(loaded.audioFrames.map(\.bitPattern) == LegacyFixture.audioFrames.map(\.bitPattern))
    }

    @Test func legacyFileThatCannotBeConvertedIsStillRecovered() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        try LegacyFixture.data.write(to: files.recordURL)

        try files.withReadOnly(files.rootURL) {
            #expect(files.store.recovery() == LegacyFixture.recovery)
            #expect(files.store.load()?.audioFrames == LegacyFixture.audioFrames)
            #expect(throws: (any Error).self) { try files.store.updateStatus(.transcribing) }
        }

        #expect(try Data(contentsOf: files.recordURL) == LegacyFixture.data)
        try files.store.updateStatus(.transcribing)
        #expect(files.store.recovery()?.status == .transcribing)
        #expect(files.store.load()?.audioFrames == LegacyFixture.audioFrames)
    }

    @Test func truncatedLegacyFileIsNotARecovery() throws {
        let files = try RecoveryFiles()
        defer { files.cleanup() }
        try LegacyFixture.data.dropLast(40).write(to: files.recordURL)

        #expect(files.store.recovery() == nil)
        #expect(files.store.load() == nil)
        #expect(FileManager.default.fileExists(atPath: files.recordURL.path))
    }

    private func makePayload(_ audioFrames: [Float]) -> InterruptedCaptureRecoveryPayload {
        InterruptedCaptureRecoveryPayload(
            recovery: InterruptedCaptureRecovery(
                capturedAt: Date(timeIntervalSince1970: 1_000),
                captureDuration: 2,
                maxActiveSignalRunDuration: 1,
                usedDictionaryHintPrompt: true,
                audioFrameCount: audioFrames.count,
                status: .pending,
                failureReason: nil
            ),
            audioFrames: audioFrames
        )
    }
}

/// A file written by the version of the store that kept the audio inside the property list.
private enum LegacyFixture {
    static let audioFrames: [Float] = [0, -0.5, 0.25, 0.1, -0.3]
    static let recovery = InterruptedCaptureRecovery(
        capturedAt: Date(timeIntervalSince1970: 1_000),
        captureDuration: 2,
        maxActiveSignalRunDuration: 1,
        usedDictionaryHintPrompt: true,
        audioFrameCount: audioFrames.count,
        status: .pending,
        failureReason: nil
    )
    static let data = Data(base64Encoded: """
        YnBsaXN0MDDSAQIDEFhyZWNvdmVyeVthdWRpb0ZyYW1lc9YEBQYHCAkKCwwNDg9aY2FwdHVyZWRBdF8QD2NhcHR1cmVEdXJhdGlv
        bl8QGm1heEFjdGl2ZVNpZ25hbFJ1bkR1cmF0aW9uXxAYdXNlZERpY3Rpb25hcnlIaW50UHJvbXB0XxAPYXVkaW9GcmFtZUNvdW50
        VnN0YXR1czPBzSfiTAAAACNAAAAAAAAAACM/8AAAAAAAAAkQBVdwZW5kaW5npRESExQVIgAAAAAivwAAACI+gAAAIj3MzM0ivpmZ
        mggNFiIvOkxphJadpq+4ubvDyc7T2N0AAAAAAAABAQAAAAAAAAAWAAAAAAAAAAAAAAAAAAAA4g==
        """, options: .ignoreUnknownCharacters)!
}

@MainActor
private struct RecoveryFiles {
    let rootURL: URL
    let store: InterruptedCaptureRecoveryStore

    var recordURL: URL { rootURL.appendingPathComponent("recovery.plist") }
    var audioDirectoryURL: URL { rootURL.appendingPathComponent("recovery.audio", isDirectory: true) }

    init() throws {
        let rootURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("InterruptedCaptureRecoveryStoreTests.\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        self.rootURL = rootURL
        store = InterruptedCaptureRecoveryStore(
            fileManager: .default,
            recoveryURLProvider: { rootURL.appendingPathComponent("recovery.plist") }
        )
    }

    func audioFileNames() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: audioDirectoryURL.path)
    }

    func audioFileURL() throws -> URL {
        audioDirectoryURL.appendingPathComponent(try #require(audioFileNames().first))
    }

    func withReadOnly(_ url: URL, _ body: () throws -> Void) throws {
        try withPermissions(0o555, at: url, body)
    }

    func withPermissions(_ permissions: Int, at url: URL, _ body: () throws -> Void) throws {
        let original = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions]
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: original as Any], ofItemAtPath: url.path) }
        try body()
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: rootURL)
    }
}
