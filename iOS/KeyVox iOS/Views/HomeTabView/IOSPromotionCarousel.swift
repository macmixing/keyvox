import KeyVoxPromotions
import SwiftUI

/// The Home tab's promotions, one card at a time: it opens on the scheduled campaign, swipes
/// between campaigns, and jumps to one through its page dots. While sliding, a card travels past
/// the screen's margin to its edge; a settled card sits in the margin like the other cards.
struct IOSPromotionCarousel: View {
    let campaigns: [PromotionCampaign]
    @State private var selectedCampaignID: String?
    /// Past the card's outline, so a neighboring card's edge never shows at the screen's edge.
    private static let offScreenAllowance: CGFloat = 4

    /// The distance from the carousel to the screen's edge, so a neighboring card waits just
    /// off-screen instead of peeking into the margin.
    @State private var pageSpacing: CGFloat = AppTheme.screenPadding + offScreenAllowance

    init(campaigns: [PromotionCampaign], scheduledCampaignID: String?) {
        self.campaigns = campaigns
        _selectedCampaignID = State(initialValue: scheduledCampaignID ?? campaigns.first?.id)
    }

    var body: some View {
        if campaigns.count == 1, let campaign = campaigns.first {
            IOSPromotionCard(campaign: campaign)
        } else {
            VStack(spacing: 4) {
                pages
                AppPageIndicator(
                    pageCount: campaigns.count,
                    selectedIndex: selectedIndex,
                    onSelectPage: select
                )
            }
        }
    }

    private var pages: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: pageSpacing) {
                ForEach(campaigns) { campaign in
                    IOSPromotionCard(campaign: campaign)
                        .containerRelativeFrame(.horizontal)
                        .id(campaign.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
        .scrollPosition(id: $selectedCampaignID)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).minX
        } action: { distanceToScreenEdge in
            pageSpacing = max(distanceToScreenEdge, AppTheme.screenPadding) + Self.offScreenAllowance
        }
    }

    private var selectedIndex: Int {
        campaigns.firstIndex { $0.id == selectedCampaignID } ?? 0
    }

    private func select(_ index: Int) {
        withAnimation(.easeInOut(duration: 0.35)) {
            selectedCampaignID = campaigns[index].id
        }
    }
}
