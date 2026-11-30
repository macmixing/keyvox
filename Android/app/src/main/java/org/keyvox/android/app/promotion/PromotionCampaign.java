package org.keyvox.android.app.promotion;

import org.json.JSONObject;

/** Immutable campaign content selected by the shared promotions package. */
public final class PromotionCampaign {
    public final String id;
    public final String iconKind;
    public final String iconName;
    public final String title;
    public final String message;
    public final String buttonTitle;
    public final String actionURL;
    public final String sharingURL;
    public final String sharingTitle;
    /** Whether the card offers a close button that hides the campaign for good. */
    public final boolean dismissible;

    private PromotionCampaign(
        String id,
        String iconKind,
        String iconName,
        String title,
        String message,
        String buttonTitle,
        String actionURL,
        String sharingURL,
        String sharingTitle,
        boolean dismissible
    ) {
        this.id = id;
        this.iconKind = iconKind;
        this.iconName = iconName;
        this.title = title;
        this.message = message;
        this.buttonTitle = buttonTitle;
        this.actionURL = actionURL;
        this.sharingURL = sharingURL;
        this.sharingTitle = sharingTitle;
        this.dismissible = dismissible;
    }

    /**
     * Decodes the campaign with the wording the engine chose for the app's language. Android opens
     * only web pages from a button, so any other action leaves the campaign without one.
     */
    static PromotionCampaign decode(JSONObject value, JSONObject copy) throws Exception {
        JSONObject icon = value.getJSONObject("icon");
        JSONObject action = value.optJSONObject("action");
        String actionURL = action != null && "web".equals(action.optString("kind"))
            ? action.optString("url", null)
            : null;
        JSONObject sharing = value.optJSONObject("sharing");
        return new PromotionCampaign(
            value.getString("id"),
            icon.getString("kind"),
            icon.optString("name", null),
            copy.getString("title"),
            copy.getString("message"),
            actionURL == null ? null : copy.optString("buttonTitle", null),
            actionURL,
            sharing == null ? null : sharing.getString("url"),
            sharing == null ? null : copy.optString("sharingTitle", null),
            value.optBoolean("dismissible", false)
        );
    }
}
