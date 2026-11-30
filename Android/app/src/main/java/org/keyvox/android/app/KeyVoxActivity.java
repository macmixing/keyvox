package org.keyvox.android.app;

import android.app.Activity;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.os.Bundle;
import android.provider.Settings;
import android.view.View;
import android.view.inputmethod.InputMethodManager;
import android.widget.FrameLayout;
import org.keyvox.android.dictation.DictationSession;
import org.keyvox.android.R;
import org.keyvox.android.accessibility.AccessibilityDisclosureDialog;
import org.keyvox.android.app.navigation.AppTabHostView;
import org.keyvox.android.app.navigation.ContainingAppTab;
import org.keyvox.android.app.home.HomeTabView;
import org.keyvox.android.app.dictionary.DictionaryTabView;
import org.keyvox.android.app.promotion.PromotionSession;
import org.keyvox.android.app.style.StyleTabView;

/** Minimal host surface. Dictation lifetime must never belong to this Activity. */
public final class KeyVoxActivity extends Activity {
    private static final int MICROPHONE_PERMISSION_REQUEST = 1;
    private static final String SELECTED_TAB_KEY = "selectedTab";

    private AppTabHostView tabHost;
    private KeyVoxSetupView setupView;
    private HomeTabView homeView;
    private DictionaryTabView dictionaryView;
    private StyleTabView styleView;
    private PromotionSession promotions;
    private final Runnable changed = this::render;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        promotions = KeyVoxApplication.promotions(this);
        promotions.setLanguage(getString(R.string.app_language_code));
        homeView = new HomeTabView(this, promotions::recordAction, promotions::dismiss);
        setupView = new KeyVoxSetupView(
            this,
            () -> startActivity(new Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)),
            () -> getSystemService(InputMethodManager.class).showInputMethodPicker(),
            () -> requestPermissions(
                new String[] { android.Manifest.permission.RECORD_AUDIO },
                MICROPHONE_PERMISSION_REQUEST
            ),
            () -> AccessibilityDisclosureDialog.show(
                this,
                () -> startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
            ),
            () -> KeyVoxApplication.dictation(this).downloadModel()
        );
        styleView = new StyleTabView(this, KeyVoxApplication.settings(this));
        tabHost = new AppTabHostView(this, this::pageForTab);
        dictionaryView = new DictionaryTabView(
            this,
            KeyVoxApplication.dictionary(this),
            () -> tabHost.setTabBarHiddenForModal(true),
            () -> tabHost.setTabBarHiddenForModal(false)
        );
        tabHost.setOnApplyWindowInsetsListener((view, insets) -> {
            view.setPadding(
                insets.getSystemWindowInsetLeft(),
                insets.getSystemWindowInsetTop(),
                insets.getSystemWindowInsetRight(),
                insets.getSystemWindowInsetBottom()
            );
            return insets;
        });
        setContentView(tabHost);

        configurePromotionPreviewIfRequested(state == null);

        if (state != null) {
            String restored = state.getString(SELECTED_TAB_KEY);
            if (restored != null) {
                try {
                    tabHost.selectTab(ContainingAppTab.valueOf(restored));
                } catch (IllegalArgumentException ignored) {
                    tabHost.selectTab(ContainingAppTab.HOME);
                }
            }
        }
    }

    @Override public void onStart() {
        super.onStart();
        KeyVoxApplication.dictation(this).observe(changed);
        promotions.observe(changed);
    }
    @Override public void onResume() {
        super.onResume();
        promotions.refresh();
        render();
    }
    @Override public void onStop() {
        // Rotating or resizing rebuilds the activity without leaving the app.
        if (!isChangingConfigurations()) promotions.wentToBackground();
        promotions.removeObserver(changed);
        KeyVoxApplication.dictation(this).removeObserver(changed);
        super.onStop();
    }

    @Override public void onRequestPermissionsResult(
        int requestCode,
        String[] permissions,
        int[] grantResults
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == MICROPHONE_PERMISSION_REQUEST) render();
    }

    @Override protected void onSaveInstanceState(Bundle state) {
        state.putString(SELECTED_TAB_KEY, tabHost.selectedTab().name());
        super.onSaveInstanceState(state);
    }

    private View pageForTab(ContainingAppTab tab) {
        if (tab == ContainingAppTab.HOME) return homeView;
        if (tab == ContainingAppTab.DICTIONARY) return dictionaryView;
        if (tab == ContainingAppTab.STYLE) return styleView;
        if (tab == ContainingAppTab.SETTINGS) return setupView;
        FrameLayout page = new FrameLayout(this);
        page.setBackgroundColor(getColor(R.color.app_screen_background));
        return page;
    }

    private void render() {
        DictationSession session = KeyVoxApplication.dictation(this);
        setupView.render(session);
        homeView.render(
            KeyVoxApplication.weeklyWordStats(this).wordCount(),
            KeyVoxApplication.lastTranscription(this).text(),
            promotions.campaigns(),
            promotions.currentCampaign()
        );
    }

    /**
     * Applies the debug promotion extras. Used campaigns are only forgotten on a fresh launch, since
     * a rebuilt activity keeps its launch extras and would otherwise forget them again.
     */
    private void configurePromotionPreviewIfRequested(boolean isFreshLaunch) {
        boolean isDebuggable = (getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
        if (!isDebuggable) return;
        Intent intent = getIntent();
        if (!intent.hasExtra("KEYVOX_USE_LOCAL_PROMOTION_MANIFEST")
                && !intent.hasExtra("KEYVOX_PROMOTION_PREVIEW_CAMPAIGN_ID")
                && !intent.hasExtra("KEYVOX_PROMOTION_SHOW_USED")
                && !intent.hasExtra("KEYVOX_PROMOTION_RESET_USED")) return;
        promotions.configurePreview(
            org.keyvox.android.BuildConfig.VERSION_NAME,
            intent.getBooleanExtra("KEYVOX_USE_LOCAL_PROMOTION_MANIFEST", false),
            intent.getStringExtra("KEYVOX_PROMOTION_PREVIEW_CAMPAIGN_ID"),
            intent.getBooleanExtra("KEYVOX_PROMOTION_SHOW_USED", false),
            isFreshLaunch ? intent.getStringExtra("KEYVOX_PROMOTION_RESET_USED") : null
        );
    }
}
