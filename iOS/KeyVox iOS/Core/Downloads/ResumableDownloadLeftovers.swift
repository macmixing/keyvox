import Foundation

/// The partial files of downloads that nothing can continue, as when the app was closed in the middle of one or the
/// disk was full.
enum ResumableDownloadLeftovers {
    private static let partialFilePrefix = "CFNetworkDownload_"

    /// Only for launch, before any download starts: a running download's partial file is in no store.
    static func removeAll(
        exceptPartialFilesOf stores: [ResumableDownloadResumeDataStore],
        fileManager: FileManager
    ) {
        let directoryURL = fileManager.temporaryDirectory
        let names = (try? fileManager.contentsOfDirectory(atPath: directoryURL.path)) ?? []
        let partialFileNames = names.filter { $0.hasPrefix(partialFilePrefix) }
        guard !partialFileNames.isEmpty else { return }

        let continuableNames = Set(stores.flatMap(\.partialFileURLs).map(\.lastPathComponent))
        for name in partialFileNames where !continuableNames.contains(name) {
            try? fileManager.removeItem(at: directoryURL.appendingPathComponent(name, isDirectory: false))
        }
    }
}
