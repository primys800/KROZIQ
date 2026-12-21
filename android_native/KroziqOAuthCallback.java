package com.godot.game;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Bundle;

public final class KroziqOAuthCallback extends Activity {
    private static final long TTL = 600000L;
    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("kroziq_oauth", Context.MODE_PRIVATE);
    }
    private static boolean valid(SharedPreferences p) {
        long age = System.currentTimeMillis() - p.getLong("started", 0L);
        return age >= 0 && age < TTL && p.getString("verifier", "").matches("[a-f0-9]{64}");
    }
    public static synchronized boolean begin(Context c, String verifier) {
        return verifier.matches("[a-f0-9]{64}") && prefs(c).edit().clear().putString("verifier", verifier)
            .putLong("started", System.currentTimeMillis()).commit();
    }
    public static synchronized boolean pending(Context c) {
        SharedPreferences p = prefs(c);
        if (!valid(p)) { p.edit().clear().commit(); return false; }
        return true;
    }
    public static synchronized void cancel(Context c) { prefs(c).edit().clear().commit(); }
    public static synchronized String take(Context c) {
        SharedPreferences p = prefs(c);
        if (!valid(p)) { p.edit().clear().commit(); return ""; }
        if (!p.contains("code")) return "";
        String code = p.getString("code", ""), verifier = p.getString("verifier", "");
        if (!p.edit().clear().commit()) return "";
        return code.equals("cancelled") ? "cancelled" : verifier + "\n" + code;
    }
    private static synchronized boolean receive(Context c, Uri u) {
        if (u == null || !"com.kroziq.game".equals(u.getScheme()) ||
            !"auth".equals(u.getEncodedAuthority()) || !"/callback".equals(u.getPath()) ||
            u.getFragment() != null) return false;
        SharedPreferences p = prefs(c);
        if (!valid(p) || p.contains("code")) return false;
        String code = u.getQueryParameter("code");
        if (u.getQueryParameter("error") != null) code = "cancelled";
        else if (code == null || !code.matches("[A-Za-z0-9_-]{16,256}")) return false;
        return p.edit().putString("code", code).commit();
    }
    @Override protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Intent intent = getIntent();
        if (intent != null && Intent.ACTION_VIEW.equals(intent.getAction()) && receive(this, intent.getData())) {
            Intent launch = getPackageManager().getLaunchIntentForPackage(getPackageName());
            if (launch != null) {
                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
                startActivity(launch);
            }
        }
        finish();
    }
}
