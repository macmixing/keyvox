import KeyVoxPromotions
import SwiftUI

/// The Home page's promotions, one card at a time: it opens on the leading campaign, swipes
/// between campaigns, and jumps to one through its page dots. Cards slide out of view at the
/// edges of the page they sit in. Each card keeps its own height, and the carousel resizes to the
/// card it settles on.
struct MacPromotionCarousel: View {
    private static let pageSpacing: CGFloat = 16

    let campaigns: [PromotionCampaign]
    /// The campaign that leads; the carousel opens on it and moves to it when only it changes.
    let leadingCampaignID: String?
    @State private var selectedCampaignID: String?
    /// The width of one card, for sliding pages on systems without paged scrolling.
    @State private var pageWidth: CGFloat = 0
    /// Each card's own height, by campaign ID.
    @State private var cardHeights: [String: CGFloat] = [:]

    /// Called with a campaign's ID when its button is used.
    let onAction: (String) -> Void
    /// Called with a campaign's ID when its card's close button is used.
    let onDismiss: (String) -> Void

    init(
        campaigns: [PromotionCampaign],
        leadingCampaignID: String?,
        onAction: @escaping (String) -> Void,
        onDismiss: @escaping (String) -> Void
    ) {
        self.campaigns = campaigns
        self.leadingCampaignID = leadingCampaignID
        self.onAction = onAction
        self.onDismiss = onDismiss
        _selectedCampaignID = State(initialValue: leadingCampaignID ?? campaigns.first?.id)
    }

    var body: some View {
        Group {
            if campaigns.count == 1, let campaign = campaigns.first {
                card(campaign)
            } else {
                VStack(spacing: 4) {
                    if #available(macOS 15.0, *) {
                        scrollingPages
                    } else {
                        slidingPages
                    }
                    MacPageIndicator(
                        pageCount: campaigns.count,
                        selectedIndex: selectedIndex,
                        onSelectPage: select
                    )
                }
            }
        }
        // Kept here rather than on the pages, so the selection follows while one card shows alone.
        // The capture holds the IDs from before the change.
        .onChange(of: campaigns.map(\.id)) { [oldIDs = campaigns.map(\.id)] newIDs in
            keepSelection(from: oldIDs, to: newIDs)
        }
        // Only the leading campaign changed, as when the app comes back to the front: open on it. A
        // changed list keeps the shown card instead.
        .onChange(of: PromotionLead(campaignIDs: campaigns.map(\.id), leadingID: leadingCampaignID)) {
            [old = PromotionLead(campaignIDs: campaigns.map(\.id), leadingID: leadingCampaignID)] new in
            guard old.changesOnlyLead(to: new) else { return }
            selectedCampaignID = new.leadingID
        }
    }

    /// Moves to the neighboring card when the shown one stops showing.
    private func keepSelection(from oldIDs: [String], to newIDs: [String]) {
        guard let selectedCampaignID, !newIDs.contains(selectedCampaignID), !newIDs.isEmpty else { return }
        let oldIndex = oldIDs.firstIndex(of: selectedCampaignID) ?? 0
        self.selectedCampaignID = newIDs[min(oldIndex, newIDs.count - 1)]
    }

    /// Swipes with the trackpad and settles on one card at a time.
    @available(macOS 15.0, *)
    private var scrollingPages: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Self.pageSpacing) {
                ForEach(campaigns) { campaign in
                    measuredCard(campaign)
                        .containerRelativeFrame(.horizontal)
                        .id(campaign.id)
                }
            }
            .scrollTargetLayout()
            // Pins the cards to the top, so a taller neighbor only overflows at the bottom.
            .frame(height: selectedCardHeight, alignment: .top)
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
        .scrollPosition(id: $selectedCampaignID)
        .scrollIndicators(.never)
        .frame(height: selectedCardHeight)
        .animation(.easeInOut(duration: 0.25), value: selectedCardHeight)
    }

    /// Slides to the card a page dot picks.
    private var slidingPages: some View {
        HStack(alignment: .top, spacing: Self.pageSpacing) {
            ForEach(campaigns) { campaign in
                measuredCard(campaign)
                    .frame(width: pageWidth)
            }
        }
        .offset(x: -CGFloat(selectedIndex) * (pageWidth + Self.pageSpacing))
        // A minimum keeps the frame at the offered width rather than the whole strip's width,
        // which the width reader would otherwise feed back into an ever wider page.
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { pageWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { width in
                        pageWidth = width
                    }
            }
        )
        .frame(height: selectedCardHeight, alignment: .top)
        .clipped()
        .animation(.easeInOut(duration: 0.25), value: selectedCardHeight)
    }

    /// A card at its own height, reporting that height for the carousel.
    private func measuredCard(_ campaign: PromotionCampaign) -> some View {
        card(campaign)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { cardHeights[campaign.id] = proxy.size.height }
                        .onChange(of: proxy.size.height) { height in
                            cardHeights[campaign.id] = height
                        }
                }
            )
    }

    private func card(_ campaign: PromotionCampaign) -> MacPromotionCard {
        MacPromotionCard(
            campaign: campaign,
            onAction: { onAction(campaign.id) },
            onDismiss: { onDismiss(campaign.id) }
        )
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
