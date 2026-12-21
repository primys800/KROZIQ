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
(root / ".build_version").write_text("4.4.1.stable\n", encoding="utf-8")
(build / ".gdignore").write_text("", encoding="utf-8")
manifest = build / "AndroidManifest.xml"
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
target = build / "src/com/godot/game/KroziqOAuthCallback.java"
target.parent.mkdir(parents=True, exist_ok=True)
shutil.copyfile("android_native/KroziqOAuthCallback.java", target)
(build / "gradlew").chmod(0o755)
