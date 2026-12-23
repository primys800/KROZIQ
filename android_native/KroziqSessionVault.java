package com.godot.game;

import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Base64;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

// Versioned authenticated ciphertext; the non-exportable key stays in Android Keystore.
// No logging, no plaintext preferences, no fixed IV, no cloud-backup dependency.
public final class KroziqSessionVault {
    private static final String ALIAS = "kroziq_session_aes_v1";
    private static final String PREFIX = "v1:";
    private static SecretKey key(boolean create) throws Exception {
        KeyStore store=KeyStore.getInstance("AndroidKeyStore");
        store.load(null);
        if(store.containsAlias(ALIAS)) return (SecretKey)store.getKey(ALIAS,null);
        if(!create) return null;
        KeyGenerator generator=KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore");
        generator.init(new KeyGenParameterSpec.Builder(ALIAS,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT)
            .setKeySize(256).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setRandomizedEncryptionRequired(true).build());
        return generator.generateKey();
    }
    public static synchronized String seal(String value,String binding) {
        if(value==null || value.isEmpty() || value.length()>16384 || binding==null || binding.isEmpty()) return "";
        try {
            Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.ENCRYPT_MODE,key(true));
            cipher.updateAAD(binding.getBytes(StandardCharsets.UTF_8));
            byte[] encrypted=cipher.doFinal(value.getBytes(StandardCharsets.UTF_8));
            byte[] iv=cipher.getIV();
            if(iv.length!=12) return "";
            return PREFIX+Base64.encodeToString(iv,Base64.NO_WRAP)+":"+Base64.encodeToString(encrypted,Base64.NO_WRAP);
        } catch(Exception e) { return ""; }
    }
    public static synchronized String open(String value,String binding) {
        if(value==null || !value.startsWith(PREFIX) || value.length()>32768 || binding==null || binding.isEmpty()) return "";
        try {
            String[] parts=value.split(":",-1);
            if(parts.length!=3) return "";
            byte[] iv=Base64.decode(parts[1],Base64.NO_WRAP);
            byte[] ciphertext=Base64.decode(parts[2],Base64.NO_WRAP);
            if(iv.length!=12 || ciphertext.length<17) return "";
            SecretKey secret=key(false);
            if(secret==null) return "";
            Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.DECRYPT_MODE,secret,new GCMParameterSpec(128,iv));
            cipher.updateAAD(binding.getBytes(StandardCharsets.UTF_8));
            return new String(cipher.doFinal(ciphertext),StandardCharsets.UTF_8);
        } catch(Exception e) { return ""; }
    }
}
