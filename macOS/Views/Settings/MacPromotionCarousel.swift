import KeyVoxPromotions
import SwiftUI

/// The Home page's promotions, one card at a time: it opens on the scheduled campaign, swipes
/// between campaigns, and jumps to one through its page dots. Cards slide out of view at the
/// edges of the page they sit in.
struct MacPromotionCarousel: View {
    private static let pageSpacing: CGFloat = 16

    let campaigns: [PromotionCampaign]
    @State private var selectedCampaignID: String?
    /// The width of one card, for sliding pages on systems without paged scrolling.
    @State private var pageWidth: CGFloat = 0

    init(campaigns: [PromotionCampaign], scheduledCampaignID: String?) {
        self.campaigns = campaigns
        _selectedCampaignID = State(initialValue: scheduledCampaignID ?? campaigns.first?.id)
    }

    var body: some View {
        if campaigns.count == 1, let campaign = campaigns.first {
            MacPromotionCard(campaign: campaign)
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

    /// Swipes with the trackpad and settles on one card at a time.
    @available(macOS 15.0, *)
    private var scrollingPages: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Self.pageSpacing) {
                ForEach(campaigns) { campaign in
                    MacPromotionCard(campaign: campaign)
                        .containerRelativeFrame(.horizontal)
                        .id(campaign.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
        .scrollPosition(id: $selectedCampaignID)
        .scrollIndicators(.never)
    }

    /// Slides to the card a page dot picks.
    private var slidingPages: some View {
        HStack(alignment: .top, spacing: Self.pageSpacing) {
            ForEach(campaigns) { campaign in
                MacPromotionCard(campaign: campaign)
                    .frame(width: pageWidth)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .offset(x: -CGFloat(selectedIndex) * (pageWidth + Self.pageSpacing))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { pageWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { width in
                        pageWidth = width
                    }
            }
        )
        .clipped()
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
