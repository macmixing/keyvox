package org.keyvox.android.app.home;

import android.view.View;
import android.widget.ScrollView;

/**
 * Keeps a scroll view still while one piece of its content gets shorter. Scrolled to the bottom,
 * the lost height would otherwise pull everything on screen down; instead the same height is added
 * after the end of the content, only as much as keeps the screen still, and given back as the
 * screen scrolls up or the content grows again.
 */
final class ScrollBottomHold {
    private final ScrollView scroller;
    private final View content;
    private final int baseBottomPadding;
    private int addedHeight;

    ScrollBottomHold(ScrollView scroller, View content) {
        this.scroller = scroller;
        this.content = content;
        this.baseBottomPadding = content.getPaddingBottom();
    }

    /**
     * Reports that the held content is changing height by `change`; call it before the change is
     * laid out, so the added height lands in the same layout and the screen never moves.
     */
    void heldContentChanged(int change) {
        if (change >= 0) {
            setAddedHeight(Math.max(0, addedHeight - change));
            return;
        }
        int contentBottom = content.getHeight() - addedHeight + change;
        int needed = Math.max(0, visibleBottom() - contentBottom);
        setAddedHeight(Math.min(addedHeight - change, Math.max(addedHeight, needed)));
    }

    /** Gives back added height the screen no longer needs after it scrolls. */
    void scrolled() {
        int contentBottom = content.getHeight() - addedHeight;
        int needed = Math.max(0, visibleBottom() - contentBottom);
        if (needed < addedHeight) setAddedHeight(needed);
    }

    private int visibleBottom() {
        return scroller.getScrollY() + scroller.getHeight() - scroller.getPaddingTop() - scroller.getPaddingBottom();
    }

    private void setAddedHeight(int height) {
        if (height == addedHeight) return;
        addedHeight = height;
        content.setPadding(
            content.getPaddingLeft(),
            content.getPaddingTop(),
            content.getPaddingRight(),
            baseBottomPadding + height
        );
    }
}
