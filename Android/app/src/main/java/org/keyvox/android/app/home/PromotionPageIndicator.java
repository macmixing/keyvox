package org.keyvox.android.app.home;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.os.Bundle;
import android.view.MotionEvent;
import android.view.View;
import android.view.accessibility.AccessibilityNodeInfo;
import java.util.function.IntConsumer;
import org.keyvox.android.R;

/** Page dots under the promotion carousel: the current page's dot is yellow, and tapping a dot jumps to its page. */
final class PromotionPageIndicator extends View {
    private static final float DOT_SIZE_DP = 7;
    private static final float DOT_SPACING_DP = 8;
    private static final float TAP_HEIGHT_DP = 28;

    private final Paint selectedPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint dotPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final IntConsumer onSelectPage;
    private int pageCount;
    private int selectedIndex;

    PromotionPageIndicator(Context context, IntConsumer onSelectPage) {
        super(context);
        this.onSelectPage = onSelectPage;
        selectedPaint.setColor(getResources().getColor(R.color.app_primary_action, context.getTheme()));
        dotPaint.setColor(getResources().getColor(R.color.app_page_dot, context.getTheme()));
        setFocusable(true);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_YES);
    }

    void render(int pageCount, int selectedIndex) {
        this.pageCount = pageCount;
        this.selectedIndex = selectedIndex;
        setContentDescription(getResources().getString(R.string.page_indicator, selectedIndex + 1, pageCount));
        invalidate();
    }

    @Override protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
        setMeasuredDimension(
            resolveSize(Math.round(pageCount * dotStride()), widthMeasureSpec),
            resolveSize(dp(TAP_HEIGHT_DP), heightMeasureSpec)
        );
    }

    @Override protected void onDraw(Canvas canvas) {
        float radius = dp(DOT_SIZE_DP) / 2f;
        float centerY = getHeight() / 2f;
        for (int index = 0; index < pageCount; index++) {
            canvas.drawCircle(dotCenterX(index), centerY, radius, index == selectedIndex ? selectedPaint : dotPaint);
        }
    }

    @Override public boolean onTouchEvent(MotionEvent event) {
        if (pageCount == 0) return false;
        if (event.getActionMasked() == MotionEvent.ACTION_UP) {
            float start = (getWidth() - pageCount * dotStride()) / 2f;
            int index = (int) Math.floor((event.getX() - start) / dotStride());
            if (index >= 0 && index < pageCount) {
                performClick();
                onSelectPage.accept(index);
            }
        }
        return true;
    }

    @Override public boolean performClick() {
        return super.performClick();
    }

    @Override public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo info) {
        super.onInitializeAccessibilityNodeInfo(info);
        if (selectedIndex + 1 < pageCount) info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD);
        if (selectedIndex > 0) info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD);
    }

    @Override public boolean performAccessibilityAction(int action, Bundle arguments) {
        if (action == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD && selectedIndex + 1 < pageCount) {
            onSelectPage.accept(selectedIndex + 1);
            return true;
        }
        if (action == AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD && selectedIndex > 0) {
            onSelectPage.accept(selectedIndex - 1);
            return true;
        }
        return super.performAccessibilityAction(action, arguments);
    }

    private float dotCenterX(int index) {
        float start = (getWidth() - pageCount * dotStride()) / 2f;
        return start + dotStride() * index + dotStride() / 2f;
    }

    /** Each dot answers taps across its share of the row. */
    private float dotStride() {
        return dp(DOT_SIZE_DP + DOT_SPACING_DP);
    }

    private int dp(float value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }
}
