import Foundation

/// Checks one campaign's content; a campaign that fails is left out of the manifest on its own.
public enum PromotionCampaignValidator {
    public static func validate(_ campaign: PromotionCampaign) throws {
        let id = campaign.id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.isEmpty == false else {
            throw PromotionManifestError.emptyCampaignID
        }
        guard campaign.targets.isEmpty == false else {
            throw PromotionManifestError.missingTarget(id)
        }
        for target in campaign.targets {
            if let minimumAppVersion = target.minimumAppVersion,
               PromotionVersion(minimumAppVersion) == nil {
                throw PromotionManifestError.invalidMinimumAppVersion(id)
            }
        }

        switch campaign.icon.kind {
        case .systemImage, .asset:
            guard campaign.icon.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
                throw PromotionManifestError.invalidIcon(id)
            }
        case .appBundleIcon:
            guard campaign.icon.name == nil else {
                throw PromotionManifestError.invalidIcon(id)
            }
        }

        guard isPresent(campaign.title), isPresent(campaign.message) else {
            throw PromotionManifestError.invalidCopy(id)
        }
        guard (campaign.buttonTitle == nil) == (campaign.action == nil) else {
            throw PromotionManifestError.incompleteAction(id)
        }
        if let buttonTitle = campaign.buttonTitle, !isPresent(buttonTitle) {
            throw PromotionManifestError.invalidCopy(id)
        }
        for copy in (campaign.localizations ?? [:]).values where !isValid(copy, in: campaign) {
            throw PromotionManifestError.invalidCopy(id)
        }
        switch campaign.action {
        case .web(let url):
            try validateHTTPSURL(url, campaignID: id)
        case .screen(let name):
            guard isPresent(name) else {
                throw PromotionManifestError.invalidAction(id)
            }
        case nil:
            break
        }
        if let sharing = campaign.sharing {
            try validateHTTPSURL(sharing.url, campaignID: id)
        }
        guard campaign.showWhile.allSatisfy(isPresent) else {
            throw PromotionManifestError.invalidCondition(id)
        }
        if let startsAt = campaign.startsAt, let endsAt = campaign.endsAt, startsAt >= endsAt {
            throw PromotionManifestError.invalidDateRange(id)
        }
    }

    /// The campaign with only the languages whose wording is valid. A share title is left out of
    /// each language when the campaign has no sharing, so that language's wording still shows.
    static func keepingValidLocalizations(_ campaign: PromotionCampaign) -> PromotionCampaign {
        guard let localizations = campaign.localizations else { return campaign }
        let fitted = localizations.mapValues { copy in
            campaign.sharing == nil && copy.sharingTitle != nil
                ? PromotionLocalizedCopy(title: copy.title, message: copy.message, buttonTitle: copy.buttonTitle)
                : copy
        }
        let valid = fitted.filter { isValid($0.value, in: campaign) }
        guard valid != localizations else { return campaign }
        return PromotionCampaign(
            id: campaign.id,
            targets: campaign.targets,
            icon: campaign.icon,
            title: campaign.title,
            message: campaign.message,
            buttonTitle: campaign.buttonTitle,
            action: campaign.action,
            sharing: campaign.sharing,
            startsAt: campaign.startsAt,
            endsAt: campaign.endsAt,
            localizations: valid.isEmpty ? nil : valid,
            showWhile: campaign.showWhile,
            hideAfterAction: campaign.hideAfterAction,
            dismissible: campaign.dismissible
        )
    }

    private static func isValid(_ copy: PromotionLocalizedCopy, in campaign: PromotionCampaign) -> Bool {
        isPresent(copy.title)
            && isPresent(copy.message)
            && copy.buttonTitle.map(isPresent) != false
            && copy.sharingTitle.map(isPresent) != false
            && (copy.buttonTitle == nil || campaign.action != nil)
            && (copy.sharingTitle == nil || campaign.sharing != nil)
    }

    private static func isPresent(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    private static func validateHTTPSURL(_ url: URL, campaignID: String) throws {
        guard url.scheme?.lowercased() == "https", url.host?.isEmpty == false else {
            throw PromotionManifestError.invalidURL(campaignID)
        }
    }
}
