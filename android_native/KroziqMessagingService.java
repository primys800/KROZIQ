package com.godot.game;
import com.google.firebase.messaging.FirebaseMessagingService;
import com.google.firebase.messaging.RemoteMessage;
public final class KroziqMessagingService extends FirebaseMessagingService {
    @Override public void onNewToken(String token) { KroziqPush.tokenChanged(this,token); }
    @Override public void onMessageReceived(RemoteMessage message) { KroziqPush.deliver(this,message.getData()); }
}
