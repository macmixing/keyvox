import KeyVoxPromotions
import SwiftUI

/// The Home tab's promotions, one card at a time: it opens on the scheduled campaign, swipes
/// between campaigns, and jumps to one through its page dots. While sliding, a card travels past
/// the screen's margin to its edge; a settled card sits in the margin like the other cards. Each
/// card keeps its own height, and the carousel resizes to the card it settles on.
struct IOSPromotionCarousel: View {
    let campaigns: [PromotionCampaign]
    @State private var selectedCampaignID: String?
    /// Past the card's outline, so a neighboring card's edge never shows at the screen's edge.
    private static let offScreenAllowance: CGFloat = 4

    /// The distance from the carousel to the screen's edge, so a neighboring card waits just
    /// off-screen instead of peeking into the margin.
    @State private var pageSpacing: CGFloat = AppTheme.screenPadding + offScreenAllowance
    /// Each card's own height, by campaign ID.
    @State private var cardHeights: [String: CGFloat] = [:]
    /// The carousel's height, following the shown card's.
    @State private var displayedHeight: CGFloat?

    init(campaigns: [PromotionCampaign], scheduledCampaignID: String?) {
        self.campaigns = campaigns
        _selectedCampaignID = State(initialValue: scheduledCampaignID ?? campaigns.first?.id)
    }

    var body: some View {
        Group {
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
                // The dots' tap area sits evenly around them; this trims the space it adds before the
                // next section, so the dots sit about as far from the card below as from their card.
                .padding(.bottom, -8)
            }
        }
        // Kept here rather than on the pages, so the selection follows while one card shows alone.
        .onChange(of: campaigns.map(\.id)) { oldIDs, newIDs in
            keepSelection(from: oldIDs, to: newIDs)
        }
    }

    private var pages: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: pageSpacing) {
                    ForEach(campaigns) { campaign in
                        IOSPromotionCard(campaign: campaign)
                            .fixedSize(horizontal: false, vertical: true)
                            .onGeometryChange(for: CGFloat.self) { proxy in
                                proxy.size.height
                            } action: { height in
                                cardHeights[campaign.id] = height
                            }
                            .containerRelativeFrame(.horizontal)
                            .id(campaign.id)
                    }
                }
                .scrollTargetLayout()
                // Pins the cards to the top, so a taller neighbor only overflows at the bottom.
                .frame(height: displayedHeight, alignment: .top)
            }
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollPosition(id: $selectedCampaignID)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .frame(height: displayedHeight)
            // Clips a taller neighbor at the carousel's bottom while it slides past, but not at the sides.
            .mask {
                Rectangle().padding(.horizontal, -pageSpacing * 2)
            }
            .onChange(of: selectedCardHeight, initial: true) { _, height in
                resize(to: height)
            }
            .onAppear {
                showSelectedCard(with: scroller)
            }
            .onChange(of: campaigns.map(\.id)) { _, _ in
                showSelectedCard(with: scroller)
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .global).minX
            } action: { distanceToScreenEdge in
                pageSpacing = max(distanceToScreenEdge, AppTheme.screenPadding) + Self.offScreenAllowance
            }
        }
    }

    /// Scrolls to the selected card once the cards are laid out, since a campaign added or removed
    /// before it moves it while the scroll offset stays put.
    private func showSelectedCard(with scroller: ScrollViewProxy) {
        // Read when it runs, after any change to the selection made for the same update.
        DispatchQueue.main.async {
            guard let selectedCampaignID else { return }
            scroller.scrollTo(selectedCampaignID, anchor: .leading)
        }
    }

    /// When the shown campaign stops applying, selects the campaign that takes its place.
    private func keepSelection(from oldIDs: [String], to newIDs: [String]) {
        guard let selectedCampaignID, !newIDs.contains(selectedCampaignID), !newIDs.isEmpty else { return }
        let oldIndex = oldIDs.firstIndex(of: selectedCampaignID) ?? 0
        self.selectedCampaignID = newIDs[min(oldIndex, newIDs.count - 1)]
    }

    /// Resizes in one animated change, so the Home screen moves with the carousel; when scrolled to
    /// the end, a shorter card pulls the screen down, which then eases instead of jumping.
    private func resize(to height: CGFloat?) {
        guard displayedHeight != nil else {
            displayedHeight = height
            return
        }
        withAnimation(.easeInOut(duration: 0.25)) {
            displayedHeight = height
        }
    }

    private var selectedCardHeight: CGFloat? {
        selectedCampaignID.flatMap { cardHeights[$0] }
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
