import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct ResumableDownloadResumeDataStoreTests {
    private let rootURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let descriptor = ResumableDownloadTaskDescriptor(jobID: UUID(), artifactID: "folder/artifact.bin")

    @Test func resumeDataSurvivesARelaunchAndIsHandedOutOnce() throws {
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let resumeData = try makeResumeData(partialFileName: "a.tmp")
        makeStore().store(resumeData, for: descriptor)

        #expect(makeStore().take(for: descriptor) == resumeData)
        #expect(makeStore().take(for: descriptor) == nil)
    }

    @Test func resumeDataIsFoundWhetherOrNotItsTaskWasResuming() throws {
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let resumeData = try makeResumeData(partialFileName: "a.tmp")
        makeStore().store(resumeData, for: descriptor.resuming(true))

        #expect(makeStore().take(for: descriptor.resuming(false)) == resumeData)
    }

    @Test func discardingAnotherJobRemovesItsPartialFileAndKeepsTheRest() throws {
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let otherDescriptor = ResumableDownloadTaskDescriptor(jobID: UUID(), artifactID: descriptor.artifactID)
        let partialFileURL = try makePartialFile()
        let otherPartialFileURL = try makePartialFile()
        defer { try? FileManager.default.removeItem(at: partialFileURL) }
        let resumeData = try makeResumeData(partialFileName: partialFileURL.lastPathComponent)
        makeStore().store(resumeData, for: descriptor)
        makeStore().store(
            try makeResumeData(partialFileName: otherPartialFileURL.lastPathComponent),
            for: otherDescriptor
        )

        makeStore().discard { $0.jobID != descriptor.jobID }

        #expect(!FileManager.default.fileExists(atPath: otherPartialFileURL.path))
        #expect(FileManager.default.fileExists(atPath: partialFileURL.path))
        #expect(makeStore().take(for: otherDescriptor) == nil)
        #expect(makeStore().take(for: descriptor) == resumeData)
    }

    @Test func replacingResumeDataRemovesOnlyAnAbandonedPartialFile() throws {
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let abandonedFileURL = try makePartialFile()
        let continuedFileURL = try makePartialFile()
        defer { try? FileManager.default.removeItem(at: continuedFileURL) }
        let continuedData = try makeResumeData(partialFileName: continuedFileURL.lastPathComponent)

        makeStore().store(try makeResumeData(partialFileName: abandonedFileURL.lastPathComponent), for: descriptor)
        makeStore().store(continuedData, for: descriptor)
        makeStore().store(continuedData, for: descriptor)

        #expect(!FileManager.default.fileExists(atPath: abandonedFileURL.path))
        #expect(FileManager.default.fileExists(atPath: continuedFileURL.path))
    }

    @Test func resumeDataThatCannotBeSavedLeavesNoPartialFile() throws {
        defer { try? FileManager.default.removeItem(at: rootURL) }
        // A file in place of the folder makes saving impossible.
        try Data([1]).write(to: rootURL)
        let partialFileURL = try makePartialFile()

        makeStore().store(try makeResumeData(partialFileName: partialFileURL.lastPathComponent), for: descriptor)

        #expect(!FileManager.default.fileExists(atPath: partialFileURL.path))
        #expect(makeStore().take(for: descriptor) == nil)
    }

    @Test func unreadableStorageStartsFromTheBeginning() throws {
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let store = makeStore()
        store.store(try makeResumeData(partialFileName: "a.tmp"), for: descriptor)
        try Data([0, 1, 2]).write(to: #require(store.fileURLProvider()))

        #expect(store.take(for: descriptor) == nil)
    }

    private func makeStore() -> ResumableDownloadResumeDataStore {
        ResumableDownloadResumeDataStore(
            fileManager: .default,
            jobURLProvider: { rootURL.appendingPathComponent("job.json") }
        )
    }

    private func makePartialFile() throws -> URL {
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).tmp")
        try Data([1]).write(to: fileURL)
        return fileURL
    }

    /// The part of the system's archive that names the partial file.
    private func makeResumeData(partialFileName: String) throws -> Data {
        try PropertyListSerialization.data(
            fromPropertyList: ["$objects": ["$null", "", partialFileName]],
            format: .binary,
            options: 0
        )
    }
}
