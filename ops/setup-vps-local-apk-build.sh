#!/usr/bin/env bash
# Install a local Android APK build runner. No build is started by installation.
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -u) == 0 ]] || exit 1
id kroziq-build >/dev/null
test -d /srv/kroziq-local/KROZIQ.git
test -x /srv/kroziq-build/tools/godot-4.4.1/Godot_v4.4.1-stable_linux.x86_64
test -x /srv/kroziq-build/android-sdk/build-tools/34.0.0/apksigner
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/worker" <<'WORKER'
#!/usr/bin/env bash
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -un) == kroziq-build && $# == 2 ]] || exit 126
src="$1"
sha="$2"
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || exit 1
export HOME=/srv/kroziq-build
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export ANDROID_HOME="$HOME/android-sdk" ANDROID_SDK_ROOT="$HOME/android-sdk"
export GRADLE_USER_HOME="$HOME/.gradle"
export GRADLE_OPTS='-Dorg.gradle.jvmargs=-Xmx1400m -Dorg.gradle.workers.max=1 -Dorg.gradle.daemon=false'
cfg=/etc/kroziq-build/credentials
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$cfg/test.p12"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER=kroziq-test
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="$(cat "$cfg/test-password")"
export KROZIQ_FIREBASE_CONFIG="$(cat "$cfg/firebase.json")"
export KROZIQ_SUPABASE_PUBLISHABLE_KEY="$(cat "$cfg/publishable-key")"
dest="$HOME/.local/share/godot/export_templates/4.4.1.stable"
engine="$HOME/tools/godot-4.4.1/Godot_v4.4.1-stable_linux.x86_64"
cd "$src"
python3 - <<'PY'
import os,re
from pathlib import Path
key=os.environ["KROZIQ_SUPABASE_PUBLISHABLE_KEY"]
assert re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]{10,}",key)
p=Path("client/project.godot")
s=p.read_text()
marker='server/publishable_key=""'
assert s.count(marker)==1
p.write_text(s.replace(marker,'server/publishable_key="'+key+'"'))
PY
python3 scripts/install_android_oauth_template.py "$dest/android_source.zip"
unset KROZIQ_FIREBASE_CONFIG KROZIQ_SUPABASE_PUBLISHABLE_KEY
mkdir -p "$HOME/.config/godot" "$HOME/.gradle" "$HOME/output" build
printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/java_sdk_path = "%s"\nexport/android/android_sdk_path = "%s"\nexport/android/debug_keystore = "%s"\n' "$JAVA_HOME" "$ANDROID_HOME" "$GODOT_ANDROID_KEYSTORE_DEBUG_PATH" > "$HOME/.config/godot/editor_settings-4.4.tres"
# Limit the Gradle daemon and concurrency even when the template provides defaults.
printf 'org.gradle.jvmargs=-Xmx1400m -Dfile.encoding=UTF-8\norg.gradle.workers.max=1\norg.gradle.daemon=false\n' > "$HOME/.gradle/gradle.properties"
if [[ ! -x "$HOME/icon-venv/bin/python" ]]; then
  python3 -m venv "$HOME/icon-venv"
  "$HOME/icon-venv/bin/pip" --disable-pip-version-check install 'Pillow==11.3.0'
fi
"$HOME/icon-venv/bin/python" scripts/prepare_launcher_icons.py
"$engine" --headless --path client --editor --import > "$src/import.log" 2>&1
if grep -Eq 'SCRIPT ERROR|Parse Error|Failed to load script|^ERROR:' "$src/import.log"; then echo GODOT_IMPORT_FAILED; exit 1; fi
"$engine" --headless --path client --export-debug Android "$src/build/KROZIQ-debug.apk" > "$src/export.log" 2>&1
if grep -Eq 'SCRIPT ERROR|Parse Error|Failed to load script|^ERROR:' "$src/export.log"; then echo GODOT_EXPORT_FAILED; exit 1; fi
unset GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD
apk="$src/build/KROZIQ-debug.apk"
test -s "$apk"
"$ANDROID_HOME/build-tools/34.0.0/apksigner" verify --print-certs "$apk" > "$src/signing.txt"
grep -Fxq 'Signer #1 certificate SHA-256 digest: 1ac219e564fc5bfe62b7d3ae0d4dd16ffb737129264a8eb5332628e1139f6036' "$src/signing.txt"
test "$(grep -c 'certificate SHA-256 digest:' "$src/signing.txt")" -eq 1
"$ANDROID_HOME/build-tools/34.0.0/aapt" dump xmltree "$apk" AndroidManifest.xml > "$src/manifest.txt"
for s in KroziqOAuthCallback KroziqMessagingService KroziqNotificationClick android.permission.POST_NOTIFICATIONS com.kroziq.game; do
  grep -Fq "$s" "$src/manifest.txt"
done
version=$(sed -n 's/^version\/name="\([^"]*\)"/\1/p' client/export_presets.cfg)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
out="$HOME/output/KROZIQ-$version-$sha.apk"
install -m 0600 "$apk" "$out.part"
mv -f "$out.part" "$out"
sha256sum "$out" > "$out.sha256"
echo KROZIQ_LOCAL_APK_OK
printf '%s\n' "$out"
WORKER
cat > "$work/runner" <<'RUNNER'
#!/usr/bin/env bash
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -u) == 0 && $# -eq 0 ]] || exit 126
repo=/srv/kroziq-local/KROZIQ.git
test -d /etc/kroziq-build/credentials
exec 9>/run/lock/kroziq-local-build.lock
flock -n 9 || { echo BUILD_ALREADY_RUNNING; exit 1; }
available=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
disk=$(df -Pk /srv | awk 'NR==2 {print $4}')
[[ "$available" =~ ^[0-9]+$ && "$disk" =~ ^[0-9]+$ ]] || exit 1
(( available >= 2621440 && disk >= 10485760 )) || { echo BUILD_RESOURCES_INSUFFICIENT; exit 1; }
sha=$(git --git-dir="$repo" rev-parse refs/heads/main)
install -d -o root -g root -m 0711 /var/lib/kroziq-build-runs
dir=$(mktemp -d /var/lib/kroziq-build-runs/job.XXXXXXXX)
chown kroziq-build:kroziq-build "$dir"
git --git-dir="$repo" archive "$sha" | runuser -u kroziq-build -- tar -xf - -C "$dir"
# Isolate and cap the build. No Docker or root privileges for the build process.
systemd-run --wait --collect --pipe --unit=kroziq-local-apk-build \
  --property=User=kroziq-build --property=Group=kroziq-build \
  --property=MemoryMax=2300M --property=MemoryHigh=2000M \
  --property=CPUQuota=100% --property=Nice=10 \
  --property=NoNewPrivileges=true --property=RuntimeMaxSec=45min \
  /usr/local/bin/kroziq-local-apk-worker "$dir" "$sha"
RUNNER
bash -n "$work/worker"
bash -n "$work/runner"
install -o root -g root -m 0755 "$work/worker" /usr/local/bin/kroziq-local-apk-worker
install -o root -g root -m 0700 "$work/runner" /usr/local/sbin/kroziq-local-apk-build
echo KROZIQ_LOCAL_APK_RUNNER_READY
