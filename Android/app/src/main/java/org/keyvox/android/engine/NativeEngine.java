package org.keyvox.android.engine;

import android.os.Looper;
import java.nio.charset.StandardCharsets;
import java.util.function.Consumer;
import org.json.JSONObject;

/** Main-thread entry point to the Swift library; presentation never sees JNI. */
public final class NativeEngine {
    static { System.loadLibrary("KeyVoxAndroidEngine"); }
    private static Consumer<String> listener;
    private static Consumer<String> dictionaryListener;
    private NativeEngine() {}

    public static void setListener(Consumer<String> value) {
        if (Looper.myLooper() != Looper.getMainLooper()) throw new IllegalStateException("Engine initialization requires the main thread");
        listener = value;
    }
    public static void setDictionaryListener(Consumer<String> value) {
        if (Looper.myLooper() != Looper.getMainLooper()) throw new IllegalStateException("Dictionary initialization requires the main thread");
        dictionaryListener = value;
    }
    public static native boolean initialize(
        String resources,
        String models,
        String dictionary,
        String promotions,
        String runtime,
        String soc,
        String appVersion,
        boolean autoParagraphsEnabled,
        boolean listFormattingEnabled
    );
    public static native void setAppSettings(boolean autoParagraphsEnabled, boolean listFormattingEnabled);
    public static boolean extractModelMember(String archive, String member, String destination, long size) {
        return ModelArchiveExtractor.extract(archive, member, destination, size);
    }
    public static native void transcribe(String path, long request);
    public static native void cancel();
    public static native void download();
    public static native void configurePromotions(
        String appVersion,
        boolean usesBundledManifest,
        String previewCampaignID,
        boolean showsUsedCampaigns,
        String resetUsedCampaigns
    );
    public static native void recordPromotionAction(String campaignID);
    public static native void dismissPromotion(String campaignID);
    public static native void setPromotionLanguage(String languageCode);
    public static native void refreshPromotions();
    public static native void promotionsWentToBackground();
    public static native void dictionaryList(long request);
    private static native void dictionaryAddUTF8(long request, byte[] phrase);
    private static native void dictionaryUpdateUTF8(long request, String identifier, byte[] phrase);
    public static native void dictionaryDelete(long request, String identifier);
    public static native void dictionaryClearWarnings(long request);

    public static void dictionaryAdd(long request, String phrase) {
        dictionaryAddUTF8(request, phrase.getBytes(StandardCharsets.UTF_8));
    }

    public static void dictionaryUpdate(long request, String identifier, String phrase) {
        dictionaryUpdateUTF8(request, identifier, phrase.getBytes(StandardCharsets.UTF_8));
    }

    public static final class Composition {
        public final String text;
        public final boolean deleteFollowingCodePoint;

        private Composition(String text, boolean deleteFollowingCodePoint) {
            this.text = text;
            this.deleteFollowingCodePoint = deleteFollowingCodePoint;
        }
    }

    public static Composition compose(
            String transcript,
            String precedingText,
            boolean precedingTextIsTruncated,
            String followingText,
            boolean followingTextIsTruncated) {
        byte[] payload = composeUTF8(
            transcript.getBytes(StandardCharsets.UTF_8),
            precedingText == null ? null : precedingText.getBytes(StandardCharsets.UTF_8),
            precedingTextIsTruncated,
            followingText == null ? null : followingText.getBytes(StandardCharsets.UTF_8),
            followingTextIsTruncated);
        if (payload == null) return null;
        try {
            JSONObject json = new JSONObject(new String(payload, StandardCharsets.UTF_8));
            return new Composition(
                json.getString("text"),
                json.getBoolean("deleteFollowingCodePoint"));
        } catch (Exception invalidPayload) {
            return null;
        }
    }

    private static native byte[] composeUTF8(
        byte[] transcript,
        byte[] precedingText,
        boolean precedingTextIsTruncated,
        byte[] followingText,
        boolean followingTextIsTruncated);

    // Called by JNI with ordinary UTF-8, preserving non-BMP text without JNI modified UTF-8 conversion.
    public static void receive(byte[] data) {
        if (Looper.myLooper() != Looper.getMainLooper()) throw new IllegalStateException("Engine callback left the main thread");
        if (listener != null) listener.accept(new String(data, StandardCharsets.UTF_8));
    }

    public static void receiveDictionary(byte[] data) {
        if (Looper.myLooper() != Looper.getMainLooper()) throw new IllegalStateException("Dictionary callback left the main thread");
        if (dictionaryListener != null) dictionaryListener.accept(new String(data, StandardCharsets.UTF_8));
    }
}
