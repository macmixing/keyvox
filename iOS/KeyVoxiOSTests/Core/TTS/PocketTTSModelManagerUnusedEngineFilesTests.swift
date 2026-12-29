import Foundation
import Testing
@testable import KeyVox_iOS

@MainActor
struct PocketTTSModelManagerUnusedEngineFilesTests {
    @Test func anEngineFromAnEarlierVersionStaysInstalledWithoutItsUnusedFiles() throws {
        let install = try EngineInstall()
        defer { install.remove() }
        try install.writeFiles(install.enginePaths + [install.unusedPath])
        try install.writeManifest(listing: install.enginePaths + [install.unusedPath])

        let manager = install.makeManager()

        #expect(manager.isSharedModelReady())
        #expect(install.exists(install.unusedPath) == false)
        #expect(install.enginePaths.allSatisfy(install.exists))
    }

    @Test func aCleanupStoppedHalfwayFinishesAtTheNextStart() throws {
        let install = try EngineInstall()
        defer { install.remove() }
        try install.writeFiles(install.enginePaths + [install.unusedPath])
        try install.writeManifest(listing: install.enginePaths)

        let manager = install.makeManager()

        #expect(manager.isSharedModelReady())
        #expect(install.exists(install.unusedPath) == false)
    }

    @Test func anInstallThatIsNotFinishedKeepsEveryFile() throws {
        let install = try EngineInstall()
        defer { install.remove() }
        try install.writeFiles(install.enginePaths + [install.unusedPath])
        try install.writeManifest(listing: install.enginePaths + [install.unusedPath])
        try install.saveEngineDownloadJob()

        _ = install.makeManager()

        #expect(install.exists(install.unusedPath))
    }
}

/// A Speak engine install with small files in a temporary App Group container.
@MainActor
private struct EngineInstall {
    let enginePaths = PocketTTSModelCatalog.sharedModelDescriptor.artifacts.map(\.relativePath)
    let unusedPath = "Model/unused.mlmodelc/weights/weight.bin"

    private let containerURL: URL
    private let fileManager: ContainerFileManager
    private let rootURL: URL
    private let contents = Data([1, 2, 3])

    init() throws {
        containerURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        fileManager = ContainerFileManager(containerURL: containerURL)
        rootURL = try #require(SharedPaths.pocketTTSRootDirectoryURL(fileManager: fileManager))
    }

    func writeFiles(_ relativePaths: [String]) throws {
        for relativePath in relativePaths {
            let fileURL = rootURL.appendingPathComponent(relativePath, isDirectory: false)
            try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: fileURL)
        }
    }

    func writeManifest(listing relativePaths: [String]) throws {
        let manifest = PocketTTSInstallManifest(
            sourceRepository: PocketTTSModelCatalog.repositoryID,
            artifactSizesByRelativePath: Dictionary(
                uniqueKeysWithValues: relativePaths.map { ($0, Int64(contents.count)) }
            )
        )
        try PocketTTSModelManager.writeManifest(manifest, to: rootURL)
    }

    func saveEngineDownloadJob() throws {
        try jobStore.save(
            PocketTTSBackgroundDownloadJob(target: .sharedModel, descriptor: PocketTTSModelCatalog.sharedModelDescriptor)
        )
    }

    private var jobStore: PocketTTSBackgroundDownloadJobStore {
        let fileManager = fileManager
        return PocketTTSBackgroundDownloadJobStore(
            fileManager: fileManager,
            jobURLProvider: { SharedPaths.pocketTTSDownloadJobURL(fileManager: fileManager) }
        )
    }

    func makeManager() -> PocketTTSModelManager {
        let fileManager = fileManager
        return PocketTTSModelManager(
            fileManager: fileManager,
            backgroundDownloadCoordinator: PocketTTSBackgroundDownloadCoordinator(
                fileManager: fileManager,
                jobStore: jobStore,
                stagingRootProvider: { try PocketTTSModelManager.makeStagingRootURL(fileManager: fileManager, target: $0) }
            )
        )
    }

    func exists(_ relativePath: String) -> Bool {
        fileManager.fileExists(atPath: rootURL.appendingPathComponent(relativePath, isDirectory: false).path)
    }

    func remove() {
        try? FileManager.default.removeItem(at: containerURL)
    }
}

private final class ContainerFileManager: FileManager {
    private let stubContainerURL: URL

    init(containerURL: URL) {
        stubContainerURL = containerURL
        super.init()
    }

    override func containerURL(forSecurityApplicationGroupIdentifier groupIdentifier: String) -> URL? {
        stubContainerURL
    }
}
