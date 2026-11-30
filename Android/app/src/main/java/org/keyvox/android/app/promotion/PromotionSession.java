package org.keyvox.android.app.promotion;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONObject;
import org.keyvox.android.engine.NativeEngine;

/** Owns the campaigns the Home carousel shows for this Android process launch. */
public final class PromotionSession {
    private final List<Runnable> observers = new ArrayList<>();
    private PreviewRequest pendingPreview;
    private boolean engineReady;
    private PromotionCampaign currentCampaign;
    private List<PromotionCampaign> campaigns = Collections.emptyList();

    /** The campaign that leads, which the carousel opens on. */
    public PromotionCampaign currentCampaign() { return currentCampaign; }

    /** Every campaign the user can browse, in manifest order. */
    public List<PromotionCampaign> campaigns() { return campaigns; }

    public void observe(Runnable observer) {
        observers.add(observer);
        observer.run();
    }

    public void removeObserver(Runnable observer) { observers.remove(observer); }

    public void receive(String json) {
        try {
            JSONObject event = new JSONObject(json);
            if (!"promotionConfigured".equals(event.optString("kind"))) return;
            engineReady = true;
            if (pendingPreview != null) {
                PreviewRequest preview = pendingPreview;
                pendingPreview = null;
                NativeEngine.configurePromotions(
                    preview.appVersion,
                    preview.usesBundledManifest,
                    preview.campaignID,
                    preview.showsUsedCampaigns,
                    preview.resetUsedCampaigns
                );
                return;
            }
            JSONObject campaign = event.optJSONObject("campaign");
            currentCampaign = campaign == null
                ? null
                : PromotionCampaign.decode(campaign, event.getJSONObject("campaignCopy"));
            campaigns = decodePages(event.optJSONArray("campaigns"));
            publish();
        } catch (Exception ignored) {
            currentCampaign = null;
            campaigns = Collections.emptyList();
            publish();
        }
    }

    /**
     * Shows the bundled manifest or one previewed campaign, or shows or forgets campaigns whose
     * button was used; `resetUsedCampaigns` is `all` or campaign IDs separated by commas.
     */
    public void configurePreview(
        String appVersion,
        boolean usesBundledManifest,
        String campaignID,
        boolean showsUsedCampaigns,
        String resetUsedCampaigns
    ) {
        if (engineReady) {
            NativeEngine.configurePromotions(
                appVersion, usesBundledManifest, campaignID, showsUsedCampaigns, resetUsedCampaigns);
        } else {
            pendingPreview = new PreviewRequest(
                appVersion, usesBundledManifest, campaignID, showsUsedCampaigns, resetUsedCampaigns);
        }
    }

    /** Records that a campaign's button was used, so a campaign that hides after it stops showing. */
    public void recordAction(String campaignID) { NativeEngine.recordPromotionAction(campaignID); }
    /** Hides a campaign for good when its card's close button is used. */
    public void dismiss(String campaignID) { NativeEngine.dismissPromotion(campaignID); }

    /**
     * Call each time the app comes to the front: after a stay in the background, once only lasting
     * campaigns are left, the next one takes its turn leading; the manifest is fetched again.
     */
    public void refresh() { NativeEngine.refreshPromotions(); }

    /** Call when the app goes to the background, so its next return passes the lasting campaigns' turn. */
    public void wentToBackground() { NativeEngine.promotionsWentToBackground(); }

    /** Shows campaign wording in the language of the translation Android loaded for the app. */
    public void setLanguage(String languageCode) { NativeEngine.setPromotionLanguage(languageCode); }

    private static List<PromotionCampaign> decodePages(JSONArray pages) throws Exception {
        if (pages == null) return Collections.emptyList();
        List<PromotionCampaign> decoded = new ArrayList<>();
        for (int index = 0; index < pages.length(); index++) {
            JSONObject page = pages.getJSONObject(index);
            decoded.add(PromotionCampaign.decode(page.getJSONObject("campaign"), page.getJSONObject("copy")));
        }
        return Collections.unmodifiableList(decoded);
    }

    private void publish() {
        for (Runnable observer : new ArrayList<>(observers)) observer.run();
    }

    private static final class PreviewRequest {
        final String appVersion;
        final boolean usesBundledManifest;
        final String campaignID;
        final boolean showsUsedCampaigns;
        final String resetUsedCampaigns;

        PreviewRequest(
            String appVersion,
            boolean usesBundledManifest,
            String campaignID,
            boolean showsUsedCampaigns,
            String resetUsedCampaigns
        ) {
            this.appVersion = appVersion;
            this.usesBundledManifest = usesBundledManifest;
            this.campaignID = campaignID;
            this.showsUsedCampaigns = showsUsedCampaigns;
            this.resetUsedCampaigns = resetUsedCampaigns;
        }
    }
}
