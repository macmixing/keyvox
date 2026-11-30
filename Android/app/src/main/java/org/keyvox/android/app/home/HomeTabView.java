package org.keyvox.android.app.home;

import android.content.Context;
import android.view.ViewGroup;
import android.widget.LinearLayout;
import android.view.View;
import android.widget.ScrollView;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.function.Consumer;
import org.keyvox.android.R;
import org.keyvox.android.app.promotion.PromotionCampaign;

/** Composes the established Home sections without owning their state. */
public final class HomeTabView extends ScrollView {
    private final LinearLayout page;
    private final WeeklyWordStatsCard weeklyStats;
    private final LastTranscriptionCard lastTranscription;
    private View promotion;
    private List<PromotionCampaign> shownCampaigns;
    /** The IDs of the campaigns shown and the one leading, to tell a change of only the lead. */
    private List<String> shownCampaignIDs = new ArrayList<>();
    private String shownLeadingID;
    private final Consumer<String> onCampaignAction;
    private final Consumer<String> onCampaignDismiss;
    /** Keeps Home still at the bottom while the promotion carousel gets shorter. */
    private final ScrollBottomHold bottomHold;

    /**
     * `onCampaignAction` receives a campaign's ID when its button is used, and `onCampaignDismiss`
     * when its card's close button is.
     */
    public HomeTabView(Context context, Consumer<String> onCampaignAction, Consumer<String> onCampaignDismiss) {
        super(context);
        this.onCampaignAction = onCampaignAction;
        this.onCampaignDismiss = onCampaignDismiss;
        setFillViewport(true);
        setClipToPadding(false);
        setVerticalScrollBarEnabled(false);
        setBackgroundColor(getResources().getColor(R.color.app_screen_background, context.getTheme()));

        page = new LinearLayout(context);
        page.setOrientation(LinearLayout.VERTICAL);
        int screenPadding = dimension(R.dimen.app_screen_padding);
        page.setPadding(screenPadding, dimension(R.dimen.app_tab_page_top_inset), screenPadding, screenPadding);
        addView(page, new LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        bottomHold = new ScrollBottomHold(this, page);

        weeklyStats = new WeeklyWordStatsCard(context);
        page.addView(weeklyStats, sectionParams(false));

        lastTranscription = new LastTranscriptionCard(context);
        page.addView(lastTranscription, sectionParams(true));
    }

    public void render(
        int wordCount,
        String transcription,
        List<PromotionCampaign> campaigns,
        PromotionCampaign leadingCampaign
    ) {
        weeklyStats.render(wordCount);
        lastTranscription.render(transcription);
        // Each engine update is a new list of new campaign objects, so wording changes redraw the cards.
        if (shownCampaigns == campaigns) return;
        shownCampaigns = campaigns;
        List<String> campaignIDs = new ArrayList<>();
        for (PromotionCampaign campaign : campaigns) campaignIDs.add(campaign.id);
        String leadingID = leadingCampaign == null ? null : leadingCampaign.id;
        // Only the lead changed, as when the app comes back to the front: open on the new lead.
        boolean onlyLeadChanged = campaignIDs.equals(shownCampaignIDs)
            && leadingID != null
            && !Objects.equals(leadingID, shownLeadingID);
        shownCampaignIDs = campaignIDs;
        shownLeadingID = leadingID;
        // Otherwise a rebuilt carousel keeps the card the user is on, or its neighbor when that card is gone.
        String openingCampaignID = promotion instanceof PromotionCarousel && !onlyLeadChanged
            ? ((PromotionCarousel) promotion).campaignToKeep(campaigns)
            : leadingID;
        if (promotion != null) page.removeView(promotion);
        promotion = null;
        if (campaigns.size() == 1) {
            promotion = new PromotionCard(getContext(), campaigns.get(0), onCampaignAction, onCampaignDismiss);
            page.addView(promotion, sectionParams(true));
        } else if (campaigns.size() > 1) {
            promotion = new PromotionCarousel(
                getContext(),
                campaigns,
                openingCampaignID,
                onCampaignAction,
                onCampaignDismiss,
                bottomHold::heldContentChanged
            );
            // The carousel spans the screen's full width; its cards sit inside the margin.
            LinearLayout.LayoutParams params = sectionParams(true);
            int screenPadding = dimension(R.dimen.app_screen_padding);
            params.leftMargin = -screenPadding;
            params.rightMargin = -screenPadding;
            page.addView(promotion, params);
        }
    }

    @Override protected void onScrollChanged(int left, int top, int oldLeft, int oldTop) {
        super.onScrollChanged(left, top, oldLeft, oldTop);
        if (bottomHold != null) bottomHold.scrolled();
    }

    private LinearLayout.LayoutParams sectionParams(boolean hasTopMargin) {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT
        );
        if (hasTopMargin) params.topMargin = dimension(R.dimen.app_section_spacing);
        return params;
    }

    private int dimension(int resource) {
        return getResources().getDimensionPixelSize(resource);
    }
}
