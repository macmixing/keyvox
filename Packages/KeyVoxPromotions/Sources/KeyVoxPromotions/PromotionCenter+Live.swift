import Foundation

public extension PromotionCenter {
    /// Keeps the state in `defaults`, or, given a `stateDirectory`, in a file there for each
    /// namespace, for platforms whose user defaults are not saved to disk.
    convenience init(
        platform: PromotionPlatform,
        appVersion: String,
        defaults: UserDefaults,
        usesBundledManifest: Bool,
        previewCampaignID: String?,
        screens: Set<String> = [],
        facts: Set<String> = [],
        usedCampaignOptions: PromotionUsedCampaignOptions = PromotionUsedCampaignOptions(),
        stateDirectory: URL? = nil
    ) {
        let isPreview = usesBundledManifest || previewCampaignID != nil
        let namespace = isPreview
            ? PromotionDefaults.previewStateNamespace
            : PromotionDefaults.productionStateNamespace
        let stateStore = stateDirectory.map {
            PromotionStateStore.shared(fileURL: $0.appendingPathComponent("\(namespace).json"))
        } ?? PromotionStateStore(defaults: defaults, namespace: namespace)
        let source: PromotionManifestSource = usesBundledManifest
            ? .bundled
            : .remote(PromotionDefaults.manifestURL)
        let repository = PromotionManifestRepository(
            source: source,
            stateStore: stateStore
        )
        let initialManifest = PromotionManifestRepository.startupManifest(
            source: source,
            stateStore: stateStore
        )
        self.init(
            repository: repository,
            stateStore: stateStore,
            audience: PromotionAudience(
                platform: platform,
                appVersion: appVersion,
                screens: screens,
                facts: facts
            ),
            previewCampaignID: previewCampaignID,
            initialManifest: initialManifest,
            usedCampaignOptions: usedCampaignOptions
        )
    }
}
