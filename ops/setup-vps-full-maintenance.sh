#!/usr/bin/env bash
# Owner-authorized full maintenance access for a separate private operations repository.
# WARNING: this identity is root-equivalent. Keep its private key out of public repositories.
set -euo pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[[ $(id -u) == 0 && $# -eq 2 ]] || { echo 'Usage: run as root with public SSH host and port'; exit 1; }
host=$1
port=$2
[[ "$host" =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ ]] || exit 1
[[ "$port" =~ ^[0-9]{1,5}$ ]] && ((10#$port >= 1 && 10#$port <= 65535)) || exit 1
user=kroziq-maint
home=/home/kroziq-maint
key=/root/kroziq-maint-github-key
config=/root/kroziq-maint-config.json
gate=/usr/local/bin/kroziq-maint-gate
policy=/etc/sudoers.d/kroziq-maint
if id "$user" >/dev/null 2>&1; then echo EXISTING_MAINTENANCE_ACCOUNT_INSPECT_FIRST; exit 1; fi
for f in "$home" "$key" "$key.pub" "$config" "$gate" "$policy"; do
  [[ ! -e "$f" && ! -L "$f" ]] || { echo EXISTING_MAINTENANCE_FILES_INSPECT_FIRST; exit 1; }
done
test -r /etc/ssh/ssh_host_ed25519_key.pub
test -x /usr/bin/sudo
test -x /usr/sbin/visudo
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/gate" <<'GATE'
#!/bin/sh
set -eu
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
[ "${SSH_ORIGINAL_COMMAND:-}" = maintenance ] || exit 126
/usr/bin/logger -p authpriv.notice -t kroziq-maint "Authorized maintenance SSH session"
cd /
exec /usr/bin/sudo -n /bin/bash -s
GATE
printf '%s\n' 'kroziq-maint ALL=(root) NOPASSWD: /bin/bash -s' > "$work/policy"
chmod 0440 "$work/policy"
/usr/sbin/visudo -cf "$work/policy" >/dev/null
/bin/sh -n "$work/gate"
useradd --create-home --user-group --shell /bin/sh "$user"
# The account has no password and is limited to its dedicated forced SSH command.
passwd -l "$user" >/dev/null
chown root:root "$home"
chmod 0755 "$home"
install -d -o root -g root -m 0755 "$home/.ssh"
ssh-keygen -q -t ed25519 -N '' -C kroziq-private-maintenance -f "$key"
printf 'restrict,command="%s" %s\n' "$gate" "$(cat "$key.pub")" > "$work/authorized_keys"
install -o root -g root -m 0644 "$work/authorized_keys" "$home/.ssh/authorized_keys"
install -o root -g root -m 0755 "$work/gate" "$gate"
install -o root -g root -m 0440 "$work/policy" "$policy"
response=$(printf '%s\n' 'test "$(id -u)" = 0 && echo KROZIQ_MAINT_ROOT_OK' | runuser -u "$user" -- /usr/bin/env SSH_ORIGINAL_COMMAND=maintenance "$gate")
[[ "$response" == KROZIQ_MAINT_ROOT_OK ]] || { echo LOCAL_MAINTENANCE_TEST_FAILED; exit 1; }
python3 - "$host" "$port" "$key" "$config" <<'PY'
import json, pathlib, sys
host, port, key, config = sys.argv[1:]
hostkey = " ".join(pathlib.Path("/etc/ssh/ssh_host_ed25519_key.pub").read_text().split()[:2])
entry = host if int(port) == 22 else f"[{host}]:{port}"
p = pathlib.Path(config)
p.write_text(json.dumps({"host":host,"port":int(port),"private_key":pathlib.Path(key).read_text(),"known_hosts":entry+" "+hostkey}, separators=(",",":"))+"\n")
p.chmod(0o600)
PY
echo KROZIQ_MAINTENANCE_SETUP_OK
echo 'Configuration created in /root/kroziq-maint-config.json (private credential).'
echo 'Copy it only to VPS_MAINT_CONFIG in the PRIVATE operations repository.'
echo 'Do not screenshot or paste it into a chat, issue, or repository file.'
echo 'After remote verification, remove the private transfer files from the VPS.'
