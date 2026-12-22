package com.godot.game;

import android.app.Activity;
import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;

// Development-only integration. No production IDs or grant RPC in this class.
public final class KroziqAds {
    private static final String TEST_UNIT="ca-app-pub-3940256099942544/5224354917";
    private static volatile String status="idle";
    private static boolean earned;
    public static String status() { return status; }
    private static boolean busy() {
        return status.equals("consent") || status.equals("loading") || status.equals("showing");
    }
    public static synchronized boolean showTest(Activity activity) {
        if(activity==null || activity.isFinishing() || busy()) return false;
        status="consent"; earned=false;
        activity.runOnUiThread(() -> {
            try {
                ConsentInformation info=UserMessagingPlatform.getConsentInformation(activity);
                info.requestConsentInfoUpdate(activity,new ConsentRequestParameters.Builder().build(),
                    () -> UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity,error -> {
                        if(error!=null || !info.canRequestAds()) { status="consent_error"; return; }
                        initializeAndLoad(activity);
                    }),error -> { status="consent_error"; });
            } catch(RuntimeException e) { status="error"; }
        });
        return true;
    }
    private static void initializeAndLoad(Activity activity) {
        status="loading";
        MobileAds.initialize(activity,init -> activity.runOnUiThread(() -> {
            if(activity.isFinishing()) { status="error"; return; }
            RewardedAd.load(activity,TEST_UNIT,new AdRequest.Builder().build(),new RewardedAdLoadCallback() {
                @Override public void onAdFailedToLoad(LoadAdError e) { status="load_error"; }
                @Override public void onAdLoaded(RewardedAd ad) {
                    if(activity.isFinishing()) { status="error"; return; }
                    ad.setFullScreenContentCallback(new FullScreenContentCallback() {
                        @Override public void onAdFailedToShowFullScreenContent(AdError e) { status="show_error"; }
                        @Override public void onAdDismissedFullScreenContent() { status=earned?"test_completed":"cancelled"; }
                    });
                    status="showing";
                    ad.show(activity,reward -> { earned=true; });
                }
            });
        }));
    }
    public static void privacy(Activity activity) {
        if(activity!=null && !busy()) activity.runOnUiThread(() ->
            UserMessagingPlatform.showPrivacyOptionsForm(activity,error -> {}));
    }
}
