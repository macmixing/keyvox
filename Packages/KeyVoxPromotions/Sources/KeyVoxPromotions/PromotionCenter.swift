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
    private var audience: PromotionAudience
    private let previewCampaignID: String?
    private let manifest: PromotionManifest?
    private let usedCampaignOptions: PromotionUsedCampaignOptions
    private let nowProvider: @Sendable () -> Date
    private var refreshTask: Task<Void, Never>?

    public init(
        repository: PromotionManifestRepository,
        stateStore: PromotionStateStore,
        audience: PromotionAudience,
        previewCampaignID: String? = nil,
        initialManifest: PromotionManifest? = nil,
        usedCampaignOptions: PromotionUsedCampaignOptions = PromotionUsedCampaignOptions(),
        nowProvider: @escaping @Sendable () -> Date = Date.init
    ) {
        self.repository = repository
        self.stateStore = stateStore
        self.audience = audience
        self.previewCampaignID = previewCampaignID
        self.manifest = initialManifest
        self.usedCampaignOptions = usedCampaignOptions
        self.nowProvider = nowProvider
        switch usedCampaignOptions.forgetting {
        case .none:
            break
        case .all:
            stateStore.setUsedCampaignIDs([])
        case .campaigns(let campaignIDs):
            stateStore.setUsedCampaignIDs(stateStore.usedCampaignIDs().subtracting(campaignIDs))
        }
        select()
    }

    /// Records that a campaign's button was used; a campaign that hides after it stops showing.
    public func recordAction(forCampaignID campaignID: String) {
        guard manifest?.campaigns.first(where: { $0.id == campaignID })?.hideAfterAction == true else { return }
        stateStore.setUsedCampaignIDs(stateStore.usedCampaignIDs().union([campaignID]))
        select()
    }

    /// Hides a campaign whose card offers a close button, for good, as its button would.
    public func dismissCampaign(withID campaignID: String) {
        guard manifest?.campaigns.first(where: { $0.id == campaignID })?.dismissible == true else { return }
        stateStore.setUsedCampaignIDs(stateStore.usedCampaignIDs().union([campaignID]))
        select()
    }

    /// Replaces the facts about the user, showing or hiding campaigns whose `showWhile` changed.
    public func updateFacts(_ facts: Set<String>) {
        guard facts != audience.facts else { return }
        audience.facts = facts
        select()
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

    private func select() {
        guard let manifest else {
            currentCampaign = nil
            campaigns = []
            return
        }
        let now = nowProvider()
        let hiddenCampaignIDs = usedCampaignOptions.showsUsedCampaigns ? [] : stateStore.usedCampaignIDs()
        let selection = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            previousState: stateStore.selectionState(),
            previewCampaignID: previewCampaignID,
            hiddenCampaignIDs: hiddenCampaignIDs
        )
        currentCampaign = selection.campaign
        campaigns = PromotionSelector.campaigns(
            manifest: manifest,
            audience: audience,
            now: now,
            previewCampaignID: previewCampaignID,
            hiddenCampaignIDs: hiddenCampaignIDs
        )
        if previewCampaignID == nil {
            stateStore.setSelectionState(selection.state)
        }
    }
}
