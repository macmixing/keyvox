import Foundation

/// Debug choices for campaigns that hide once their button is used: showing them anyway, and
/// forgetting that some or all of them were used.
public struct PromotionUsedCampaignOptions: Equatable, Sendable {
    /// Which used campaigns to forget at startup.
    public enum Forgetting: Equatable, Sendable {
        case none
        case all
        case campaigns(Set<String>)
    }

    /// Shows used campaigns without forgetting that they were used.
    public let showsUsedCampaigns: Bool
    public let forgetting: Forgetting

    public init(showsUsedCampaigns: Bool = false, forgetting: Forgetting = .none) {
        self.showsUsedCampaigns = showsUsedCampaigns
        self.forgetting = forgetting
    }

    /// Reads a reset value: `all`, or campaign IDs separated by commas; anything else forgets none.
    public init(showsUsedCampaigns: Bool, resetValue: String?) {
        let ids = Set(
            (resetValue ?? "")
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )
        let forgetting: Forgetting
        if ids.contains(where: { $0.lowercased() == "all" }) {
            forgetting = .all
        } else if ids.isEmpty {
            forgetting = .none
        } else {
            forgetting = .campaigns(ids)
        }
        self.init(showsUsedCampaigns: showsUsedCampaigns, forgetting: forgetting)
    }
}
