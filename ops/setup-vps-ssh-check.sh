#!/usr/bin/env bash
# One-time setup for a restricted GitHub Actions SSH connectivity check.
# Run as root on the intended VPS. No existing services are modified.
set -euo pipefail
umask 077
[[ $(id -u) == 0 ]] || { echo "Run as root."; exit 1; }
user=kroziq-ops
key=/root/kroziq-github-ssh-key
helper=/usr/local/bin/kroziq-ssh-check
[[ -r /etc/ssh/ssh_host_ed25519_key.pub ]] || { echo "Missing SSH host key."; exit 1; }
if id "$user" >/dev/null 2>&1 || [[ -e "$key" || -e "$key.pub" || -e "$helper" || -e /home/kroziq-ops ]]; then
  echo "Setup already exists or conflicts with existing files. Stop and inspect."
  exit 1
fi
read -r -p 'Public VPS IP or SSH hostname (as in Termius): ' host
[[ "$host" =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ ]] || { echo "Invalid host."; exit 1; }
read -r -p 'External SSH port [22472]: ' port
port=${port:-22472}
[[ "$port" =~ ^[0-9]{1,5}$ ]] && ((10#$port >= 1 && 10#$port <= 65535)) || { echo "Invalid port."; exit 1; }
useradd --create-home --user-group --shell /bin/sh "$user"
ssh-keygen -q -t ed25519 -N '' -C kroziq-github-actions -f "$key"
cat > "$helper" <<'CHECK'
#!/bin/sh
[ "${SSH_ORIGINAL_COMMAND:-}" = check ] || exit 126
printf '%s\n' KROZIQ_SSH_OK
CHECK
chown root:root "$helper"
chmod 0755 "$helper"
install -d -m 0700 -o "$user" -g "$user" "/home/$user/.ssh"
printf 'restrict,command="%s" %s\n' "$helper" "$(cat "$key.pub")" > "/home/$user/.ssh/authorized_keys"
chown "$user:$user" "/home/$user/.ssh/authorized_keys"
chmod 0600 "/home/$user/.ssh/authorized_keys"
hostkey=$(awk '{print $1, $2}' /etc/ssh/ssh_host_ed25519_key.pub)
printf '\nVPS_HOST: %s\nVPS_PORT: %s\n' "$host" "$port"
if [[ "$port" == 22 ]]; then
  printf 'VPS_KNOWN_HOSTS: %s %s\n' "$host" "$hostkey"
else
  printf 'VPS_KNOWN_HOSTS: [%s]:%s %s\n' "$host" "$port" "$hostkey"
fi
printf '\nPrivate key is stored at %s. Do not paste it into chat or a repository file.\n' "$key"
printf 'Read it locally with: cat %s\n' "$key"
printf 'After a successful SSH check, remove the private key from the VPS with: rm -f %s\n' "$key"
