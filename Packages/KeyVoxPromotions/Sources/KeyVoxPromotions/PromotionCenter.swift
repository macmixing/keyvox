import KeyVoxState
import Foundation

@MainActor
public final class PromotionCenter: StatePublishing {
    /// The campaign that leads: the first one the user can make go away, or, once only lasting
    /// campaigns are left, the one whose turn it is; the turn passes on each launch.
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
        // A launch hands the turn on from the lasting campaign that led before. When that campaign
        // can no longer show, the one after it already leads, so the turn is not passed again; and
        // the turn passes once per launch, however many centers share the store.
        let savedTurnID = stateStore.selectionState()?.campaignID
        select()
        if let savedTurnID, currentCampaign?.id == savedTurnID, stateStore.claimTurnPass() {
            passTurn()
        }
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

    private var hiddenCampaignIDs: Set<String> {
        usedCampaignOptions.showsUsedCampaigns ? [] : stateStore.usedCampaignIDs()
    }

    /// Gives the next lasting campaign its turn leading, when only lasting campaigns are left.
    private func passTurn() {
        guard previewCampaignID == nil, let manifest, let currentCampaign else { return }
        guard let next = PromotionSelector.nextTurn(
            after: currentCampaign.id,
            manifest: manifest,
            audience: audience,
            now: nowProvider(),
            hiddenCampaignIDs: hiddenCampaignIDs
        ) else { return }
        stateStore.setSelectionState(PromotionSelectionState(campaignID: next.id))
        select()
    }

    private func select() {
        guard let manifest else {
            currentCampaign = nil
            campaigns = []
            return
        }
        let now = nowProvider()
        let hiddenCampaignIDs = hiddenCampaignIDs
        currentCampaign = PromotionSelector.select(
            manifest: manifest,
            audience: audience,
            now: now,
            turnCampaignID: stateStore.selectionState()?.campaignID,
            previewCampaignID: previewCampaignID,
            hiddenCampaignIDs: hiddenCampaignIDs
        )
        // Remembers which lasting campaign leads, so the next launch passes the turn from it.
        if previewCampaignID == nil, let currentCampaign, !currentCampaign.canGoAway,
           stateStore.selectionState()?.campaignID != currentCampaign.id {
            stateStore.setSelectionState(PromotionSelectionState(campaignID: currentCampaign.id))
        }
        campaigns = PromotionSelector.campaigns(
            manifest: manifest,
            audience: audience,
            now: now,
            previewCampaignID: previewCampaignID,
            hiddenCampaignIDs: hiddenCampaignIDs
        )
    }
}
