package org.keyvox.android.app.home;

import android.content.Context;
import android.content.Intent;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Typeface;
import android.net.Uri;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.animation.DecelerateInterpolator;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import org.keyvox.android.R;
import java.util.function.Consumer;
import org.keyvox.android.app.promotion.PromotionCampaign;

/** Renders shared campaign content with Android-native actions. */
final class PromotionCard extends FrameLayout {
    /** Whether the card is leaving after its close button was used. */
    private boolean closing;
    /** The close button's size and its distance from the card's top and end edges, as on iOS sheets. */
    private static final int CLOSE_BUTTON_SIZE_DP = 36;
    private static final int CLOSE_BUTTON_INSET_DP = 7;

    /**
     * `onAction` receives the campaign's ID when its button is used, and `onDismiss` when its
     * close button is.
     */
    PromotionCard(
        Context context,
        PromotionCampaign campaign,
        Consumer<String> onAction,
        Consumer<String> onDismiss
    ) {
        super(context);
        LinearLayout content = new LinearLayout(context);
        content.setOrientation(LinearLayout.VERTICAL);
        int padding = dimension(R.dimen.app_card_padding);
        content.setPadding(padding, padding, padding, padding);
        setBackgroundResource(R.drawable.app_promotion_background);
        addView(content, new FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT
        ));

        LinearLayout header = new LinearLayout(context);
        header.setOrientation(LinearLayout.HORIZONTAL);
        header.setGravity(Gravity.CENTER_VERTICAL);
        content.addView(header, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        header.addView(iconView(campaign), new LinearLayout.LayoutParams(dp(32), dp(32)));

        TextView title = new TextView(context);
        title.setText(campaign.title);
        title.setTextColor(getResources().getColor(R.color.app_primary_text, context.getTheme()));
        title.setTextSize(18);
        title.setTypeface(getResources().getFont(R.font.kanit_medium));
        LinearLayout.LayoutParams titleParams = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
        titleParams.leftMargin = dp(12);
        // Wraps before the close button.
        if (campaign.dismissible) titleParams.rightMargin = dp(CLOSE_BUTTON_SIZE_DP + CLOSE_BUTTON_INSET_DP) - padding;
        header.addView(title, titleParams);

        if (campaign.sharingURL != null) {
            ImageButton share = new ImageButton(context);
            share.setImageResource(R.drawable.ic_share);
            share.setImageTintList(ColorStateList.valueOf(Color.WHITE));
            share.setBackgroundColor(Color.TRANSPARENT);
            share.setContentDescription(getResources().getString(R.string.share_campaign, campaign.title));
            share.setOnClickListener(view -> share(campaign));
            header.addView(share, new LinearLayout.LayoutParams(dp(44), dp(44)));
        }

        TextView message = new TextView(context);
        message.setText(campaign.message);
        message.setTextColor(getResources().getColor(R.color.app_primary_text, context.getTheme()));
        message.setTextSize(15);
        message.setTypeface(getResources().getFont(R.font.kanit_light));
        LinearLayout.LayoutParams messageParams = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        messageParams.topMargin = dp(12);
        content.addView(message, messageParams);

        if (campaign.buttonTitle != null && campaign.actionURL != null) {
            Button action = new Button(context);
            action.setText(campaign.buttonTitle);
            action.setTextSize(14);
            action.setAllCaps(false);
            action.setGravity(Gravity.CENTER);
            action.setTypeface(getResources().getFont(R.font.kanit_medium), Typeface.NORMAL);
            action.setTextColor(Color.BLACK);
            action.setBackgroundResource(R.drawable.app_primary_button_background);
            action.setOnClickListener(view -> {
                onAction.accept(campaign.id);
                open(campaign.actionURL);
            });
            LinearLayout.LayoutParams actionParams = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dimension(R.dimen.app_regular_button_height)
            );
            actionParams.topMargin = dp(12);
            content.addView(action, actionParams);
        }

        if (campaign.dismissible) addView(closeButton(campaign, onDismiss), closeButtonParams());
    }

    private View closeButton(PromotionCampaign campaign, Consumer<String> onDismiss) {
        ImageButton close = new ImageButton(getContext());
        close.setImageResource(R.drawable.ic_close);
        close.setImageTintList(ColorStateList.valueOf(Color.argb(148, 255, 255, 255)));
        close.setBackgroundColor(Color.TRANSPARENT);
        close.setScaleType(ImageView.ScaleType.FIT_CENTER);
        int inset = dp(9);
        close.setPadding(inset, inset, inset, inset);
        close.setContentDescription(getResources().getString(R.string.close_campaign));
        close.setOnClickListener(view -> {
            // The card sinks and fades first; the carousel then settles without it.
            closing = true;
            close.setEnabled(false);
            setPivotX(getWidth() / 2f);
            setPivotY(getHeight());
            animate()
                .scaleX(PromotionCloseAnimation.SCALE)
                .scaleY(PromotionCloseAnimation.SCALE)
                .alpha(0f)
                .setDuration(PromotionCloseAnimation.LEAVE_MS)
                .setInterpolator(new DecelerateInterpolator())
                .withEndAction(() -> onDismiss.accept(campaign.id))
                .start();
        });
        return close;
    }

    private FrameLayout.LayoutParams closeButtonParams() {
        FrameLayout.LayoutParams params = new FrameLayout.LayoutParams(
            dp(CLOSE_BUTTON_SIZE_DP),
            dp(CLOSE_BUTTON_SIZE_DP),
            Gravity.TOP | Gravity.END
        );
        params.topMargin = dp(CLOSE_BUTTON_INSET_DP);
        params.setMarginEnd(dp(CLOSE_BUTTON_INSET_DP));
        return params;
    }

    /** Whether the card is leaving after its close button was used. */
    boolean isClosing() {
        return closing;
    }

    private View iconView(PromotionCampaign campaign) {
        FrameLayout container = new FrameLayout(getContext());
        container.setBackgroundResource(R.drawable.app_promotion_icon_background);

        ImageView icon = new ImageView(getContext());
        int iconSize;
        if ("appBundleIcon".equals(campaign.iconKind)) {
            icon.setImageResource(R.drawable.ic_keyvox_circle);
            icon.setImageTintList(ColorStateList.valueOf(Color.WHITE));
            iconSize = dp(20);
        } else {
            int resource = campaign.iconName == null ? 0 : getResources().getIdentifier(
                campaign.iconName,
                "drawable",
                getContext().getPackageName()
            );
            if (resource != 0) icon.setImageResource(resource);
            icon.setImageTintList(ColorStateList.valueOf(
                getResources().getColor(R.color.app_primary_action, getContext().getTheme())
            ));
            iconSize = dp(16);
        }
        FrameLayout.LayoutParams iconParams = new FrameLayout.LayoutParams(iconSize, iconSize, Gravity.CENTER);
        container.addView(icon, iconParams);
        return container;
    }

    private void open(String url) {
        getContext().startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
    }

    private void share(PromotionCampaign campaign) {
        String sharedText = campaign.message + "\n\n" + campaign.sharingURL;
        Intent intent = new Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, sharedText)
            .putExtra(Intent.EXTRA_SUBJECT,
                campaign.sharingTitle == null ? campaign.title : campaign.sharingTitle);
        getContext().startActivity(Intent.createChooser(intent, null));
    }

    private int dimension(int resource) {
        return getResources().getDimensionPixelSize(resource);
    }

    private int dp(float value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }
}
