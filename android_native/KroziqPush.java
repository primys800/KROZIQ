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
import android.os.SystemClock;
import android.net.Uri;
import android.service.notification.StatusBarNotification;
import com.google.firebase.messaging.FirebaseMessaging;
import java.security.SecureRandom;
import java.util.UUID;
import org.json.JSONObject;

public final class KroziqPush {
    private static final String CHANNEL = "kroziq_matches";
    private static boolean fetching = false;
    private static boolean tokenFailed = false;
    private static long nextTokenFetchAt = 0L;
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
        if(fetching || SystemClock.elapsedRealtime()<nextTokenFetchAt) return;
        fetching=true;
        try {
            FirebaseMessaging.getInstance().getToken().addOnCompleteListener(task -> {
                synchronized(KroziqPush.class) {
                    fetching=false;
                    tokenFailed = !task.isSuccessful() || task.getResult()==null;
                    nextTokenFetchAt=SystemClock.elapsedRealtime()+(tokenFailed?30000L:600000L);
                    if(!tokenFailed) tokenChanged(c,task.getResult());
                }
            });
        } catch (RuntimeException e) { fetching=false; tokenFailed=true; nextTokenFetchAt=SystemClock.elapsedRealtime()+30000L; }
    }
    public static synchronized void tokenChanged(Context c,String token) {
        SharedPreferences p=prefs(c);
        if(!token.equals(p.getString("token",""))) p.edit().putString("token",token).remove("binding").remove("click_id").remove("click_binding").remove("click_at").commit();
    }
    public static synchronized String registration(Context c) {
        SharedPreferences p=prefs(c);
        try { return new JSONObject().put("installation",p.getString("installation","")).put("proof",p.getString("proof","")).put("fcm_token",p.getString("token","")).toString(); }
        catch(Exception e) { return "{}"; }
    }
    public static synchronized boolean activate(Context c,String token,String binding) {
        SharedPreferences p=prefs(c);
        if(!allowed(c) || !token.equals(p.getString("token","")) || !binding.matches("[a-fA-F0-9-]{36}")) return false;
        SharedPreferences.Editor edit=p.edit();
        if(!binding.equals(p.getString("binding",""))) edit.remove("click_id").remove("click_binding").remove("click_at");
        return edit.putString("binding",binding).commit();
    }
    public static synchronized void deactivate(Context c) {
        prefs(c).edit().remove("binding").remove("click_id").remove("click_binding").remove("click_at").commit();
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
    private static boolean validId(String id) {
        if(id==null || !id.matches("[0-9]{1,19}")) return false;
        try { return Long.parseLong(id)>0; } catch(NumberFormatException e) { return false; }
    }
    public static synchronized boolean recordClick(Context c,String id,String binding) {
        SharedPreferences p=prefs(c);
        if(!validId(id) || binding==null || binding.isEmpty() || !binding.equals(p.getString("binding","")) || !allowed(c)) return false;
        return p.edit().putString("click_id",id).putString("click_binding",binding).putLong("click_at",System.currentTimeMillis()).commit();
    }
    public static synchronized String peekClick(Context c) {
        SharedPreferences p=prefs(c);
        String id=p.getString("click_id",""), binding=p.getString("click_binding","");
        long age=System.currentTimeMillis()-p.getLong("click_at",0L);
        if(!validId(id) || binding.isEmpty() || !binding.equals(p.getString("binding","")) || age<0 || age>86400000L || !allowed(c)) {
            if(p.contains("click_id")) p.edit().remove("click_id").remove("click_binding").remove("click_at").commit();
            return "";
        }
        try { return new JSONObject().put("id",id).put("binding",binding).toString(); }
        catch(Exception e) { return ""; }
    }
    public static synchronized void acknowledgeClick(Context c,String id,String binding) {
        SharedPreferences p=prefs(c);
        if(id.equals(p.getString("click_id","")) && binding.equals(p.getString("click_binding","")))
            p.edit().remove("click_id").remove("click_binding").remove("click_at").commit();
    }
    public static void dismiss(Context c,String id,String through) {
        if(validId(id)) manager(c).cancel("kroziq:"+id,0);
        if(validId(through) && Build.VERSION.SDK_INT>=23) {
            long max=Long.parseLong(through);
            for(StatusBarNotification n:manager(c).getActiveNotifications()) {
                String tag=n.getTag();
                if(tag!=null && tag.startsWith("kroziq:") && validId(tag.substring(7)) && Long.parseLong(tag.substring(7))<=max)
                    manager(c).cancel(tag,n.getId());
            }
        }
    }
    public static synchronized void deliver(Context c,java.util.Map<String,String> data) {
        String bound=prefs(c).getString("binding","");
        if(bound.isEmpty() || !bound.equals(data.get("binding")) || !allowed(c)) return;
        String id=data.get("notification_id");
        if(!validId(id)) return;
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
        Intent launch=new Intent(c,KroziqNotificationClick.class);
        launch.setData(Uri.parse("kroziq-push://notice/"+id));
        launch.putExtra("notification_id",id).putExtra("binding",bound);
        PendingIntent click=PendingIntent.getActivity(c,0,launch,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
        Notification.Builder b=Build.VERSION.SDK_INT>=26?new Notification.Builder(c,CHANNEL):new Notification.Builder(c);
        b.setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle("KROZIQ").setContentText(text).setContentIntent(click).setAutoCancel(true).setOnlyAlertOnce(true).setVisibility(Notification.VISIBILITY_PRIVATE);
        manager(c).notify("kroziq:"+id,0,b.build());
    }
}
