#!/usr/bin/env bash
# Prepare a local Android debug build toolchain without touching the game database.
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -u) == 0 && $(uname -m) == x86_64 ]] || { echo ROOT_X86_64_REQUIRED; exit 1; }
repo=/srv/kroziq-local/KROZIQ.git
[[ -d "$repo" ]] || { echo LOCAL_REPOSITORY_REQUIRED; exit 1; }
git --git-dir="$repo" rev-parse --verify refs/heads/main >/dev/null
free_kib=$(df -Pk /srv | awk 'NR==2 {print $4}')
[[ "$free_kib" =~ ^[0-9]+$ ]] && (( free_kib >= 20971520 )) || { echo NEED_20_GIB_FREE_DISK; exit 1; }
user=kroziq-build
home=/srv/kroziq-build
if ! id "$user" >/dev/null 2>&1; then
  [[ ! -e "$home" && ! -L "$home" ]] || { echo BUILD_HOME_CONFLICT; exit 1; }
  useradd --system --user-group --create-home --home-dir "$home" --shell /usr/sbin/nologin "$user"
fi
[[ $(getent passwd "$user" | cut -d: -f6) == "$home" && $(id -u "$user") != 0 && ! -L "$home" ]] || exit 1
# Install only build dependencies, not a system upgrade.
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
  openjdk-17-jdk-headless ca-certificates curl unzip python3 python3-venv \
  libx11-6 libxcursor1 libxinerama1 libxi6 libxrandr2 libgl1 libfontconfig1 libasound2t64
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/install-user" <<'BUILD'
#!/usr/bin/env bash
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export ANDROID_HOME="$HOME/android-sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
mkdir -p "$HOME/downloads" "$HOME/tools/godot-4.4.1" "$HOME/.local/share/godot/export_templates/4.4.1.stable" "$ANDROID_HOME/cmdline-tools"
cd "$HOME/downloads"
get() {
  if [[ ! -s "$2" ]]; then
    curl --proto '=https' --tlsv1.2 --fail --location --retry 2 "$1" -o "$2.part"
    mv "$2.part" "$2"
  fi
}
base=https://github.com/godotengine/godot-builds/releases/download/4.4.1-stable
engine=Godot_v4.4.1-stable_linux.x86_64.zip
templates=Godot_v4.4.1-stable_export_templates.tpz
get "$base/SHA512-SUMS.txt" SHA512-SUMS.txt
for file in "$engine" "$templates"; do
  get "$base/$file" "$file"
  awk -v f="$file" '{n=$2; sub(/^\*/,"",n); if(n==f) print $1 "  " f}' SHA512-SUMS.txt > "$file.sha512"
  [[ $(wc -l < "$file.sha512") == 1 ]] || { echo GODOT_CHECKSUM_NOT_FOUND; exit 1; }
  sha512sum -c "$file.sha512"
done
unzip -oq "$engine" -d "$HOME/tools/godot-4.4.1"
dest="$HOME/.local/share/godot/export_templates/4.4.1.stable"
unzip -ojq "$templates" templates/android_debug.apk templates/android_release.apk templates/android_source.zip -d "$dest"
cli=commandlinetools-linux-11076708_latest.zip
get "https://dl.google.com/android/repository/$cli" "$cli"
printf '%s  %s\n' 2d2d50857e4eb553af5a6dc3ad507a17adf43d115264b1afc116f95c92e5e258 "$cli" | sha256sum -c -
if [[ ! -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]]; then
  tmp=$(mktemp -d)
  unzip -q "$cli" -d "$tmp"
  [[ ! -e "$ANDROID_HOME/cmdline-tools/latest" ]] || exit 1
  mv "$tmp/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
  rmdir "$tmp"
fi
sdk="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
# The owner must accept the Android SDK license interactively if prompted.
"$sdk" --sdk_root="$ANDROID_HOME" --licenses
"$sdk" --sdk_root="$ANDROID_HOME" "platform-tools" "build-tools;34.0.0" "platforms;android-34"
"$HOME/tools/godot-4.4.1/Godot_v4.4.1-stable_linux.x86_64" --headless --version
"$JAVA_HOME/bin/java" -version
test -x "$ANDROID_HOME/build-tools/34.0.0/apksigner"
test -f "$dest/android_source.zip"
echo KROZIQ_ANDROID_TOOLCHAIN_OK
BUILD
bash -n "$work/install-user"
install -o root -g root -m 0755 "$work/install-user" /usr/local/bin/kroziq-install-android-tools
/usr/sbin/runuser -u "$user" -- /usr/bin/env -i HOME="$home" USER="$user" PATH=/usr/bin:/bin TERM="${TERM:-dumb}" /usr/local/bin/kroziq-install-android-tools
echo KROZIQ_BUILD_TOOLS_READY
