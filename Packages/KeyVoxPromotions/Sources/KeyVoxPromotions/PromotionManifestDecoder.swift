import Foundation

public enum PromotionManifestError: Error, Equatable {
    case unsupportedSchemaVersion(Int)
    case emptyCampaignID
    case missingTarget(String)
    case invalidMinimumAppVersion(String)
    case invalidIcon(String)
    case invalidCopy(String)
    case incompleteAction(String)
    case invalidAction(String)
    case invalidURL(String)
    case invalidCondition(String)
    case invalidDateRange(String)
}

/// Reads a manifest. Only a manifest-wide problem rejects it; a campaign that cannot be read,
/// fails `PromotionCampaignValidator`, or repeats an earlier campaign's ID is left out on its own.
public enum PromotionManifestDecoder {
    public static func decode(_ data: Data) throws -> PromotionManifest {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let manifest = try decoder.decode(PromotionManifest.self, from: data)
        try validate(manifest)
        return PromotionManifest(
            schemaVersion: manifest.schemaVersion,
            selection: manifest.selection,
            campaigns: validCampaigns(in: manifest.campaigns)
        )
    }

    /// Checks what applies to the whole manifest.
    public static func validate(_ manifest: PromotionManifest) throws {
        guard manifest.schemaVersion == PromotionManifest.supportedSchemaVersion else {
            throw PromotionManifestError.unsupportedSchemaVersion(manifest.schemaVersion)
        }
    }

    /// The campaigns that pass validation, keeping the first campaign for each ID. Wording for a
    /// language that fails validation is left out for that language alone.
    static func validCampaigns(in campaigns: [PromotionCampaign]) -> [PromotionCampaign] {
        var campaignIDs = Set<String>()
        return campaigns.map(PromotionCampaignValidator.keepingValidLocalizations).filter { campaign in
            guard (try? PromotionCampaignValidator.validate(campaign)) != nil else { return false }
            return campaignIDs.insert(campaign.id.trimmingCharacters(in: .whitespacesAndNewlines)).inserted
        }
    }
}
