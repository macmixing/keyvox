import Foundation

/// The lasting campaign whose turn it is to lead, for when only campaigns the user cannot make go
/// away are left.
public struct PromotionSelectionState: Codable, Equatable, Sendable {
    public let campaignID: String

    public init(campaignID: String) {
        self.campaignID = campaignID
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

    /// The campaign that leads. The first campaign in manifest order that the user can make go away
    /// leads, so new promotions lead until the user is done with them; once only lasting campaigns
    /// are left, the one whose turn it is leads, or the first of them.
    static func select(
        manifest: PromotionManifest,
        audience: PromotionAudience,
        now: Date,
        turnCampaignID: String?,
        previewCampaignID: String?,
        hiddenCampaignIDs: Set<String> = []
    ) -> PromotionCampaign? {
        let eligibleCampaigns = campaigns(
            manifest: manifest,
            audience: audience,
            now: now,
            previewCampaignID: previewCampaignID,
            hiddenCampaignIDs: hiddenCampaignIDs
        )
        if previewCampaignID != nil {
            return eligibleCampaigns.first
        }
        if let leading = eligibleCampaigns.first(where: \.canGoAway) {
            return leading
        }
        guard let turnCampaignID else { return eligibleCampaigns.first }
        return eligibleCampaigns.first { $0.id == turnCampaignID }
            ?? campaign(after: turnCampaignID, in: manifest, among: eligibleCampaigns)
            ?? eligibleCampaigns.first
    }

    /// The lasting campaign whose turn comes after `campaignID`'s, in manifest order and wrapping
    /// around, or nil while a campaign the user can make go away leads.
    static func nextTurn(
        after campaignID: String,
        manifest: PromotionManifest,
        audience: PromotionAudience,
        now: Date,
        hiddenCampaignIDs: Set<String> = []
    ) -> PromotionCampaign? {
        let eligibleCampaigns = campaigns(
            manifest: manifest,
            audience: audience,
            now: now,
            previewCampaignID: nil,
            hiddenCampaignIDs: hiddenCampaignIDs
        )
        guard !eligibleCampaigns.contains(where: \.canGoAway) else { return nil }
        return campaign(after: campaignID, in: manifest, among: eligibleCampaigns) ?? eligibleCampaigns.first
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
