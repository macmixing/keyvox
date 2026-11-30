import Foundation

public struct PromotionManifest: Codable, Equatable, Sendable {
    public static let supportedSchemaVersion = 2

    public let schemaVersion: Int
    public let campaigns: [PromotionCampaign]

    public init(
        schemaVersion: Int = PromotionManifest.supportedSchemaVersion,
        campaigns: [PromotionCampaign]
    ) {
        self.schemaVersion = schemaVersion
        self.campaigns = campaigns
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, campaigns
    }

    /// Reads campaigns one by one, so a campaign this package cannot read drops only itself.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        campaigns = try container.decode(PromotionLossyList<PromotionCampaign>.self, forKey: .campaigns).elements
    }
}
