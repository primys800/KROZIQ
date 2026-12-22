package com.godot.game;
import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
// Not exported; receives only app-created immutable notification PendingIntents.
public final class KroziqNotificationClick extends Activity {
    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        Intent intent=getIntent();
        if(intent!=null && KroziqPush.recordClick(this,intent.getStringExtra("notification_id"),intent.getStringExtra("binding"))) {
            Intent launch=getPackageManager().getLaunchIntentForPackage(getPackageName());
            if(launch!=null) {
                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK|Intent.FLAG_ACTIVITY_CLEAR_TOP|Intent.FLAG_ACTIVITY_SINGLE_TOP);
                startActivity(launch);
            }
        }
        finish();
    }
}
