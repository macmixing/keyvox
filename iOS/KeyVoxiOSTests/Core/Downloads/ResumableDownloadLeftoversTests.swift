import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct ResumableDownloadLeftoversTests {
    @Test func onlyPartialFilesThatNothingCanContinueAreRemoved() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let fileManager = TemporaryDirectoryFileManager(directoryURL: rootURL.appendingPathComponent("tmp"))
        try fileManager.createDirectory(at: fileManager.temporaryDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let names = ["CFNetworkDownload_1.tmp", "CFNetworkDownload_2.tmp", "unrelated.tmp"]
        for name in names {
            try Data([1]).write(to: fileManager.temporaryDirectory.appendingPathComponent(name))
        }
        let store = ResumableDownloadResumeDataStore(
            fileManager: fileManager,
            jobURLProvider: { rootURL.appendingPathComponent("job.json") }
        )
        let resumeData = try PropertyListSerialization.data(
            fromPropertyList: ["$objects": ["$null", names[0]]],
            format: .binary,
            options: 0
        )
        store.store(resumeData, for: ResumableDownloadTaskDescriptor(jobID: UUID(), artifactID: "artifact.bin"))

        ResumableDownloadLeftovers.removeAll(exceptPartialFilesOf: [store], fileManager: fileManager)

        let remainingNames = try fileManager.contentsOfDirectory(atPath: fileManager.temporaryDirectory.path)
        #expect(Set(remainingNames) == [names[0], names[2]])
    }
}

private final class TemporaryDirectoryFileManager: FileManager, @unchecked Sendable {
    private let directoryURL: URL

    init(directoryURL: URL) {
        self.directoryURL = directoryURL
        super.init()
    }

    override var temporaryDirectory: URL { directoryURL }
}
