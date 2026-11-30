package org.keyvox.android.app.home;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Rect;
import android.os.Bundle;
import android.view.FocusFinder;
import android.view.KeyEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.VelocityTracker;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.view.animation.AccelerateDecelerateInterpolator;
import java.util.ArrayList;
import java.util.List;
import java.util.function.Consumer;
import java.util.function.IntConsumer;
import org.keyvox.android.R;
import org.keyvox.android.app.promotion.PromotionCampaign;

/**
 * The Home tab's promotions, one card at a time: it opens on the campaign it is given, swipes between
 * campaigns, and jumps to one through its page dots. It spans the full screen width with each card
 * inside the screen margin, so a sliding card travels past the margin to the screen's edge. Each
 * card keeps its own height, and the carousel resizes to the card it settles on.
 */
final class PromotionCarousel extends LinearLayout {
    private final List<PromotionCampaign> campaigns;
    private final PageScroller pages;
    private final LinearLayout strip;
    private final PromotionPageIndicator dots;
    /** Receives each change in the carousel's height just before it is laid out. */
    private final IntConsumer onHeightChange;
    private int pageCount;
    private int selectedIndex;

    PromotionCarousel(
        Context context,
        List<PromotionCampaign> campaigns,
        String openingCampaignID,
        Consumer<String> onCampaignAction,
        Consumer<String> onCampaignDismiss,
        IntConsumer onHeightChange
    ) {
        super(context);
        setOrientation(VERTICAL);
        this.campaigns = new ArrayList<>(campaigns);
        this.onHeightChange = onHeightChange;
        pageCount = campaigns.size();
        for (int index = 0; index < pageCount; index++) {
            if (campaigns.get(index).id.equals(openingCampaignID)) selectedIndex = index;
        }

        pages = new PageScroller(context);
        strip = new LinearLayout(context);
        strip.setOrientation(HORIZONTAL);
        int margin = getResources().getDimensionPixelSize(R.dimen.app_screen_padding);
        for (PromotionCampaign campaign : campaigns) {
            FrameLayout page = new FrameLayout(context);
            page.setPadding(margin, 0, margin, 0);
            page.addView(new PromotionCard(context, campaign, onCampaignAction, onCampaignDismiss), new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ));
            // Pinned to the top, so a taller neighbor only overflows at the bottom, where the pager clips it.
            strip.addView(page, new LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 0f));
        }
        pages.addView(strip, new FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT
        ));
        addView(pages, new LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        // A page's height is known once the pages are laid out at the carousel's width.
        strip.addOnLayoutChangeListener((view, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom) ->
            pages.syncHeightAfterLayout());

        dots = new PromotionPageIndicator(context, this::select);
        dots.render(pageCount, selectedIndex);
        LayoutParams dotParams = new LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        dotParams.gravity = Gravity.CENTER_HORIZONTAL;
        dotParams.topMargin = Math.round(4 * getResources().getDisplayMetrics().density);
        addView(dots, dotParams);
    }

    /**
     * The campaign a carousel showing `next` should open on: the one shown now, or, when it no
     * longer shows, the one that takes its place.
     */
    String campaignToKeep(List<PromotionCampaign> next) {
        if (next.isEmpty()) return null;
        String shownID = campaigns.get(selectedIndex).id;
        for (PromotionCampaign campaign : next) {
            if (campaign.id.equals(shownID)) return shownID;
        }
        return next.get(Math.min(selectedIndex, next.size() - 1)).id;
    }

    /** Whether `next` is the campaigns shown with exactly one taken out, as after a card is closed. */
    boolean isMissingOneCampaign(List<PromotionCampaign> next) {
        if (next.size() != campaigns.size() - 1) return false;
        int matched = 0;
        for (PromotionCampaign campaign : campaigns) {
            if (matched < next.size() && campaign.id.equals(next.get(matched).id)) matched++;
        }
        return matched == next.size();
    }

    /**
     * Takes out the one campaign `next` no longer has. When it was the card shown, the card after it
     * slides in from the right, or, when it was the last, the card before it slides in from the left,
     * and the carousel eases to that card's height.
     */
    void removeCampaignMissingFrom(List<PromotionCampaign> next) {
        int removed = 0;
        while (removed < next.size() && campaigns.get(removed).id.equals(next.get(removed).id)) removed++;
        campaigns.remove(removed);
        strip.removeViewAt(removed);
        pageCount = campaigns.size();
        int width = pages.getWidth();
        if (removed < selectedIndex) {
            // Keeps the shown card in place from the next drawing on.
            selectedIndex--;
            pages.scrollTo(selectedIndex * width, 0);
        } else if (removed == selectedIndex) {
            if (selectedIndex < pageCount) {
                for (int index = selectedIndex; index < pageCount; index++) slideIn(strip.getChildAt(index), width);
            } else {
                selectedIndex = pageCount - 1;
                slideIn(strip.getChildAt(selectedIndex), -width);
            }
        }
        dots.render(pageCount, selectedIndex);
        // Started now, so the layout the removal causes finds the resize running and leaves it be.
        pages.resizeToSelectedPage(true);
    }

    /** Whether the card shown is leaving after its close button was used. */
    private boolean isShownCardClosing() {
        if (selectedIndex >= strip.getChildCount()) return false;
        View page = strip.getChildAt(selectedIndex);
        if (!(page instanceof ViewGroup) || ((ViewGroup) page).getChildCount() == 0) return false;
        View card = ((ViewGroup) page).getChildAt(0);
        return card instanceof PromotionCard && ((PromotionCard) card).isClosing();
    }

    /** Moves `page` by `distance` and slides it back into place. */
    private void slideIn(View page, int distance) {
        page.setTranslationX(distance);
        page.animate()
            .translationX(0)
            .setDuration(PromotionCloseAnimation.SETTLE_MS)
            .setInterpolator(new AccelerateDecelerateInterpolator())
            .start();
    }

    private void select(int index) {
        // Moving while the shown card closes would race its removal.
        if (isShownCardClosing()) return;
        selectedIndex = index;
        dots.render(pageCount, index);
        pages.smoothScrollTo(index * pages.getWidth(), 0);
        pages.resizeToSelectedPage(true);
    }

    /** Settles on one page after each drag, moving at most one page from where the drag began. */
    private final class PageScroller extends HorizontalScrollView {
        private final int flingVelocity;
        private VelocityTracker velocity;
        private int dragStartIndex;
        private ValueAnimator heightAnimator;

        PageScroller(Context context) {
            super(context);
            setHorizontalScrollBarEnabled(false);
            setOverScrollMode(OVER_SCROLL_NEVER);
            flingVelocity = ViewConfiguration.get(context).getScaledMinimumFlingVelocity() * 4;
        }

        /**
         * Lines the selected page up after a width change. The stock handling, which scrolls to a
         * focused view instead, is skipped: it would pull the carousel off its page, both when the
         * carousel resizes its height to a page and when a focused view sits on another page.
         */
        @Override protected void onSizeChanged(int width, int height, int oldWidth, int oldHeight) {
            if (width != oldWidth) post(() -> scrollTo(selectedIndex * width, 0));
        }

        /** Takes the shown page's height once laid out, unless a resize is already sliding to it. */
        void syncHeightAfterLayout() {
            if (heightAnimator != null && heightAnimator.isRunning()) return;
            if (selectedIndex >= strip.getChildCount()) return;
            int target = strip.getChildAt(selectedIndex).getMeasuredHeight();
            if (target > 0 && getLayoutParams().height != target) post(() -> resizeToSelectedPage(false));
        }

        /** Takes the height of the page the carousel shows, sliding to it when `animated`. */
        void resizeToSelectedPage(boolean animated) {
            if (selectedIndex >= strip.getChildCount()) return;
            int target = strip.getChildAt(selectedIndex).getMeasuredHeight();
            if (target == 0) return;
            ViewGroup.LayoutParams params = getLayoutParams();
            int current = params.height > 0 ? params.height : getHeight();
            if (heightAnimator != null) heightAnimator.cancel();
            if (!animated || current == 0) {
                applyHeight(params, target);
                return;
            }
            heightAnimator = ValueAnimator.ofInt(current, target);
            heightAnimator.setDuration(250);
            heightAnimator.addUpdateListener(animation -> applyHeight(params, (int) animation.getAnimatedValue()));
            heightAnimator.start();
        }

        /** Sets the carousel's height, reporting the change first so the screen around it can match. */
        private void applyHeight(ViewGroup.LayoutParams params, int height) {
            int current = params.height > 0 ? params.height : getHeight();
            if (current > 0 && height != current) onHeightChange.accept(height - current);
            params.height = height;
            setLayoutParams(params);
        }

        @Override public boolean onInterceptTouchEvent(MotionEvent event) {
            // The pages hold still while the shown card closes.
            if (isShownCardClosing()) return true;
            track(event);
            return super.onInterceptTouchEvent(event);
        }

        @Override public boolean onTouchEvent(MotionEvent event) {
            if (isShownCardClosing()) return true;
            track(event);
            int action = event.getActionMasked();
            if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                super.onTouchEvent(event);
                settle();
                return true;
            }
            return super.onTouchEvent(event);
        }

        /**
         * Measures each page at the carousel's width and its own height rather than the carousel's
         * current height, so a taller page keeps its full height and the carousel can grow to it.
         */
        @Override protected void measureChildWithMargins(
            View child,
            int parentWidthMeasureSpec,
            int widthUsed,
            int parentHeightMeasureSpec,
            int heightUsed
        ) {
            int pageWidth = MeasureSpec.getSize(parentWidthMeasureSpec);
            for (int index = 0; index < strip.getChildCount(); index++) {
                strip.getChildAt(index).getLayoutParams().width = pageWidth;
            }
            int unspecified = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED);
            child.measure(unspecified, unspecified);
        }

        /** Paging replaces free flinging. */
        @Override public void fling(int velocityX) {}

        /** TalkBack's scroll actions move one page through the carousel's selection. */
        @Override public boolean performAccessibilityAction(int action, Bundle arguments) {
            if (action == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD
                    || action == android.R.id.accessibilityActionScrollRight) {
                return selectRelative(1);
            }
            if (action == AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD
                    || action == android.R.id.accessibilityActionScrollLeft) {
                return selectRelative(-1);
            }
            return super.performAccessibilityAction(action, arguments);
        }

        /**
         * Left and right arrows move focus within the shown page when it has a control that way;
         * otherwise they move one page, focusing that page's control, or the page dots when it has
         * none. The stock handling would scroll only half a page toward a control further away.
         */
        @Override public boolean executeKeyEvent(KeyEvent event) {
            int direction = event.getKeyCode() == KeyEvent.KEYCODE_DPAD_RIGHT ? FOCUS_RIGHT
                : event.getKeyCode() == KeyEvent.KEYCODE_DPAD_LEFT ? FOCUS_LEFT
                : 0;
            if (event.getAction() != KeyEvent.ACTION_DOWN || direction == 0) return super.executeKeyEvent(event);
            View focused = findFocus();
            View next = FocusFinder.getInstance().findNextFocus(this, focused, direction);
            if (next != null && pageIndexOf(next) == selectedIndex) return super.executeKeyEvent(event);
            int target = selectedIndex + (direction == FOCUS_RIGHT ? 1 : -1);
            if (target < 0 || target >= pageCount) return false;
            select(target);
            // Focus would otherwise stay on a control of the page that slid away.
            if (focused != null && !strip.getChildAt(target).requestFocus(direction)) dots.requestFocus();
            return true;
        }

        /**
         * Bringing part of a page into sight, as TalkBack does, selects that page. Android passes the
         * strip of pages here with the rectangle in its coordinates, so the page comes from the
         * rectangle's position.
         */
        @Override public boolean requestChildRectangleOnScreen(View child, Rect rectangle, boolean immediate) {
            int width = getWidth();
            if (child != strip || width == 0) return super.requestChildRectangleOnScreen(child, rectangle, immediate);
            int index = Math.max(0, Math.min(pageCount - 1, rectangle.centerX() / width));
            if (index == selectedIndex) return false;
            select(index);
            return true;
        }

        /** Focus moving to a view on another page selects that page. */
        @Override public void requestChildFocus(View child, View focused) {
            super.requestChildFocus(child, focused);
            int index = pageIndexOf(focused);
            if (index >= 0 && index != selectedIndex) select(index);
        }

        private boolean selectRelative(int offset) {
            int target = selectedIndex + offset;
            if (target < 0 || target >= pageCount) return false;
            select(target);
            return true;
        }

        /** The page holding `view`, or -1 when it sits on none. */
        private int pageIndexOf(View view) {
            View current = view;
            while (current != null && current.getParent() != strip) {
                current = current.getParent() instanceof View ? (View) current.getParent() : null;
            }
            return current == null ? -1 : strip.indexOfChild(current);
        }

        private void track(MotionEvent event) {
            if (event.getActionMasked() == MotionEvent.ACTION_DOWN) {
                dragStartIndex = selectedIndex;
                if (velocity != null) velocity.recycle();
                velocity = VelocityTracker.obtain();
            }
            if (velocity != null) velocity.addMovement(event);
        }

        private void settle() {
            int width = getWidth();
            if (width == 0) return;
            float speed = 0;
            if (velocity != null) {
                velocity.computeCurrentVelocity(1000);
                speed = velocity.getXVelocity();
                velocity.recycle();
                velocity = null;
            }
            int target;
            if (speed <= -flingVelocity) {
                target = dragStartIndex + 1;
            } else if (speed >= flingVelocity) {
                target = dragStartIndex - 1;
            } else {
                target = Math.round((float) getScrollX() / width);
            }
            target = Math.max(dragStartIndex - 1, Math.min(dragStartIndex + 1, target));
            select(Math.max(0, Math.min(pageCount - 1, target)));
        }
    }
}
