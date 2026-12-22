package com.godot.game;
import android.Manifest;
import android.app.Activity;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.os.Build;
import com.google.firebase.messaging.FirebaseMessaging;
import java.security.SecureRandom;
import java.util.UUID;
import org.json.JSONObject;

public final class KroziqPush {
    private static final String CHANNEL = "kroziq_matches";
    private static boolean fetching = false;
    private static boolean tokenFailed = false;
    private static SharedPreferences prefs(Context c) { return c.getSharedPreferences("kroziq_push", Context.MODE_PRIVATE); }
    private static NotificationManager manager(Context c) { return (NotificationManager)c.getSystemService(Context.NOTIFICATION_SERVICE); }
    private static boolean permitted(Context c) {
        return (Build.VERSION.SDK_INT < 33 || c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)
            && (Build.VERSION.SDK_INT < 24 || manager(c).areNotificationsEnabled());
    }
    public static void ask(Activity a) {
        if (a != null && Build.VERSION.SDK_INT >= 33 && a.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
            a.runOnUiThread(() -> a.requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 2731));
    }
    private static void channel(Context c) {
        if (Build.VERSION.SDK_INT >= 26) manager(c).createNotificationChannel(new NotificationChannel(CHANNEL,"Ігрові сповіщення",NotificationManager.IMPORTANCE_DEFAULT));
    }
    public static synchronized void prepare(Context c) {
        if (!allowed(c)) { deactivate(c); return; }
        SharedPreferences p=prefs(c);
        if (!p.contains("installation")) {
            byte[] bytes=new byte[32]; new SecureRandom().nextBytes(bytes);
            StringBuilder hex=new StringBuilder();
            for(byte b:bytes) hex.append(String.format(java.util.Locale.ROOT,"%02x",b & 255));
            if(!p.edit().putString("installation",UUID.randomUUID().toString()).putString("proof",hex.toString()).commit()) return;
        }
        channel(c);
        if(fetching) return;
        fetching=true;
        try {
            FirebaseMessaging.getInstance().getToken().addOnCompleteListener(task -> {
                synchronized(KroziqPush.class) {
                    fetching=false;
                    tokenFailed = !task.isSuccessful() || task.getResult()==null;
                    if(!tokenFailed) tokenChanged(c,task.getResult());
                }
            });
        } catch (RuntimeException e) { fetching=false; tokenFailed=true; }
    }
    public static synchronized void tokenChanged(Context c,String token) {
        SharedPreferences p=prefs(c);
        if(!token.equals(p.getString("token",""))) p.edit().putString("token",token).remove("binding").commit();
    }
    public static synchronized String registration(Context c) {
        SharedPreferences p=prefs(c);
        try { return new JSONObject().put("installation",p.getString("installation","")).put("proof",p.getString("proof","")).put("fcm_token",p.getString("token","")).toString(); }
        catch(Exception e) { return "{}"; }
    }
    public static synchronized boolean activate(Context c,String token,String binding) {
        SharedPreferences p=prefs(c);
        if(!allowed(c) || !token.equals(p.getString("token","")) || !binding.matches("[a-fA-F0-9-]{36}")) return false;
        return p.edit().putString("binding",binding).commit();
    }
    public static synchronized void deactivate(Context c) {
        prefs(c).edit().remove("binding").commit();
        manager(c).cancelAll();
    }
    public static boolean allowed(Context c) {
        if(!permitted(c)) return false;
        if(Build.VERSION.SDK_INT >= 26) {
            NotificationChannel ch=manager(c).getNotificationChannel(CHANNEL);
            if(ch!=null && ch.getImportance()==NotificationManager.IMPORTANCE_NONE) return false;
        }
        return true;
    }
    public static synchronized boolean isBound(Context c) {
        return allowed(c) && !prefs(c).getString("binding","").isEmpty()
            && !prefs(c).getString("token","").isEmpty();
    }
    public static synchronized boolean tokenError(Context c) { return tokenFailed; }
    public static synchronized void deliver(Context c,java.util.Map<String,String> data) {
        String bound=prefs(c).getString("binding","");
        if(bound.isEmpty() || !bound.equals(data.get("binding")) || !allowed(c)) return;
        String id=data.get("notification_id");
        if(id==null || !id.matches("[0-9]{1,19}")) return;
        String text;
        switch(String.valueOf(data.get("kind"))) {
            case "turn": text="Ваш хід. Відкрийте гру, щоб продовжити."; break;
            case "invite": text="Нове запрошення до гри."; break;
            case "friend": text="Новий запит на дружбу."; break;
            case "result": text="Матч завершено. Перегляньте результат."; break;
            case "fields": text="Ігрові поля відновлено."; break;
            default: return;
        }
        channel(c);
        Intent launch=c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
        if(launch==null) return;
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK|Intent.FLAG_ACTIVITY_CLEAR_TOP|Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent click=PendingIntent.getActivity(c,0,launch,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
        Notification.Builder b=Build.VERSION.SDK_INT>=26?new Notification.Builder(c,CHANNEL):new Notification.Builder(c);
        b.setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle("KROZIQ").setContentText(text).setContentIntent(click).setAutoCancel(true).setOnlyAlertOnce(true).setVisibility(Notification.VISIBILITY_PRIVATE);
        manager(c).notify("kroziq:"+id,0,b.build());
    }
}
