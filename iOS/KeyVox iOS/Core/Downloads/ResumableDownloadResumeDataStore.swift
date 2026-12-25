import Foundation

/// Keeps what the system needs to continue interrupted downloads, across launches, until a new task claims it.
struct ResumableDownloadResumeDataStore {
    let fileManager: FileManager
    let fileURLProvider: () -> URL?

    /// Stored next to the job whose artifacts it belongs to.
    init(fileManager: FileManager, jobURLProvider: @escaping () -> URL?) {
        self.fileManager = fileManager
        self.fileURLProvider = {
            jobURLProvider()?
                .deletingPathExtension()
                .appendingPathExtension("resume-data.plist")
        }
    }

    /// The received bytes of every download that can be continued.
    var partialFileURLs: [URL] {
        load().values.flatMap(partialFileURLs(in:))
    }

    /// Resume data describes one state of the partial file and corrupts the download if used again, so it is
    /// removed as it is handed out.
    func take(for descriptor: ResumableDownloadTaskDescriptor) -> Data? {
        var entries = load()
        guard let resumeData = entries.removeValue(forKey: descriptor.key) else { return nil }
        return save(entries) ? resumeData : nil
    }

    func store(_ resumeData: Data, for descriptor: ResumableDownloadTaskDescriptor) {
        var entries = load()
        let replacedData = entries.updateValue(resumeData, forKey: descriptor.key)
        guard save(entries) else {
            removePartialFile(of: resumeData)
            return
        }
        if let replacedData, partialFileURLs(in: replacedData) != partialFileURLs(in: resumeData) {
            removePartialFile(of: replacedData)
        }
    }

    func discard(where shouldDiscard: (ResumableDownloadTaskDescriptor) -> Bool) {
        let entries = load()
        let discardedEntries = entries.filter { key, _ in
            ResumableDownloadTaskDescriptor(encoded: key).map(shouldDiscard) ?? true
        }
        guard !discardedEntries.isEmpty else { return }
        save(entries.filter { discardedEntries[$0.key] == nil })
        discardedEntries.values.forEach(removePartialFile(of:))
    }

    /// The system never deletes the bytes of a download that is not continued.
    func removePartialFile(of resumeData: Data) {
        partialFileURLs(in: resumeData).forEach { try? fileManager.removeItem(at: $0) }
    }

    /// The received bytes stay in the temporary directory, in a file named only inside the archived resume data.
    private func partialFileURLs(in resumeData: Data) -> [URL] {
        guard let archive = try? PropertyListSerialization.propertyList(from: resumeData, format: nil),
              let objects = (archive as? [String: Any])?["$objects"] as? [Any] else {
            return []
        }
        return objects
            .compactMap { $0 as? String }
            .filter { ($0 as NSString).pathExtension == "tmp" && ($0 as NSString).lastPathComponent == $0 }
            .map { fileManager.temporaryDirectory.appendingPathComponent($0, isDirectory: false) }
            .filter { fileManager.fileExists(atPath: $0.path) }
    }

    private func load() -> [String: Data] {
        guard let fileURL = fileURLProvider(),
              let data = try? Data(contentsOf: fileURL) else {
            return [:]
        }
        return (try? PropertyListDecoder().decode([String: Data].self, from: data)) ?? [:]
    }

    @discardableResult
    private func save(_ entries: [String: Data]) -> Bool {
        guard let fileURL = fileURLProvider() else { return false }
        guard !entries.isEmpty else {
            try? fileManager.removeItem(at: fileURL)
            return !fileManager.fileExists(atPath: fileURL.path)
        }
        try? fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return (try? encoder.encode(entries).write(to: fileURL, options: .atomic)) != nil
    }
}
