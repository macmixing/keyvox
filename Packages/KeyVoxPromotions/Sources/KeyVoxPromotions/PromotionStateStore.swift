import Foundation

/// Keeps a promotion center's cached manifest, rotation, and used campaigns, in user defaults or,
/// where Foundation does not save user defaults to disk, in a file.
public final class PromotionStateStore: @unchecked Sendable {
    private enum Key {
        static let cachedManifestData = "CachedManifestData"
        static let selectionState = "SelectionState"
        static let usedCampaignIDs = "UsedCampaignIDs"
    }

    private enum Storage {
        case defaults(UserDefaults, namespace: String)
        case file(URL)
    }

    private let storage: Storage
    private let lock = NSLock()
    /// The file's values, keyed like the defaults; read once and written whole on each change.
    private var fileValues: [String: Data] = [:]

    public init(defaults: UserDefaults, namespace: String) {
        storage = .defaults(defaults, namespace: namespace)
    }

    /// Keeps the state in a JSON file at `fileURL`, for platforms such as Android where user
    /// defaults stay in memory and are lost when the process ends.
    public init(fileURL: URL) {
        storage = .file(fileURL)
        if let data = try? Data(contentsOf: fileURL),
           let values = try? JSONDecoder().decode([String: Data].self, from: data) {
            fileValues = values
        }
    }

    func cachedManifestData() -> Data? {
        data(forKey: Key.cachedManifestData)
    }

    func setCachedManifestData(_ data: Data) {
        setData(data, forKey: Key.cachedManifestData)
    }

    func selectionState() -> PromotionSelectionState? {
        guard let data = data(forKey: Key.selectionState) else { return nil }
        return try? JSONDecoder().decode(PromotionSelectionState.self, from: data)
    }

    func setSelectionState(_ state: PromotionSelectionState?) {
        setData(state.flatMap { try? JSONEncoder().encode($0) }, forKey: Key.selectionState)
    }

    /// The campaigns whose button was used and that hide after it.
    func usedCampaignIDs() -> Set<String> {
        guard let data = data(forKey: Key.usedCampaignIDs),
              let campaignIDs = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Set(campaignIDs)
    }

    func setUsedCampaignIDs(_ campaignIDs: Set<String>) {
        let data = campaignIDs.isEmpty ? nil : try? JSONEncoder().encode(campaignIDs.sorted())
        setData(data, forKey: Key.usedCampaignIDs)
    }

    private func data(forKey key: String) -> Data? {
        switch storage {
        case .defaults(let defaults, let namespace):
            return defaults.data(forKey: "\(namespace).\(key)")
        case .file:
            lock.lock()
            defer { lock.unlock() }
            return fileValues[key]
        }
    }

    /// Stores `data`, or removes the value when it is nil.
    private func setData(_ data: Data?, forKey key: String) {
        switch storage {
        case .defaults(let defaults, let namespace):
            if let data {
                defaults.set(data, forKey: "\(namespace).\(key)")
            } else {
                defaults.removeObject(forKey: "\(namespace).\(key)")
            }
        case .file(let fileURL):
            lock.lock()
            fileValues[key] = data
            let values = fileValues
            lock.unlock()
            guard let encoded = try? JSONEncoder().encode(values) else { return }
            try? FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? encoded.write(to: fileURL, options: .atomic)
        }
    }
}
