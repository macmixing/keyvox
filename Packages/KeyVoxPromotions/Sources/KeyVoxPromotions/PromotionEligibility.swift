import Foundation

public struct PromotionAudience: Equatable, Sendable {
    public let platform: PromotionPlatform
    public let appVersion: String
    /// The names of the screens the app can open from a campaign's button.
    public let screens: Set<String>
    /// The facts about the user that hold right now, for campaigns' `showWhile`.
    public var facts: Set<String>

    public init(
        platform: PromotionPlatform,
        appVersion: String,
        screens: Set<String> = [],
        facts: Set<String> = []
    ) {
        self.platform = platform
        self.appVersion = appVersion
        self.screens = screens
        self.facts = facts
    }
}

enum PromotionEligibility {
    /// The campaigns the audience can see, leaving out `hiddenCampaignIDs`, the used campaigns
    /// that hide after their button.
    static func eligibleCampaigns(
        in manifest: PromotionManifest,
        audience: PromotionAudience,
        now: Date,
        hiddenCampaignIDs: Set<String> = []
    ) -> [PromotionCampaign] {
        manifest.campaigns.filter {
            !hiddenCampaignIDs.contains($0.id) && isEligible($0, audience: audience, now: now)
        }
    }

    static func isEligible(
        _ campaign: PromotionCampaign,
        audience: PromotionAudience,
        now: Date,
        ignoresAvailability: Bool = false
    ) -> Bool {
        guard let target = campaign.targets.first(where: { $0.platform == audience.platform }) else {
            return false
        }
        if case .screen(let name) = campaign.action, !audience.screens.contains(name) {
            return false
        }

        if ignoresAvailability {
            return true
        }

        guard Set(campaign.showWhile).isSubset(of: audience.facts) else {
            return false
        }
        if let startsAt = campaign.startsAt, now < startsAt {
            return false
        }
        if let endsAt = campaign.endsAt, now >= endsAt {
            return false
        }
        guard let minimumAppVersion = target.minimumAppVersion else {
            return true
        }
        guard let currentVersion = PromotionVersion(audience.appVersion),
              let minimumVersion = PromotionVersion(minimumAppVersion) else {
            return false
        }
        return currentVersion >= minimumVersion
    }
}
