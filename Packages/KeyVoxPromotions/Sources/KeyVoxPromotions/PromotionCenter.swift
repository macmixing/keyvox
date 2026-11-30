import KeyVoxState
import Foundation

@MainActor
public final class PromotionCenter: StatePublishing {
    /// The campaign that leads: the first one the user can make go away, or, once only lasting
    /// campaigns are left, the one whose turn it is.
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
    /// Whether the app went to the background since it last came to the front; only a return from
    /// the background passes the turn, never the launch or a brief interruption.
    private var wentToBackground = false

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

    /// Call when the app goes to the background, so its next return to the front passes the turn.
    public func appDidEnterBackground() {
        wentToBackground = true
    }

    /// Call each time the app comes to the front: after a stay in the background, once only lasting
    /// campaigns are left, the next one takes its turn leading; the manifest is fetched again.
    public func appDidBecomeActive() {
        if wentToBackground {
            wentToBackground = false
            passTurn()
        }
        refresh()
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
        campaigns = PromotionSelector.campaigns(
            manifest: manifest,
            audience: audience,
            now: now,
            previewCampaignID: previewCampaignID,
            hiddenCampaignIDs: hiddenCampaignIDs
        )
    }
}
