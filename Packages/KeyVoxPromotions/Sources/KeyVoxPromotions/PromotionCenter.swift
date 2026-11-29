import KeyVoxState
import Foundation

@MainActor
public final class PromotionCenter: StatePublishing {
    /// The campaign the schedule shows first.
    @StateValue public private(set) var currentCampaign: PromotionCampaign?
    /// Every campaign the user can browse, in manifest order; `currentCampaign` is one of them.
    @StateValue public private(set) var campaigns: [PromotionCampaign] = []

    private let repository: PromotionManifestRepository
    private let stateStore: PromotionStateStore
    private let audience: PromotionAudience
    private let previewCampaignID: String?
    private let nowProvider: @Sendable () -> Date
    private var refreshTask: Task<Void, Never>?

    public init(
        repository: PromotionManifestRepository,
        stateStore: PromotionStateStore,
        audience: PromotionAudience,
        previewCampaignID: String? = nil,
        initialManifest: PromotionManifest? = nil,
        nowProvider: @escaping @Sendable () -> Date = Date.init
    ) {
        self.repository = repository
        self.stateStore = stateStore
        self.audience = audience
        self.previewCampaignID = previewCampaignID
        self.nowProvider = nowProvider

        let now = nowProvider()
        let initialSelection = initialManifest.map {
            PromotionSelector.select(
                manifest: $0,
                audience: audience,
                now: now,
                previousState: stateStore.selectionState(),
                previewCampaignID: previewCampaignID
            )
        }
        currentCampaign = initialSelection?.campaign
        campaigns = initialManifest.map {
            PromotionSelector.campaigns(
                manifest: $0,
                audience: audience,
                now: now,
                previewCampaignID: previewCampaignID
            )
        } ?? []
        if previewCampaignID == nil {
            stateStore.setSelectionState(initialSelection?.state)
        }
    }

    deinit {
        refreshTask?.cancel()
    }

    public func refresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            _ = try? await repository.loadManifest()
        }
    }
}
