import Foundation

public struct PromotionSelectionState: Codable, Equatable, Sendable {
    public let campaignID: String
    public let selectedAt: Date

    public init(campaignID: String, selectedAt: Date) {
        self.campaignID = campaignID
        self.selectedAt = selectedAt
    }
}

enum PromotionSelector {
    /// Every campaign the audience can browse, in manifest order: the eligible campaigns, or
    /// only the previewed one while previewing.
    static func campaigns(
        manifest: PromotionManifest,
        audience: PromotionAudience,
        now: Date,
        previewCampaignID: String?,
        hiddenCampaignIDs: Set<String> = []
    ) -> [PromotionCampaign] {
        if let previewCampaignID {
            return manifest.campaigns.filter {
                $0.id == previewCampaignID
                    && PromotionEligibility.isEligible($0, audience: audience, now: now, ignoresAvailability: true)
            }
        }
        return PromotionEligibility.eligibleCampaigns(
            in: manifest,
            audience: audience,
            now: now,
            hiddenCampaignIDs: hiddenCampaignIDs
        )
    }

    static func select(
        manifest: PromotionManifest,
        audience: PromotionAudience,
        now: Date,
        previousState: PromotionSelectionState?,
        previewCampaignID: String?,
        hiddenCampaignIDs: Set<String> = []
    ) -> (campaign: PromotionCampaign?, state: PromotionSelectionState?) {
        if let previewCampaignID {
            let preview = manifest.campaigns.first {
                $0.id == previewCampaignID
                    && PromotionEligibility.isEligible($0, audience: audience, now: now, ignoresAvailability: true)
            }
            return (preview, previousState)
        }

        let eligibleCampaigns = PromotionEligibility.eligibleCampaigns(
            in: manifest,
            audience: audience,
            now: now,
            hiddenCampaignIDs: hiddenCampaignIDs
        )
        guard let firstCampaign = eligibleCampaigns.first else {
            return (nil, nil)
        }

        guard let previousState else {
            let state = PromotionSelectionState(campaignID: firstCampaign.id, selectedAt: now)
            return (firstCampaign, state)
        }
        guard let previousIndex = eligibleCampaigns.firstIndex(where: { $0.id == previousState.campaignID }) else {
            // The scheduled campaign stopped applying: move on to the next one in manifest order.
            let next = campaign(after: previousState.campaignID, in: manifest, among: eligibleCampaigns)
                ?? firstCampaign
            let state = PromotionSelectionState(campaignID: next.id, selectedAt: now)
            return (next, state)
        }

        let previousCampaign = eligibleCampaigns[previousIndex]
        guard manifest.selection.mode == .rotating,
              let interval = manifest.selection.interval,
              now.timeIntervalSince(previousState.selectedAt) >= interval else {
            return (previousCampaign, previousState)
        }

        let nextIndex = eligibleCampaigns.index(after: previousIndex)
        let selectedCampaign = nextIndex < eligibleCampaigns.endIndex
            ? eligibleCampaigns[nextIndex]
            : firstCampaign
        let state = PromotionSelectionState(campaignID: selectedCampaign.id, selectedAt: now)
        return (selectedCampaign, state)
    }

    /// The first eligible campaign after `campaignID` in manifest order, or nil when none follows
    /// or `campaignID` is no longer in the manifest.
    private static func campaign(
        after campaignID: String,
        in manifest: PromotionManifest,
        among eligibleCampaigns: [PromotionCampaign]
    ) -> PromotionCampaign? {
        guard let manifestIndex = manifest.campaigns.firstIndex(where: { $0.id == campaignID }) else {
            return nil
        }
        let laterIDs = Set(manifest.campaigns[manifest.campaigns.index(after: manifestIndex)...].map(\.id))
        return eligibleCampaigns.first { laterIDs.contains($0.id) }
    }
}
