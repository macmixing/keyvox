import Foundation

/// The campaigns a host shows and the one that leads, so a host can tell a change of only the
/// leading campaign, such as when the app comes back to the front, from a change to the list.
public struct PromotionLead: Equatable, Sendable {
    public let campaignIDs: [String]
    public let leadingID: String?

    public init(campaignIDs: [String], leadingID: String?) {
        self.campaignIDs = campaignIDs
        self.leadingID = leadingID
    }

    /// Whether `next` changes only the leading campaign, leaving the list as it was.
    public func changesOnlyLead(to next: PromotionLead) -> Bool {
        next.campaignIDs == campaignIDs && next.leadingID != nil && next.leadingID != leadingID
    }
}
