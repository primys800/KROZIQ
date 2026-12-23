"""Install pinned Godot Android source template and add the OAuth callback."""
from pathlib import Path
import shutil
import sys
import zipfile

root = Path("client/android")
build = root / "build"
root.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(sys.argv[1]) as archive:
    archive.extractall(build)
version = sys.argv[2] if len(sys.argv) > 2 else "4.4.1.stable"
layouts = {
    "4.4.1.stable": ("AndroidManifest.xml", "src/com/godot/game"),
    "4.8.stable": ("src/main/AndroidManifest.xml", "src/main/java/com/godot/game"),
}
if version not in layouts:
    raise SystemExit("Unsupported Godot Android template: " + version)
manifest_rel, java_rel = layouts[version]
manifest = build / manifest_rel
java_dir = build / java_rel
if not manifest.is_file() or not (build / "build.gradle").is_file():
    raise SystemExit("Unexpected Android source layout for " + version)
(root / ".build_version").write_text(version + "\n", encoding="utf-8")
(build / ".gdignore").write_text("", encoding="utf-8")
data = manifest.read_text(encoding="utf-8")
assert data.count("</application>") == 1
activity = """        <activity android:name="com.godot.game.KroziqOAuthCallback"
            android:exported="true" android:noHistory="true"
            android:excludeFromRecents="true" android:taskAffinity=""
            android:theme="@android:style/Theme.NoDisplay">
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="com.kroziq.game" android:host="auth" android:path="/callback" />
            </intent-filter>
        </activity>
"""
manifest.write_text(data.replace("</application>", activity + "    </application>"), encoding="utf-8")
target = java_dir / "KroziqOAuthCallback.java"
target.parent.mkdir(parents=True, exist_ok=True)
shutil.copyfile("android_native/KroziqOAuthCallback.java", target)
(build / "gradlew").chmod(0o755)

# Firebase app configuration is injected by CI, not committed to the public repository.
import os
import json
import re
from xml.sax.saxutils import escape
raw = os.environ.get("KROZIQ_FIREBASE_CONFIG", "").strip()
if not raw:
    raise SystemExit("Set Actions secret KROZIQ_FIREBASE_CONFIG to the Android google-services.json contents.")
cfg = json.loads(raw)
project = cfg["project_info"]
assert project["project_id"] == "kroziq" and project["project_number"] == "662437716131"
clients = [c for c in cfg["client"] if c["client_info"]["android_client_info"]["package_name"] == "com.kroziq.game"]
assert len(clients) == 1
client = clients[0]
app_id = client["client_info"]["mobilesdk_app_id"]
api_key = client["api_key"][0]["current_key"]
assert re.fullmatch(r"1:662437716131:android:[a-f0-9]+", app_id)
assert re.fullmatch(r"AIza[A-Za-z0-9_-]{30,50}", api_key)
resources = {"google_app_id":app_id,"gcm_defaultSenderId":project["project_number"],"project_id":project["project_id"],"google_api_key":api_key}
values = build / "res/values/kroziq_firebase.xml"
values.parent.mkdir(parents=True,exist_ok=True)
values.write_text("<resources>\n"+"\n".join(f'<string name="{k}" translatable="false">{escape(v)}</string>' for k,v in resources.items())+"\n</resources>\n",encoding="utf-8")
gradle = build / "build.gradle"
data = gradle.read_text(encoding="utf-8")
assert data.count("dependencies {")==1
# Preserve the tested native SDK dependency pins across both templates.
gradle.write_text(data.replace("dependencies {", 'dependencies {\n    implementation "com.google.firebase:firebase-messaging:24.0.3"\n    implementation "com.google.android.gms:play-services-ads:24.0.0"\n    implementation "com.google.android.ump:user-messaging-platform:3.1.0"\n    implementation "com.android.billingclient:billing:8.0.0"',1),encoding="utf-8")
data = manifest.read_text(encoding="utf-8")
data = data.replace("<application", '<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />\n    <application',1)
service = """        <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="ca-app-pub-5571607488818557~8535876118" />
        <meta-data android:name="com.google.android.gms.ads.DELAY_APP_MEASUREMENT_INIT" android:value="true" />
        <meta-data android:name="firebase_messaging_auto_init_enabled" android:value="false" />
        <meta-data android:name="firebase_analytics_collection_enabled" android:value="false" />
        <activity android:name="com.godot.game.KroziqNotificationClick" android:exported="false" android:noHistory="true" android:excludeFromRecents="true" android:theme="@android:style/Theme.NoDisplay" />
        <service android:name="com.godot.game.KroziqMessagingService" android:exported="false">
            <intent-filter><action android:name="com.google.firebase.MESSAGING_EVENT" /></intent-filter>
        </service>
"""
manifest.write_text(data.replace("</application>", service+"    </application>"),encoding="utf-8")
for name in ("KroziqPush.java","KroziqMessagingService.java","KroziqNotificationClick.java","KroziqAds.java","KroziqBilling.java","KroziqSessionVault.java"):
    shutil.copyfile(Path("android_native")/name,target.parent/name)
