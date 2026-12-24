#!/usr/bin/env bash
# Register a dedicated non-root runner with the private operations repository only.
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -u) == 0 && $(uname -m) == x86_64 ]] || { echo ROOT_X86_64_REQUIRED; exit 1; }
user=kroziq-ci
dir=/srv/kroziq-ci
if id "$user" >/dev/null 2>&1 || [[ -e "$dir" || -L "$dir" ]]; then
  echo RUNNER_ALREADY_EXISTS_INSPECT_FIRST
  exit 1
fi
read -r -s -p 'Paste the private repository runner registration token (hidden): ' token
printf '\n'
[[ "$token" =~ ^[A-Za-z0-9_-]{15,200}$ ]] || { echo INVALID_REGISTRATION_TOKEN; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; unset token' EXIT
file=actions-runner-linux-x64-2.339.1.tar.gz
curl --proto '=https' --tlsv1.2 -fsSL --retry 2 "https://github.com/actions/runner/releases/download/v2.339.1/$file" -o "$tmp/$file"
printf '%s  %s\n' 54f810059f43463d2caf9d57fec2fc04fab8f57fd207c6d77be57ff7f07ba11f "$tmp/$file" | sha256sum -c -
useradd --system --user-group --create-home --home-dir "$dir" --shell /bin/bash "$user"
chmod 0700 "$dir"
install -o "$user" -g "$user" -m 0600 "$tmp/$file" "$dir/$file"
cd "$dir"
runuser -u "$user" -- tar -xzf "$file"
rm -f "$file"
runuser -u "$user" -- env HOME="$dir" ./config.sh --unattended --url https://github.com/primys800/KROZIQ-OPS --token "$token" --name kroziq-vps-ops --labels kroziq-vps-ops --work _work
unset token
./svc.sh install "$user"
./svc.sh start
./svc.sh status
echo KROZIQ_PRIVATE_RUNNER_READY
