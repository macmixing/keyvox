package org.keyvox.android.app.home;

/**
 * How a closed promotion card leaves: it sinks toward its bottom edge and fades out, staying within
 * the space the carousel clips, then the carousel settles, its neighbor sliding into place and its
 * height easing to the card that remains.
 */
final class PromotionCloseAnimation {
    /** How small the closing card gets as it sinks toward its bottom edge. */
    static final float SCALE = 0.94f;
    /** The closing card sinking and fading out. */
    static final long LEAVE_MS = 250;
    /** The carousel settling once the card is gone. */
    static final long SETTLE_MS = 350;

    private PromotionCloseAnimation() {}
}
