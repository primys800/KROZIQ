package com.godot.game;

import android.app.Activity;
import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.gms.ads.rewarded.ServerSideVerificationOptions;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;

// The distributed test APK refuses real-unit requests unless the SDK identifies a test device.
public final class KroziqAds {
    private static final String TEST_UNIT="ca-app-pub-3940256099942544/5224354917";
    private static final String REWARD_UNIT="ca-app-pub-5571607488818557/2020916149";
    private static final boolean TEST_DEVICES_ONLY=true;
    private static volatile String status="idle";
    private static volatile String detail="";
    public static String detail() { return detail; }
    private static void failure(String state,String message) { detail=message==null?"":message; status=state; android.util.Log.w("KROZIQAds",state+": "+detail); }
    private static String adError(AdError e) { return e.getDomain()+" / "+e.getCode()+": "+e.getMessage(); }
    private static volatile boolean earned;
    public static String status() { return status; }
    private static boolean busy() {
        return status.equals("consent") || status.equals("loading") || status.equals("showing");
    }
    public static synchronized boolean showTest(Activity activity) {
        return show(activity,"");
    }
    public static synchronized boolean showRewarded(Activity activity,String session) {
        if(session==null || !session.matches("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")) return false;
        return show(activity,session);
    }
    private static boolean show(Activity activity,String session) {
        if(activity==null || activity.isFinishing() || busy()) return false;
        detail=""; status="consent"; earned=false;
        activity.runOnUiThread(() -> {
            try {
                ConsentInformation info=UserMessagingPlatform.getConsentInformation(activity);
                info.requestConsentInfoUpdate(activity,new ConsentRequestParameters.Builder().build(),
                    () -> UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity,error -> {
                        if(!info.canRequestAds()) { failure("consent_error",error==null?"Consent not granted":error.getErrorCode()+": "+error.getMessage()); return; }
                        initializeAndLoad(activity,session);
                    }),error -> {
                        if(info.canRequestAds()) initializeAndLoad(activity,session);
                        else failure("consent_error",error.getErrorCode()+": "+error.getMessage());
                    });
            } catch(RuntimeException e) { failure("error",e.getClass().getSimpleName()); }
        });
        return true;
    }
    private static void initializeAndLoad(Activity activity,String session) {
        status="loading";
        MobileAds.initialize(activity,init -> activity.runOnUiThread(() -> {
            if(activity.isFinishing()) { failure("error","Activity finishing"); return; }
            AdRequest request=new AdRequest.Builder().build();
            if(!session.isEmpty() && TEST_DEVICES_ONLY && !request.isTestDevice(activity)) {
                failure("not_test_device","SDK isTestDevice=false; real ad request blocked"); return;
            }
            RewardedAd.load(activity,session.isEmpty()?TEST_UNIT:REWARD_UNIT,request,new RewardedAdLoadCallback() {
                @Override public void onAdFailedToLoad(LoadAdError e) { failure("load_error",adError(e)); }
                @Override public void onAdLoaded(RewardedAd ad) {
                    if(activity.isFinishing()) { failure("error","Activity finishing"); return; }
                    if(!session.isEmpty()) ad.setServerSideVerificationOptions(new ServerSideVerificationOptions.Builder().setCustomData(session).build());
                    ad.setFullScreenContentCallback(new FullScreenContentCallback() {
                        @Override public void onAdFailedToShowFullScreenContent(AdError e) { failure("show_error",adError(e)); }
                        @Override public void onAdDismissedFullScreenContent() { status=earned?(session.isEmpty()?"test_completed":"awaiting_server"):"cancelled"; }
                    });
                    status="showing";
                    try { ad.show(activity,reward -> { earned=true; }); }
                    catch(RuntimeException e) { failure("show_error",e.getClass().getSimpleName()); }
                }
            });
        }));
    }
    public static void privacy(Activity activity) {
        if(activity!=null && !busy()) activity.runOnUiThread(() ->
            UserMessagingPlatform.showPrivacyOptionsForm(activity,error -> {}));
    }
}
