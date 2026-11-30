import KeyVoxPromotions
import SwiftUI

/// The Home tab's promotions, one card at a time: it opens on the leading campaign, swipes
/// between campaigns, and jumps to one through its page dots. While sliding, a card travels past
/// the screen's margin to its edge; a settled card sits in the margin like the other cards. Each
/// card keeps its own height, and the carousel's height follows the cards as they move, so no card
/// is ever cut off and no card reaches the page dots.
struct IOSPromotionCarousel: View {
    let campaigns: [PromotionCampaign]
    /// When given, the carousel reports its height here and takes its displayed height from here,
    /// so the screen around it can change in the same update.
    let height: Binding<CGFloat?>?
    @State private var selectedCampaignID: String?
    /// Past the card's outline, so a neighboring card's edge never shows at the screen's edge.
    private static let offScreenAllowance: CGFloat = 4

    /// The distance from the carousel to the screen's edge, so a neighboring card waits just
    /// off-screen instead of peeking into the margin.
    @State private var pageSpacing: CGFloat = AppTheme.screenPadding + offScreenAllowance
    /// Each card's own height, by campaign ID.
    @State private var cardHeights: [String: CGFloat] = [:]
    /// The part of the row of cards inside the carousel, from its scroll position.
    @State private var visibleRect: CGRect = .zero
    /// The width of the page dots, centered below the carousel.
    @State private var dotsWidth: CGFloat = 0
    /// The campaigns the reported height last belonged to, so a height that changes with the list,
    /// as when a card is closed, eases instead of jumping.
    @State private var heightCampaignIDs: [String] = []

    init(
        campaigns: [PromotionCampaign],
        leadingCampaignID: String?,
        height: Binding<CGFloat?>? = nil
    ) {
        self.campaigns = campaigns
        self.height = height
        _selectedCampaignID = State(initialValue: leadingCampaignID ?? campaigns.first?.id)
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
                        selectedIndex: shownIndex,
                        onSelectPage: select
                    )
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.width
                    } action: { width in
                        dotsWidth = width
                    }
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
            // Clips only the sides, at the screen's margin past the carousel, so a waiting card never
            // shows where more of the screen lies on one side, such as beside a sidebar. A card is
            // never cut off at the top or bottom; a taller card sliding beside the dots reaches past
            // the bottom until the carousel has grown to it.
            .mask {
                Rectangle()
                    .padding(.horizontal, -screenMargin)
                    .padding(.vertical, -(cardHeights.values.max() ?? 0))
            }
            .onScrollGeometryChange(for: CGRect.self) { geometry in
                geometry.visibleRect
            } action: { _, rect in
                visibleRect = rect
                height?.wrappedValue = carouselHeight
            }
            .onChange(of: carouselHeight, initial: true) { _, newHeight in
                let campaignIDs = campaigns.map(\.id)
                let listChanged = !heightCampaignIDs.isEmpty && campaignIDs != heightCampaignIDs
                heightCampaignIDs = campaignIDs
                withAnimation(listChanged ? IOSPromotionCloseAnimation.settle : nil) {
                    height?.wrappedValue = newHeight
                }
            }
            .onAppear {
                showSelectedCard(with: scroller, animated: false)
            }
            .onChange(of: campaigns.map(\.id)) { _, _ in
                showSelectedCard(with: scroller, animated: true)
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .global).minX
            } action: { distanceToScreenEdge in
                pageSpacing = max(distanceToScreenEdge, AppTheme.screenPadding) + Self.offScreenAllowance
            }
        }
    }

    /// Scrolls to the selected card once the cards are laid out, since a campaign added or removed
    /// before it moves it while the scroll offset stays put; after a change to the list it glides.
    private func showSelectedCard(with scroller: ScrollViewProxy, animated: Bool) {
        // Read when it runs, after any change to the selection made for the same update.
        DispatchQueue.main.async {
            guard let selectedCampaignID else { return }
            withAnimation(animated ? IOSPromotionCloseAnimation.settle : nil) {
                scroller.scrollTo(selectedCampaignID, anchor: .leading)
            }
        }
    }

    /// When the shown campaign stops applying, selects the campaign that takes its place.
    private func keepSelection(from oldIDs: [String], to newIDs: [String]) {
        guard let selectedCampaignID, !newIDs.contains(selectedCampaignID), !newIDs.isEmpty else { return }
        let oldIndex = oldIDs.firstIndex(of: selectedCampaignID) ?? 0
        withAnimation(IOSPromotionCloseAnimation.settle) {
            self.selectedCampaignID = newIDs[min(oldIndex, newIDs.count - 1)]
        }
    }

    /// The height the carousel shows: its own, or the one it was given.
    private var displayedHeight: CGFloat? {
        height.map { $0.wrappedValue ?? carouselHeight } ?? carouselHeight
    }

    /// The distance from the carousel's edge to the screen's edge.
    private var screenMargin: CGFloat {
        pageSpacing - Self.offScreenAllowance
    }

    /// The distance from one card's leading edge to the next one's.
    private var pageStride: CGFloat {
        visibleRect.width + pageSpacing
    }

    /// The carousel's height for where the cards are. A card over the page dots sets the height; a
    /// taller card beside them raises it as it nears them, reaching its own height before it gets
    /// there, and a taller card leaving lowers it as it moves on to the screen's edge. The height
    /// moves with the cards, so the dots move with a swipe and never meet a card. Before the
    /// carousel is laid out, it is the selected card's height.
    private var carouselHeight: CGFloat? {
        let width = visibleRect.width
        guard width > 0 else { return selectedCampaignID.flatMap { cardHeights[$0] } }
        // At least as wide as the space between cards, so some card is always over the dots, even on
        // wide layouts whose cards sit far apart.
        let dotsZoneWidth = max(dotsWidth, pageSpacing + 1)
        let dotsMinX = (width - dotsZoneWidth) / 2
        let dotsMaxX = (width + dotsZoneWidth) / 2
        let cards: [(minX: CGFloat, height: CGFloat)] = campaigns.indices.compactMap { index in
            guard let height = cardHeights[campaigns[index].id] else { return nil }
            return (CGFloat(index) * pageStride - visibleRect.minX, height)
        }
        let overDots = cards.filter { $0.minX < dotsMaxX && $0.minX + width > dotsMinX }
        guard let dotsHeight = overDots.map(\.height).max() else { return cards.map(\.height).max() }
        return cards.reduce(dotsHeight) { height, card in
            guard card.height > dotsHeight else { return height }
            let nearness: CGFloat
            if card.minX >= dotsMaxX {
                // Coming in from the trailing side: none at the screen's edge, all at the dots.
                nearness = (width + screenMargin - card.minX) / (width + screenMargin - dotsMaxX)
            } else if card.minX + width <= dotsMinX {
                // On the leading side: all at the dots, none at the screen's edge.
                nearness = (card.minX + width + screenMargin) / (dotsMinX + screenMargin)
            } else {
                nearness = 1
            }
            let clamped = min(max(nearness, 0), 1)
            return max(height, dotsHeight + clamped * (card.height - dotsHeight))
        }
    }

    /// The card that fills most of the carousel, for the page dots.
    private var shownIndex: Int {
        guard visibleRect.width > 0, !campaigns.isEmpty else { return selectedIndex }
        let index = Int((visibleRect.minX / pageStride).rounded())
        return min(max(index, 0), campaigns.count - 1)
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
