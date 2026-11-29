import Foundation

public struct PromotionManifest: Codable, Equatable, Sendable {
    public static let supportedSchemaVersion = 2

    public let schemaVersion: Int
    public let selection: PromotionSelectionPolicy
    public let campaigns: [PromotionCampaign]

    public init(
        schemaVersion: Int = PromotionManifest.supportedSchemaVersion,
        selection: PromotionSelectionPolicy,
        campaigns: [PromotionCampaign]
    ) {
        self.schemaVersion = schemaVersion
        self.selection = selection
        self.campaigns = campaigns
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, selection, campaigns
    }

    /// Reads campaigns one by one, so a campaign this package cannot read drops only itself, and
    /// shows campaigns without rotating when the selection cannot be read.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        selection = (try? container.decodeIfPresent(PromotionSelectionPolicy.self, forKey: .selection))
            ?? PromotionSelectionPolicy(mode: .static)
        campaigns = try container.decode(PromotionLossyList<PromotionCampaign>.self, forKey: .campaigns).elements
    }
}

public struct PromotionSelectionPolicy: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, Sendable {
        case `static`
        case rotating
    }

    private enum CodingKeys: String, CodingKey {
        case mode, intervalHours
    }

    public let mode: Mode
    public let intervalHours: Double?

    public init(mode: Mode, intervalHours: Double? = nil) {
        self.mode = mode
        self.intervalHours = intervalHours
    }

    /// A mode this package does not know shows campaigns without rotating them.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mode = (try? container.decode(Mode.self, forKey: .mode)) ?? .static
        intervalHours = try? container.decodeIfPresent(Double.self, forKey: .intervalHours)
    }

    /// The rotation interval, or nil when the manifest gives none that is positive.
    var interval: TimeInterval? {
        guard let intervalHours, intervalHours > 0 else { return nil }
        return intervalHours * 60 * 60
    }
}
