import KeyVoxPromotions
import SwiftUI

/// The Home tab's promotions, one card at a time: it opens on the scheduled campaign, swipes
/// between campaigns, and jumps to one through its page dots. While sliding, a card travels past
/// the screen's margin to its edge; a settled card sits in the margin like the other cards. Each
/// card keeps its own height, and the carousel is as tall as the tallest card in view, so no card
/// is ever cut off.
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
    /// The carousel's height, following the tallest card in view.
    @State private var displayedHeight: CGFloat?
    /// The part of the row of cards inside the carousel, from its scroll position.
    @State private var visibleRect: CGRect = .zero
    /// The card a released swipe or a tapped page dot is moving to, until the scroll comes to rest.
    @State private var settleIndex: Int?
    /// Whether the cards are being dragged or are scrolling, or are at rest.
    @State private var scrollPhase: ScrollPhase = .idle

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
                        selectedIndex: shownIndex,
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
            .scrollTargetBehavior(IOSPromotionPageTargetBehavior(spacing: pageSpacing) { index in
                // The scroll view also asks for a target when its content resizes; only a scroll on
                // its way to a card has one.
                guard scrollPhase == .decelerating || scrollPhase == .animating, !campaigns.isEmpty else { return }
                settleIndex = min(max(index, 0), campaigns.count - 1)
            })
            .scrollPosition(id: $selectedCampaignID)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .frame(height: displayedHeight)
            // Clips only the sides, at the screen's margin past the carousel, so a waiting card never
            // shows where more of the screen lies on one side, such as beside a sidebar. A card is
            // never cut off at the top or bottom; while the carousel grows to a taller card sliding
            // in, that card reaches past the bottom for as long as the growth takes.
            .mask {
                Rectangle()
                    .padding(.horizontal, -(pageSpacing - Self.offScreenAllowance))
                    .padding(.vertical, -(cardHeights.values.max() ?? 0))
            }
            .onScrollGeometryChange(for: CGRect.self) { geometry in
                geometry.visibleRect
            } action: { _, rect in
                visibleRect = rect
            }
            .onScrollPhaseChange { _, new in
                scrollPhase = new
                // A new drag follows the cards on screen again, and a scroll at rest has arrived.
                if new == .interacting || new == .idle { settleIndex = nil }
            }
            .onChange(of: carouselHeight, initial: true) { _, height in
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

    /// The distance from one card's leading edge to the next one's.
    private var pageStride: CGFloat {
        visibleRect.width + pageSpacing
    }

    /// The cards on screen, including the screen's margins where a sliding card shows past the
    /// carousel; before the carousel is laid out, the selected card.
    private var indicesInView: [Int] {
        guard visibleRect.width > 0 else { return [selectedIndex] }
        let screenMinX = visibleRect.minX - pageSpacing
        let screenMaxX = visibleRect.maxX + pageSpacing
        return campaigns.indices.filter { index in
            let cardMinX = CGFloat(index) * pageStride
            return cardMinX < screenMaxX && cardMinX + visibleRect.width > screenMinX
        }
    }

    /// The height of the tallest card on screen, once measured.
    private var heightInView: CGFloat? {
        indicesInView.compactMap { cardHeights[campaigns[$0].id] }.max()
    }

    /// The card a scroll is settling on once it is known, so the carousel takes that card's height
    /// as soon as a swipe is released or a dot is tapped; otherwise the tallest card on screen.
    private var carouselHeight: CGFloat? {
        if let settleIndex, campaigns.indices.contains(settleIndex),
           let height = cardHeights[campaigns[settleIndex].id] {
            return height
        }
        return heightInView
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
        settleIndex = index
        withAnimation(.easeInOut(duration: 0.35)) {
            selectedCampaignID = campaigns[index].id
        }
    }
}
